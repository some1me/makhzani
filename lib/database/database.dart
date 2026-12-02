import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../utils/input_validation.dart';

class AppDatabase {
  AppDatabase._(this.db);

  final Database db;
  static final Future<AppDatabase> instance = _open();

  static Future<AppDatabase> _open() async {
    final path = p.join(await getDatabasesPath(), 'makhzani.db');
    final database = await openDatabase(
      path,
      version: 4,
      onCreate: _create,
      onUpgrade: _upgrade,
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
    );
    return AppDatabase._(database);
  }

  static Future<void> _create(Database db, int version) async {
    await db.execute('''CREATE TABLE products(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      barcode TEXT UNIQUE,
      price REAL NOT NULL DEFAULT 0 CHECK(price >= 0),
      cost REAL NOT NULL DEFAULT 0 CHECK(cost >= 0),
      quantity INTEGER NOT NULL DEFAULT 0 CHECK(quantity >= 0),
      is_active INTEGER NOT NULL DEFAULT 1 CHECK(is_active IN (0, 1)),
      updated_at TEXT NOT NULL
    )''');
    await db.execute('CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)');
    await db.execute('''CREATE TABLE sales(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      total REAL NOT NULL CHECK(total >= 0),
      discount REAL NOT NULL DEFAULT 0 CHECK(discount >= 0),
      payment_method TEXT NOT NULL DEFAULT 'cash',
      customer TEXT NOT NULL DEFAULT '',
      created_at TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE sale_items(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      sale_id INTEGER NOT NULL REFERENCES sales(id),
      product_id INTEGER NOT NULL REFERENCES products(id),
      quantity INTEGER NOT NULL CHECK(quantity > 0),
      unit_price REAL NOT NULL CHECK(unit_price >= 0),
      unit_cost REAL NOT NULL DEFAULT 0 CHECK(unit_cost >= 0)
    )''');
    await db.execute('''CREATE TABLE purchases(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      total REAL NOT NULL CHECK(total >= 0),
      supplier TEXT NOT NULL DEFAULT '',
      created_at TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE purchase_items(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      purchase_id INTEGER NOT NULL REFERENCES purchases(id),
      product_id INTEGER NOT NULL REFERENCES products(id),
      quantity INTEGER NOT NULL CHECK(quantity > 0),
      unit_cost REAL NOT NULL CHECK(unit_cost >= 0)
    )''');
    await db.execute('''CREATE TABLE stock_movements(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      product_id INTEGER NOT NULL REFERENCES products(id),
      kind TEXT NOT NULL,
      quantity INTEGER NOT NULL CHECK(quantity != 0),
      reference TEXT NOT NULL,
      note TEXT NOT NULL DEFAULT '',
      created_at TEXT NOT NULL
    )''');
    await _createIndexes(db);
  }

