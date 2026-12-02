/// Shared input checks for values entered through the POS and inventory UI.
///
/// These checks intentionally have no Flutter or database dependencies so they
/// can be exercised in fast unit tests and reused by every write path.
class InputValidation {
  InputValidation._();

  static String productName(String value) {
    final cleaned = value.trim();
    if (cleaned.isEmpty) {
      throw ArgumentError.value(value, 'name', 'Product name is required');
    }
    if (cleaned.length > 200) {
      throw ArgumentError.value(value, 'name', 'Must be 200 characters or fewer');
    }
    return cleaned;
  }

  static String barcode(String value) {
    final cleaned = value.trim();
    if (cleaned.length > 128) {
      throw ArgumentError.value(value, 'barcode', 'Must be 128 characters or fewer');
    }
    return cleaned;
  }

  static double nonNegativeAmount(double value, {required String field}) {
    if (!value.isFinite || value < 0) {
      throw ArgumentError.value(value, field, 'Must be a finite, non-negative amount');
    }
    return value;
  }

  static int nonNegativeQuantity(int value, {required String field}) {
    if (value < 0) {
      throw ArgumentError.value(value, field, 'Cannot be negative');
    }
    return value;
  }

  static int positiveQuantity(int value, {required String field}) {
    if (value <= 0) {
      throw ArgumentError.value(value, field, 'Must be greater than zero');
    }
    return value;
  }

  static double discount(double value, double subtotal) {
    nonNegativeAmount(value, field: 'discount');
    nonNegativeAmount(subtotal, field: 'subtotal');
    if (value > subtotal) {
      throw ArgumentError.value(value, 'discount', 'Cannot exceed the subtotal');
    }
    return value;
  }

  static String paymentMethod(String value) {
    if (value != 'cash' && value != 'card') {
      throw ArgumentError.value(value, 'paymentMethod', 'Use cash or card');
    }
    return value;
  }
}
