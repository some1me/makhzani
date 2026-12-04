import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  bool _showArchived = false;
  bool _busy = false;

  String _label(AppProvider app, String ar, String en) =>
      app.locale.languageCode == 'ar' ? ar : en;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final items = _showArchived ? app.archivedProducts : app.products;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: Text(app.text('products'),
                    style: Theme.of(context).textTheme.titleLarge),
              ),
              TextButton.icon(
                onPressed: _busy ? null : () => _toggleArchived(app),
                icon: Icon(_showArchived ? Icons.inventory_2 : Icons.archive_outlined),
                label: Text(_showArchived
                    ? _label(app, 'المنتجات النشطة', 'Active')
                    : _label(app, 'المؤرشفة', 'Archived')),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _busy || _showArchived ? null : () => _editProduct(app),
                icon: const Icon(Icons.add),
                label: Text(app.text('add')),
              ),
            ],
          ),
        ),
        if (_busy) const LinearProgressIndicator(),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Text(_showArchived
                      ? _label(app, 'لا توجد منتجات مؤرشفة', 'No archived products')
                      : app.text('empty')),
                )
              : ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final product = items[index];
                    final id = product['id'] as int;
                    return ListTile(
                      title: Text('${product['name']}'),
                      subtitle: Text(
                        '${app.text('barcode')}: ${product['barcode'] ?? '—'}  ·  '
                        '${app.text('price')}: ${product['price']}  ·  '
                        '${app.text('stock')}: ${product['quantity']}',
                      ),
                      isThreeLine: true,
                      trailing: PopupMenuButton<String>(
                        tooltip: _label(app, 'إجراءات المنتج', 'Product actions'),
                        onSelected: (action) {
                          if (action == 'edit') _editProduct(app, product: product);
                          if (action == 'archive') _archiveProduct(app, id);
                          if (action == 'restore') _restoreProduct(app, id);
                        },
                        itemBuilder: (_) => _showArchived
                            ? [
                                PopupMenuItem(
                                  value: 'restore',
                                  child: Text(_label(app, 'استعادة', 'Restore')),
                                ),
                              ]
                            : [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text(_label(app, 'تعديل', 'Edit')),
                                ),
                                PopupMenuItem(
                                  value: 'archive',
                                  child: Text(_label(app, 'أرشفة', 'Archive')),
                                ),
                              ],
                        child: const Icon(Icons.more_vert),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _toggleArchived(AppProvider app) async {
    setState(() => _busy = true);
    try {
      if (!_showArchived) await app.refreshArchivedProducts();
      if (mounted) setState(() => _showArchived = !_showArchived);
    } catch (error) {
      _message('$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editProduct(AppProvider app, {Map<String, Object?>? product}) async {
    final formKey = GlobalKey<FormState>();
    final name = TextEditingController(text: '${product?['name'] ?? ''}');
    final barcode = TextEditingController(text: '${product?['barcode'] ?? ''}');
    final price = TextEditingController(text: '${product?['price'] ?? ''}');
    final quantity = TextEditingController(text: '${product?['quantity'] ?? '0'}');
    final editing = product != null;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(editing
            ? _label(app, 'تعديل المنتج', 'Edit product')
            : app.text('add')),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _field(name, app.text('name'), required: true),
                _field(barcode, app.text('barcode')),
                _field(price, app.text('price'), numeric: true, required: true),
                _field(quantity, app.text('quantity'), integer: true, required: true),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(app.text('cancel')),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: Text(app.text('save')),
          ),
        ],
      ),
    );

    if (accepted == true) {
      setState(() => _busy = true);
      try {
        final parsedPrice = double.parse(price.text.trim());
        final parsedQuantity = int.parse(quantity.text.trim());
        if (editing) {
          await app.updateProduct(
            id: product['id'] as int,
            name: name.text,
            barcode: barcode.text,
            price: parsedPrice,
            quantity: parsedQuantity,
          );
        } else {
          await app.addProduct(
            name: name.text,
            barcode: barcode.text,
            price: parsedPrice,
            quantity: parsedQuantity,
          );
        }
        _message(app.text('done'));
      } catch (error) {
        _message('${app.text('error')}: $error');
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }
    name.dispose();
    barcode.dispose();
    price.dispose();
    quantity.dispose();
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool numeric = false,
    bool integer = false,
    bool required = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TextFormField(
        controller: controller,
        keyboardType: numeric || integer
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        validator: (value) {
          final text = value?.trim() ?? '';
          if (required && text.isEmpty) return 'Required';
          if (integer && int.tryParse(text) == null) return 'Enter a whole number';
          if (numeric) {
            final parsed = double.tryParse(text);
            if (parsed == null || !parsed.isFinite) return 'Enter a valid number';
          }
          if ((integer || numeric) && text.isNotEmpty) {
            final parsed = num.tryParse(text);
            if (parsed == null || parsed < 0) return 'Must be zero or more';
          }
          return null;
        },
      ),
    );
  }

  Future<void> _archiveProduct(AppProvider app, int id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_label(app, 'أرشفة المنتج؟', 'Archive product?')),
        content: Text(_label(
          app,
          'سيختفي المنتج من البيع مع الاحتفاظ بسجلاته السابقة.',
          'The product will be hidden from sales while historical records are retained.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(app.text('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_label(app, 'أرشفة', 'Archive')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      await app.archiveProduct(id);
      _message(app.text('done'));
    } catch (error) {
      _message('${app.text('error')}: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreProduct(AppProvider app, int id) async {
    setState(() => _busy = true);
    try {
      await app.restoreProduct(id);
      await app.refreshArchivedProducts();
      _message(app.text('done'));
    } catch (error) {
      _message('${app.text('error')}: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}
