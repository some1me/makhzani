import 'package:flutter/material.dart';
import '../database/database.dart';
import '../utils/input_validation.dart';

class AppProvider extends ChangeNotifier {
  AppProvider(this.database);
  final AppDatabase database;
  Locale _locale = const Locale('ar');
  Locale get locale => _locale;
  List<Map<String, Object?>> products = [];
  List<Map<String, Object?>> archivedProducts = [];
  final Map<int, int> cart = {};

  Future<void> loadData() async {
    _locale = Locale(await database.getSetting('language') ?? 'ar');
    await refreshProducts(notify: false);
    await refreshArchivedProducts(notify: false);
    notifyListeners();
  }

  Future<void> setLanguage(String language) async {
    if (language != 'ar' && language != 'en') {
      throw ArgumentError.value(language, 'language', 'Use ar or en');
    }
    await database.setSetting('language', language);
    _locale = Locale(language);
    notifyListeners();
  }

  Future<void> refreshProducts({bool notify = true}) async {
    products = await database.getProducts();
    if (notify) notifyListeners();
  }

  Future<void> refreshArchivedProducts({bool notify = true}) async {
    final allProducts = await database.getProducts(includeInactive: true);
    archivedProducts = allProducts.where((product) => product['is_active'] == 0).toList();
    if (notify) notifyListeners();
  }

  Future<void> addProduct({
    required String name,
    required String barcode,
    required double price,
    required int quantity,
  }) async {
    await database.addProduct(
      name: InputValidation.productName(name),
      barcode: InputValidation.barcode(barcode),
      price: InputValidation.nonNegativeAmount(price, field: 'price'),
      quantity: InputValidation.nonNegativeQuantity(quantity, field: 'quantity'),
    );
    await refreshProducts(notify: false);
    await refreshArchivedProducts(notify: false);
    notifyListeners();
  }

  Future<void> updateProduct({
    required int id,
    required String name,
    required String barcode,
    required double price,
    required int quantity,
  }) async {
    await database.updateProduct(
      id: id,
      name: InputValidation.productName(name),
      barcode: InputValidation.barcode(barcode),
      price: InputValidation.nonNegativeAmount(price, field: 'price'),
      quantity: InputValidation.nonNegativeQuantity(quantity, field: 'quantity'),
    );
    await refreshProducts(notify: false);
    await refreshArchivedProducts(notify: false);
    notifyListeners();
  }

  Future<void> archiveProduct(int id) async {
    await database.archiveProduct(id);
    await refreshProducts(notify: false);
    await refreshArchivedProducts(notify: false);
    cart.remove(id);
    notifyListeners();
  }

  Future<void> restoreProduct(int id) async {
    await database.restoreProduct(id);
    await refreshProducts(notify: false);
    await refreshArchivedProducts(notify: false);
    notifyListeners();
  }

  void addToCart(Map<String, Object?> product) {
    final id = product['id'];
    final stock = product['quantity'];
    if (id is! int || stock is! int) {
      throw StateError('Invalid product record');
    }
    final next = (cart[id] ?? 0) + 1;
    if (next > stock) throw StateError('Insufficient stock');
    cart[id] = next;
    notifyListeners();
  }

  void changeCartQuantity(int productId, int amount) {
    final product = products.where((item) => item['id'] == productId).firstOrNull;
    if (product == null) {
      cart.remove(productId);
      notifyListeners();
      return;
    }
    final stock = product['quantity'];
    if (stock is! int) throw StateError('Invalid product stock');
    final next = (cart[productId] ?? 0) + amount;
    if (next <= 0) {
      cart.remove(productId);
    } else if (next <= stock) {
      cart[productId] = next;
    }
    notifyListeners();
  }

  void clearCart() {
    cart.clear();
    notifyListeners();
  }

  double get cartSubtotal => cart.entries.fold(0, (sum, entry) {
        final product = products.where((item) => item['id'] == entry.key).firstOrNull;
        if (product == null) return sum;
        final price = product['price'];
        if (price is! num) throw StateError('Invalid product price');
        return sum + price.toDouble() * entry.value;
      });

  Future<int> checkout({double discount = 0, String paymentMethod = 'cash'}) async {
    if (cart.isEmpty) throw StateError('Cart is empty');
    final cleanDiscount = InputValidation.discount(discount, cartSubtotal);
    final cleanPaymentMethod = InputValidation.paymentMethod(paymentMethod);
    final id = await database.checkout(
      quantities: Map<int, int>.of(cart),
      discount: cleanDiscount,
      paymentMethod: cleanPaymentMethod,
    );
    cart.clear();
    await refreshProducts(notify: false);
    notifyListeners();
    return id;
  }

  Future<int> recordPurchase({
    required Map<int, int> quantities,
    required Map<int, double> costs,
    required String supplier,
  }) async {
    if (quantities.isEmpty) throw StateError('Purchase has no items');
    for (final entry in quantities.entries) {
      InputValidation.positiveQuantity(entry.value, field: 'quantity');
      InputValidation.nonNegativeAmount(costs[entry.key] ?? 0, field: 'cost');
    }
    final id = await database.recordPurchase(
      quantities: quantities,
      costs: costs,
      supplier: supplier.trim(),
    );
    await refreshProducts();
    return id;
  }

  String text(String key) {
    final en = _locale.languageCode == 'en';
    const values = <String, List<String>>{
      'app': ['مخزني', 'Makhzani'],
      'sales': ['البيع', 'Sales'],
      'products': ['المنتجات', 'Products'],
      'purchases': ['المشتريات', 'Purchases'],
      'reports': ['التقارير', 'Reports'],
      'settings': ['الإعدادات', 'Settings'],
      'language': ['اللغة', 'Language'],
      'arabic': ['العربية', 'Arabic'],
      'english': ['الإنجليزية', 'English'],
      'inventory_report': ['تصدير تقرير المخزون Excel', 'Export inventory report to Excel'],
      'template': ['تنزيل نموذج المنتجات Excel', 'Download product Excel template'],
      'import': ['استيراد المنتجات من Excel', 'Import products from Excel'],
      'name': ['اسم المنتج', 'Product name'],
      'barcode': ['الباركود', 'Barcode'],
      'price': ['سعر البيع', 'Selling price'],
      'quantity': ['الكمية', 'Quantity'],
      'add': ['إضافة منتج', 'Add product'],
      'save': ['حفظ', 'Save'],
      'empty': ['لا توجد منتجات بعد', 'No products yet'],
      'done': ['تم بنجاح', 'Completed'],
      'cancel': ['إلغاء', 'Cancel'],
      'stock': ['المخزون', 'Stock'],
      'scan': ['مسح باركود', 'Scan barcode'],
      'checkout': ['إتمام البيع', 'Complete sale'],
      'cart': ['سلة البيع', 'Cart'],
      'discount': ['الخصم', 'Discount'],
      'payment': ['طريقة الدفع', 'Payment method'],
      'cash': ['نقداً', 'Cash'],
      'card': ['بطاقة', 'Card'],
      'total': ['الإجمالي', 'Total'],
      'supplier': ['المورد', 'Supplier'],
      'record_purchase': ['تسجيل مشتريات', 'Record purchase'],
      'low_stock': ['مخزون منخفض', 'Low stock'],
      'no_products': ['أضف منتجات للبدء', 'Add products to get started'],
      'error': ['خطأ', 'Error'],
      'search': ['بحث', 'Search'],
    };
    final pair = values[key];
    return pair == null ? key : pair[en ? 1 : 0];
  }
}
