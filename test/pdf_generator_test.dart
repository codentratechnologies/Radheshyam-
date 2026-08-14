import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:radhe_shyam/utils/pdf_generator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PdfGenerator Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({
        'user_company_name': 'TEST COMPANY',
        'user_company_logo': '',
      });
    });

    test('generate PDF with extra charges having custom titles', () async {
      final quotation = {
        'name': 'John Doe',
        'address': '123 Main St',
        'whatsapp': '9876543210',
        'pricePerSqFt': '150.00',
        'totalArea': '120.50',
        'totalPrice': 18075.0,
        'grandTotal': 19075.0,
        'sizes': [
          {'length': 10.0, 'width': 12.0, 'area': 120.0}
        ],
        'sizeSections': [
          {
            'title': 'Main Section',
            'sizes': [
              {'length': 10.0, 'width': 12.0, 'area': 120.0}
            ],
            'pricePerSqFt': 150.00,
            'totalArea': 120.0,
            'totalPrice': 18000.0,
          }
        ],
        'extraCharges': [
          {
            'title': 'Transport Charge',
            'qty': 1.0,
            'price': 500.0,
            'total': 500.0,
          },
          {
            'title': 'Installation Fee',
            'qty': 1.0,
            'price': 500.0,
            'total': 500.0,
          }
        ]
      };

      final pdfBytes = await PdfGenerator.generate(quotation);
      expect(pdfBytes, isNotNull);
      expect(pdfBytes.isNotEmpty, isTrue);
    });
  });
}
