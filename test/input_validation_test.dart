import 'package:flutter_test/flutter_test.dart';
import 'package:makhzani/utils/input_validation.dart';

void main() {
  group('InputValidation', () {
    test('trims product names and barcodes', () {
      expect(InputValidation.productName('  Tea  '), 'Tea');
      expect(InputValidation.barcode('  12345  '), '12345');
    });

    test('rejects empty or oversized product names', () {
      expect(() => InputValidation.productName('  '), throwsArgumentError);
      expect(
        () => InputValidation.productName(List.filled(201, 'x').join()),
        throwsArgumentError,
      );
    });

    test('rejects oversized barcode', () {
      expect(
        () => InputValidation.barcode(List.filled(129, '1').join()),
        throwsArgumentError,
      );
    });

    test('rejects non-finite or negative monetary values', () {
      expect(() => InputValidation.nonNegativeAmount(double.nan, field: 'price'), throwsArgumentError);
      expect(() => InputValidation.nonNegativeAmount(double.infinity, field: 'price'), throwsArgumentError);
      expect(() => InputValidation.nonNegativeAmount(-0.01, field: 'price'), throwsArgumentError);
      expect(InputValidation.nonNegativeAmount(0, field: 'price'), 0);
    });

    test('requires positive purchase quantities', () {
      expect(InputValidation.positiveQuantity(2, field: 'quantity'), 2);
      expect(() => InputValidation.positiveQuantity(0, field: 'quantity'), throwsArgumentError);
      expect(() => InputValidation.nonNegativeQuantity(-1, field: 'quantity'), throwsArgumentError);
    });

    test('rejects discounts above subtotal and unsupported payment methods', () {
      expect(InputValidation.discount(2, 10), 2);
      expect(() => InputValidation.discount(11, 10), throwsArgumentError);
      expect(() => InputValidation.discount(double.nan, 10), throwsArgumentError);
      expect(InputValidation.paymentMethod('cash'), 'cash');
      expect(InputValidation.paymentMethod('card'), 'card');
      expect(() => InputValidation.paymentMethod('wire'), throwsArgumentError);
    });
  });
}