  static Future<void> _upgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute("ALTER TABLE sales ADD COLUMN discount REAL NOT NULL DEFAULT 0");
      await db.execute("ALTER TABLE sales ADD COLUMN payment_method TEXT NOT NULL DEFAULT 'cash'");
      await db.execute("ALTER TABLE purchases ADD COLUMN supplier TEXT NOT NULL DEFAULT ''");
      await db.execute('''CREATE TABLE IF NOT EXISTS purchase_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT, purchase_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL, quantity INTEGER NOT NULL, unit_cost REAL NOT NULL
      )''');
      await db.execute('''CREATE TABLE IF NOT EXISTS stock_movements(
        id INTEGER PRIMARY KEY AUTOINCREMENT, product_id INTEGER NOT NULL,
        kind TEXT NOT NULL, quantity INTEGER NOT NULL, reference TEXT NOT NULL,
        note TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL
      )''');
    }
    if (oldVersion < 3) {
      await db.execute("ALTER TABLE products ADD COLUMN cost REAL NOT NULL DEFAULT 0");
      await db.execute("ALTER TABLE sale_items ADD COLUMN unit_cost REAL NOT NULL DEFAULT 0");
      await db.execute("ALTER TABLE sales ADD COLUMN customer TEXT NOT NULL DEFAULT ''");
    }
    if (oldVersion < 4) {
      await db.execute('ALTER TABLE products ADD COLUMN is_active INTEGER NOT NULL DEFAULT 1');
    }
    await _createIndexes(db);
  }

  static Future<void> _createIndexes(Database db) async {
    await db.execute('CREATE INDEX IF NOT EXISTS idx_products_barcode ON products(barcode)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_products_active_name ON products(is_active, name COLLATE NOCASE)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_created ON sales(created_at)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_purchases_created ON purchases(created_at)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_stock_movements_product ON stock_movements(product_id, created_at)');
  }

  Future<List<Map<String, Object?>>> getProducts({String? query, bool includeInactive = false}) {
    final clauses = <String>[];
    final args = <Object?>[];
    if (!includeInactive) clauses.add('is_active = 1');
    if (query != null && query.trim().isNotEmpty) {
      clauses.add('(name LIKE ? OR barcode LIKE ?)');
      final term = '%${query.trim()}%';
      args.addAll([term, term]);
    }
    return db.query(
      'products',
      where: clauses.isEmpty ? null : clauses.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'name COLLATE NOCASE',
    );
  }

  Future<Map<String, Object?>?> findProductByBarcode(String barcode) async {
    final rows = await db.query(
      'products',
      where: 'barcode = ? AND is_active = 1',
      whereArgs: [InputValidation.barcode(barcode)],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> addProduct({
    required String name,
    required String barcode,
    required double price,
    required int quantity,
  }) async {
    final cleanName = InputValidation.productName(name);
    final cleanBarcode = InputValidation.barcode(barcode);
    final cleanPrice = InputValidation.nonNegativeAmount(price, field: 'price');
    final cleanQuantity = InputValidation.nonNegativeQuantity(quantity, field: 'quantity');

    await db.transaction((txn) async {
      final existing = cleanBarcode.isEmpty
          ? <Map<String, Object?>>[]
          : await txn.query('products', where: 'barcode = ?', whereArgs: [cleanBarcode], limit: 1);
      final now = DateTime.now().toIso8601String();
      if (existing.isEmpty) {
        final id = await txn.insert('products', {
          'name': cleanName,
          'barcode': cleanBarcode.isEmpty ? null : cleanBarcode,
          'price': cleanPrice,
          'quantity': cleanQuantity,
          'updated_at': now,
        });
        if (cleanQuantity > 0) {
          await txn.insert('stock_movements', {
            'product_id': id, 'kind': 'opening', 'quantity': cleanQuantity,
            'reference': 'product:$id', 'note': 'Initial stock', 'created_at': now,
          });
        }
      } else {
        final old = existing.first;
        final id = old['id'] as int;
        final oldQuantity = old['quantity'] as int;
        await txn.update('products', {
          'name': cleanName, 'price': cleanPrice, 'quantity': cleanQuantity,
          'is_active': 1, 'updated_at': now,
        }, where: 'id = ?', whereArgs: [id]);
        final delta = cleanQuantity - oldQuantity;
        if (delta != 0) {
          await txn.insert('stock_movements', {
            'product_id': id, 'kind': 'adjustment', 'quantity': delta,
            'reference': 'product:$id', 'note': 'Product import/update', 'created_at': now,
          });
        }
      }
    });
  }

  Future<void> updateProduct({
    required int id,
    required String name,
    required String barcode,
    required double price,
    required int quantity,
  }) async {
    final cleanName = InputValidation.productName(name);
    final cleanBarcode = InputValidation.barcode(barcode);
    final cleanPrice = InputValidation.nonNegativeAmount(price, field: 'price');
    final cleanQuantity = InputValidation.nonNegativeQuantity(quantity, field: 'quantity');
    await db.transaction((txn) async {
      final rows = await txn.query('products', where: 'id = ?', whereArgs: [id], limit: 1);
      if (rows.isEmpty) throw StateError('Product not found');
      if (cleanBarcode.isNotEmpty) {
        final conflicts = await txn.query(
          'products', where: 'barcode = ? AND id != ?', whereArgs: [cleanBarcode, id], limit: 1,
        );
        if (conflicts.isNotEmpty) throw StateError('Barcode already belongs to another product');
      }
      final oldQuantity = rows.first['quantity'] as int;
      final now = DateTime.now().toIso8601String();
      await txn.update('products', {
        'name': cleanName,
        'barcode': cleanBarcode.isEmpty ? null : cleanBarcode,
        'price': cleanPrice,
        'quantity': cleanQuantity,
        'updated_at': now,
      }, where: 'id = ?', whereArgs: [id]);
      final delta = cleanQuantity - oldQuantity;
      if (delta != 0) {
        await txn.insert('stock_movements', {
          'product_id': id, 'kind': 'adjustment', 'quantity': delta,
          'reference': 'product:$id', 'note': 'Product edited', 'created_at': now,
        });
      }
    });
  }

  /// Hides the product but preserves rows referenced by historical sales and purchases.
  Future<void> archiveProduct(int id) async {
    final changed = await db.update(
      'products',
      {'is_active': 0, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ? AND is_active = 1',
      whereArgs: [id],
    );
    if (changed == 0) throw StateError('Product not found or already archived');
  }

  Future<void> restoreProduct(int id) async {
    final changed = await db.update(
      'products',
      {'is_active': 1, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ? AND is_active = 0',
      whereArgs: [id],
    );
    if (changed == 0) throw StateError('Archived product not found');
  }

  Future<String?> getSetting(String key) async {
    final rows = await db.query('settings', columns: ['value'], where: 'key = ?', whereArgs: [key], limit: 1);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> setSetting(String key, String value) => db.insert(
        'settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  Future<List<Map<String, Object?>>> lowStock({int threshold = 5}) {
    if (threshold < 0) throw ArgumentError.value(threshold, 'threshold', 'Cannot be negative');
    return db.query(
      'products', where: 'quantity <= ? AND is_active = 1',
      whereArgs: [threshold], orderBy: 'quantity',
    );
  }

  Future<int> checkout({
    required Map<int, int> quantities,
    required double discount,
    required String paymentMethod,
    String customer = '',
  }) async {
    if (quantities.isEmpty) throw StateError('Cart is empty');
    InputValidation.nonNegativeAmount(discount, field: 'discount');
    InputValidation.paymentMethod(paymentMethod);
    return db.transaction((txn) async {
      double subtotal = 0;
      final items = <Map<String, Object?>>[];
      for (final entry in quantities.entries) {
        InputValidation.positiveQuantity(entry.value, field: 'quantity');
        final rows = await txn.query(
          'products', where: 'id = ? AND is_active = 1', whereArgs: [entry.key], limit: 1,
        );
        if (rows.isEmpty) throw StateError('Product no longer exists or is archived');
        final product = rows.first;
        if ((product['quantity'] as int) < entry.value) {
          throw StateError('Insufficient stock for ${product['name']}');
        }
        final price = InputValidation.nonNegativeAmount(
          (product['price'] as num).toDouble(), field: 'price',
        );
        final cost = InputValidation.nonNegativeAmount(
          ((product['cost'] as num?) ?? 0).toDouble(), field: 'cost',
        );
        subtotal += price * entry.value;
        items.add({
          'product_id': entry.key, 'quantity': entry.value,
          'unit_price': price, 'unit_cost': cost,
        });
      }
      InputValidation.discount(discount, subtotal);
      final saleId = await txn.insert('sales', {
        'total': subtotal - discount,
        'discount': discount,
        'payment_method': paymentMethod,
        'customer': customer.trim(),
        'created_at': DateTime.now().toIso8601String(),
      });
      for (final item in items) {
        final productId = item['product_id'] as int;
        final quantity = item['quantity'] as int;
        final now = DateTime.now().toIso8601String();
        final changed = await txn.rawUpdate(
          'UPDATE products SET quantity = quantity - ?, updated_at = ? WHERE id = ? AND quantity >= ? AND is_active = 1',
          [quantity, now, productId, quantity],
        );
        if (changed != 1) throw StateError('Stock changed during checkout');
        await txn.insert('sale_items', {...item, 'sale_id': saleId});
        await txn.insert('stock_movements', {
          'product_id': productId, 'kind': 'sale', 'quantity': -quantity,
          'reference': 'sale:$saleId', 'created_at': now,
        });
      }
      return saleId;
    });
  }

  Future<int> recordPurchase({
    required Map<int, int> quantities,
    required Map<int, double> costs,
    required String supplier,
  }) async {
    if (quantities.isEmpty) throw StateError('Purchase has no items');
    return db.transaction((txn) async {
      double total = 0;
      for (final entry in quantities.entries) {
        final quantity = InputValidation.positiveQuantity(entry.value, field: 'quantity');
        final cost = InputValidation.nonNegativeAmount(costs[entry.key] ?? 0, field: 'cost');
        final exists = await txn.query(
          'products', columns: ['id'], where: 'id = ? AND is_active = 1', whereArgs: [entry.key], limit: 1,
        );
        if (exists.isEmpty) throw StateError('Product not found or archived');
        total += quantity * cost;
        if (!total.isFinite) throw ArgumentError('Purchase total is too large');
      }
      final purchaseId = await txn.insert('purchases', {
        'total': total, 'supplier': supplier.trim(), 'created_at': DateTime.now().toIso8601String(),
      });
      for (final entry in quantities.entries) {
        final quantity = entry.value;
        final cost = costs[entry.key] ?? 0;
        final now = DateTime.now().toIso8601String();
        await txn.insert('purchase_items', {
          'purchase_id': purchaseId, 'product_id': entry.key,
          'quantity': quantity, 'unit_cost': cost,
        });
        await txn.rawUpdate(
          'UPDATE products SET quantity = quantity + ?, cost = ?, updated_at = ? WHERE id = ? AND is_active = 1',
          [quantity, cost, now, entry.key],
        );
        await txn.insert('stock_movements', {
          'product_id': entry.key, 'kind': 'purchase', 'quantity': quantity,
          'reference': 'purchase:$purchaseId', 'created_at': now,
        });
      }
      return purchaseId;
    });
  }

  Future<List<Map<String, Object?>>> getSales({DateTime? from, DateTime? through}) {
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
    return db.query(
      'sales', where: clauses.isEmpty ? null : clauses.join(' AND '),
      whereArgs: args.isEmpty ? null : args, orderBy: 'created_at DESC',
    );
  }

  Future<List<Map<String, Object?>>> getSaleItems(int saleId) => db.rawQuery('''
    SELECT si.*, p.name AS product_name, p.barcode
    FROM sale_items si JOIN products p ON p.id = si.product_id
    WHERE si.sale_id = ? ORDER BY si.id
  ''', [saleId]);

  Future<Map<String, Object?>> getSalesSummary({DateTime? from, DateTime? through}) async {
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
    final rows = await db.rawQuery('''
      SELECT COUNT(DISTINCT s.id) AS sale_count,
             COALESCE(SUM(DISTINCT s.total), 0) AS revenue,
             COALESCE(SUM(DISTINCT s.discount), 0) AS discounts,
             COALESCE(SUM(si.quantity * (si.unit_price - si.unit_cost)), 0) AS gross_profit
      FROM sales s LEFT JOIN sale_items si ON si.sale_id = s.id
      $where
    ''', args);
    return rows.first;
  }

  Future<List<Map<String, Object?>>> getPurchases() => db.query('purchases', orderBy: 'created_at DESC');

  Future<List<Map<String, Object?>>> getStockMovements({int limit = 200}) {
    if (limit < 1 || limit > 5000) throw ArgumentError.value(limit, 'limit', 'Use a value from 1 to 5000');
    return db.rawQuery('''
      SELECT m.*, p.name AS product_name, p.barcode
      FROM stock_movements m JOIN products p ON p.id = m.product_id
      ORDER BY m.created_at DESC LIMIT ?
    ''', [limit]);
  }

  Future<void> close() => db.close();
}
