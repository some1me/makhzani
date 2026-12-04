import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../database/sales_operations.dart';
import '../providers/app_provider.dart';

class SalesHistoryScreen extends StatefulWidget {
  const SalesHistoryScreen({super.key});

  @override
  State<SalesHistoryScreen> createState() => _SalesHistoryScreenState();
}

class _SalesHistoryScreenState extends State<SalesHistoryScreen> {
  DateTime? _from;
  DateTime? _through;
  bool _busy = false;
  List<Map<String, Object?>> _rows = [];
  Map<String, Object?> _summary = {};

  String _label(AppProvider app, String ar, String en) =>
      app.locale.languageCode == 'ar' ? ar : en;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  Future<void> _reload() async {
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      final db = context.read<AppProvider>().database;
      final rows = await db.salesWithItems(from: _from, through: _through);
      final summary = await db.salesSummaryForPeriod(from: _from, through: _through);
      if (mounted) setState(() { _rows = rows; _summary = summary; });
    } catch (error) {
      _message('$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final bySale = <int, List<Map<String, Object?>>>{};
    for (final row in _rows) {
      final id = row['sale_id'] as int;
      bySale.putIfAbsent(id, () => []).add(row);
    }
    return Scaffold(
      appBar: AppBar(title: Text(_label(app, 'سجل المبيعات', 'Sales history'))),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _chooseDate(isFrom: true),
                icon: const Icon(Icons.calendar_today),
                label: Text(_dateLabel(app, _from, isFrom: true)),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _chooseDate(isFrom: false),
                icon: const Icon(Icons.event),
                label: Text(_dateLabel(app, _through, isFrom: false)),
              ),
              TextButton.icon(
                onPressed: _busy || (_from == null && _through == null)
                    ? null
                    : () { setState(() { _from = null; _through = null; }); _reload(); },
                icon: const Icon(Icons.clear),
                label: Text(_label(app, 'مسح التواريخ', 'Clear dates')),
              ),
            ]),
            const SizedBox(height: 12),
            Card(child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_label(app, 'ملخص الفترة', 'Period summary'), style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                _metric(app, 'عدد المبيعات', 'Sales', _summary['sale_count'] ?? 0),
                _metric(app, 'الإيرادات', 'Revenue', _money(_summary['revenue'])),
                _metric(app, 'الخصومات', 'Discounts', _money(_summary['discounts'])),
                _metric(app, 'الربح الإجمالي التقديري', 'Estimated gross profit', _money(_summary['gross_profit'])),
                _metric(app, 'المبالغ المستردة', 'Refunds', _money(_summary['refunds'])),
                _metric(app, 'الوحدات المرتجعة', 'Returned units', _summary['returned_units'] ?? 0),
              ]),
            )),
            if (_busy) const LinearProgressIndicator(),
            const SizedBox(height: 8),
            if (bySale.isEmpty && !_busy)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(child: Text(_label(app, 'لا توجد مبيعات في هذه الفترة', 'No sales in this period'))),
              ),
            ...bySale.entries.map((entry) {
              final sale = entry.value.first;
              final date = '${sale['created_at']}'.replaceFirst('T', ' ');
              return Card(
                child: ExpansionTile(
                  title: Text('${_label(app, 'فاتورة', 'Sale')} #${entry.key} · ${_money(sale['total'])}'),
                  subtitle: Text('$date · ${sale['payment_method']}'),
                  children: [
                    if (sale['customer'] != null && '${sale['customer']}'.isNotEmpty)
                      ListTile(title: Text('${_label(app, 'العميل', 'Customer')}: ${sale['customer']}')),
                    ...entry.value.where((row) => row['sale_item_id'] != null).map((item) {
                      final sold = item['sold_quantity'] as int;
                      final returned = (item['returned_quantity'] as num).toInt();
                      final remaining = sold - returned;
                      return ListTile(
                        title: Text('${item['product_name']}'),
                        subtitle: Text('${_label(app, 'المباع', 'Sold')}: $sold · ${_label(app, 'المرتجع', 'Returned')}: $returned'),
                        trailing: remaining > 0
                            ? TextButton(
                                onPressed: _busy ? null : () => _returnItem(app, item, remaining),
                                child: Text(_label(app, 'إرجاع', 'Return')),
                              )
                            : null,
                      );
                    }),
                    if (entry.value.every((item) => item['sale_item_id'] == null))
                      ListTile(title: Text(_label(app, 'لا توجد تفاصيل أصناف', 'No item details'))),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _metric(AppProvider app, String ar, String en, Object value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(_label(app, ar, en)),
          Text('$value'),
        ]),
      );

  String _money(Object? value) => '${((value as num?) ?? 0).toStringAsFixed(2)}';

  String _dateLabel(AppProvider app, DateTime? date, {required bool isFrom}) {
    if (date == null) return _label(app, isFrom ? 'من تاريخ' : 'إلى تاريخ', isFrom ? 'From date' : 'Through date');
    return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  Future<void> _chooseDate({required bool isFrom}) async {
    final now = DateTime.now();
    final chosen = await showDatePicker(
      context: context,
      initialDate: (isFrom ? _from : _through) ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 5),
    );
    if (chosen == null) return;
    setState(() {
      if (isFrom) {
        _from = DateTime(chosen.year, chosen.month, chosen.day);
      } else {
        _through = DateTime(chosen.year, chosen.month, chosen.day, 23, 59, 59, 999);
      }
    });
    await _reload();
  }

  Future<void> _returnItem(AppProvider app, Map<String, Object?> item, int remaining) async {
    final quantity = TextEditingController(text: '1');
    final reason = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_label(app, 'تسجيل إرجاع', 'Record return')),
        content: Form(key: formKey, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(
            controller: quantity,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: _label(app, 'الكمية (المتبقي $remaining)', 'Quantity (up to $remaining)')),
            validator: (value) {
              final parsed = int.tryParse(value ?? '');
              if (parsed == null || parsed <= 0 || parsed > remaining) return _label(app, 'أدخل كمية صالحة', 'Enter a valid quantity');
              return null;
            },
          ),
          TextFormField(controller: reason, decoration: InputDecoration(labelText: _label(app, 'سبب الإرجاع (اختياري)', 'Reason (optional)'))),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(app.text('cancel'))),
          FilledButton(onPressed: () { if (formKey.currentState!.validate()) Navigator.pop(dialogContext, true); }, child: Text(_label(app, 'تأكيد الإرجاع', 'Confirm return'))),
        ],
      ),
    );
    if (accepted == true) {
      setState(() => _busy = true);
      try {
        await app.database.returnSaleItem(
          saleItemId: item['sale_item_id'] as int,
          quantity: int.parse(quantity.text),
          reason: reason.text,
        );
        await app.refreshProducts();
        await _reload();
        _message(_label(app, 'تم تسجيل الإرجاع وإضافة الكمية للمخزون', 'Return recorded and stock restored'));
      } catch (error) {
        _message('${app.text('error')}: $error');
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }
    quantity.dispose();
    reason.dispose();
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }
}
