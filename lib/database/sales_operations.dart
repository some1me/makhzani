import 'package:sqflite/sqflite.dart';

import 'database.dart';
import '../utils/input_validation.dart';

/// Sales-history and returns operations kept separate from the core inventory
/// database class. The returns ledger is created lazily so existing installs
/// upgrade without losing or rewriting historical records.
extension SalesOperations on AppDatabase {
  Future<void> _ensureReturnsTable() async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sale_returns(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sale_id INTEGER NOT NULL REFERENCES sales(id),
        sale_item_id INTEGER NOT NULL REFERENCES sale_items(id),
        product_id INTEGER NOT NULL REFERENCES products(id),
        quantity INTEGER NOT NULL CHECK(quantity > 0),
        refund_total REAL NOT NULL CHECK(refund_total >= 0),
        reason TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_returns_sale ON sale_returns(sale_id, created_at)');
  }

  Future<List<Map<String, Object?>>> salesWithItems({
    DateTime? from,
    DateTime? through,
    int limit = 500,
  }) async {
    if (limit < 1 || limit > 5000) {
      throw ArgumentError.value(limit, 'limit', 'Use a value from 1 to 5000');
    }
    await _ensureReturnsTable();
    final clauses = <String>[];
    final args = <Object?>[];
    if (from != null) {
      clauses.add('s.created_at >= ?');
      args.add(from.toIso8601String());
    }
    if (through != null) {
      clauses.add('s.created_at <= ?');
      args.add(through.toIso8601String());
    }
    final where = clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}';
    return db.rawQuery('''
      SELECT s.id AS sale_id, s.total, s.discount, s.payment_method,
             s.customer, s.created_at,
             si.id AS sale_item_id, si.product_id, si.quantity AS sold_quantity,
             si.unit_price, si.unit_cost, p.name AS product_name,
             COALESCE(r.returned_quantity, 0) AS returned_quantity,
             COALESCE(r.refunded_total, 0) AS refunded_total
      FROM sales s
      LEFT JOIN sale_items si ON si.sale_id = s.id
      LEFT JOIN products p ON p.id = si.product_id
      LEFT JOIN (
        SELECT sale_item_id, SUM(quantity) AS returned_quantity,
               SUM(refund_total) AS refunded_total
        FROM sale_returns GROUP BY sale_item_id
      ) r ON r.sale_item_id = si.id
      $where
      ORDER BY s.created_at DESC, si.id
      LIMIT ?
    ''', [...args, limit]);
  }

  Future<Map<String, Object?>> salesSummaryForPeriod({
    DateTime? from,
    DateTime? through,
  }) async {
    await _ensureReturnsTable();
    final clauses = <String>[];
    final args = <Object?>[];
    if (from != null) {
      clauses.add('created_at >= ?');
      args.add(from.toIso8601String());
    }
    if (through != null) {
      clauses.add('created_at <= ?');
      args.add(through.toIso8601String());
    }
    final where = clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}';
    final rows = await db.rawQuery('''
      SELECT COUNT(*) AS sale_count,
             COALESCE(SUM(total), 0) AS revenue,
             COALESCE(SUM(discount), 0) AS discounts
      FROM sales $where
    ''', args);
    final profitRows = await db.rawQuery('''
      SELECT COALESCE(SUM(si.quantity * (si.unit_price - si.unit_cost)), 0) AS gross_profit
      FROM sale_items si JOIN sales s ON s.id = si.sale_id
      $where
    ''', args);
    final returnsRows = await db.rawQuery('''
      SELECT COALESCE(SUM(r.refund_total), 0) AS refunds,
             COALESCE(SUM(r.quantity), 0) AS returned_units
      FROM sale_returns r JOIN sales s ON s.id = r.sale_id
      $where
    ''', args);
    return {
      ...rows.first,
      'gross_profit': profitRows.first['gross_profit'],
      'refunds': returnsRows.first['refunds'],
      'returned_units': returnsRows.first['returned_units'],
    };
  }

  Future<List<Map<String, Object?>>> returnsForSale(int saleId) async {
    await _ensureReturnsTable();
    return db.rawQuery('''
      SELECT r.*, p.name AS product_name
      FROM sale_returns r JOIN products p ON p.id = r.product_id
      WHERE r.sale_id = ? ORDER BY r.created_at DESC
    ''', [saleId]);
  }

  /// Records a stock-restocking return and its refund atomically.
  /// Refunds honor the original sale discount proportionally and cannot exceed
  /// either the item's sold units or the net value paid for the whole sale.
  Future<int> returnSaleItem({
    required int saleItemId,
    required int quantity,
    required String reason,
  }) async {
    InputValidation.positiveQuantity(quantity, field: 'quantity');
    await _ensureReturnsTable();
    return db.transaction((txn) async {
      final rows = await txn.rawQuery('''
        SELECT si.id, si.sale_id, si.product_id, si.quantity,
               si.unit_price, s.total AS sale_total
        FROM sale_items si JOIN sales s ON s.id = si.sale_id
        WHERE si.id = ? LIMIT 1
      ''', [saleItemId]);
      if (rows.isEmpty) throw StateError('Sale item not found');
      final item = rows.first;
      final soldQuantity = item['quantity'] as int;
      final prior = await txn.rawQuery(
        'SELECT COALESCE(SUM(quantity), 0) AS quantity FROM sale_returns WHERE sale_item_id = ?',
        [saleItemId],
      );
      final returnedQuantity = (prior.first['quantity'] as num).toInt();
      if (returnedQuantity + quantity > soldQuantity) {
        throw StateError('Return quantity exceeds the unreturned quantity');
      }
      final subtotalRows = await txn.rawQuery(
        'SELECT COALESCE(SUM(quantity * unit_price), 0) AS subtotal FROM sale_items WHERE sale_id = ?',
        [item['sale_id']],
      );
      final subtotal = (subtotalRows.first['subtotal'] as num).toDouble();
      final saleTotal = (item['sale_total'] as num).toDouble();
      final unitPrice = (item['unit_price'] as num).toDouble();
      final factor = subtotal == 0 ? 0.0 : saleTotal / subtotal;
      final refund = double.parse((quantity * unitPrice * factor).toStringAsFixed(2));
      final previousRefundRows = await txn.rawQuery(
        'SELECT COALESCE(SUM(refund_total), 0) AS amount FROM sale_returns WHERE sale_id = ?',
        [item['sale_id']],
      );
      final previousRefund = (previousRefundRows.first['amount'] as num).toDouble();
      if (previousRefund + refund > saleTotal + 0.01) {
        throw StateError('Refund exceeds the amount paid for the sale');
      }
      final now = DateTime.now().toIso8601String();
      final productId = item['product_id'] as int;
      final returnId = await txn.insert('sale_returns', {
        'sale_id': item['sale_id'],
        'sale_item_id': saleItemId,
        'product_id': productId,
        'quantity': quantity,
        'refund_total': refund,
        'reason': reason.trim(),
        'created_at': now,
      });
      await txn.rawUpdate(
        'UPDATE products SET quantity = quantity + ?, updated_at = ? WHERE id = ?',
        [quantity, now, productId],
      );
      await txn.insert('stock_movements', {
        'product_id': productId,
        'kind': 'sale_return',
        'quantity': quantity,
        'reference': 'return:$returnId',
        'note': reason.trim(),
        'created_at': now,
      });
      return returnId;
    });
  }
}
