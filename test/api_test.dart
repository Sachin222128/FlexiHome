import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hybrid_rental_store/api_service.dart';
void main() {
  group('FlexiHome Real API & Business Logic Tests', () {
    // TEST 1: Real FakeStore API ke exact JSON structure par price & rating check
    test('Parses real FakeStore product JSON and calculates INR prices', () async {
      final fakeClient = MockClient((request) async {
        final realSampleJson = jsonEncode([
          {
            'id': 1,
            'title': 'Fjallraven - Foldsack No. 1 Backpack',
            'price': 109.95, // 109.95 * 80 = 8796 -> 8% = 704 -> /30 = 23/day
            'description': 'Your perfect pack for everyday use.',
            'category': "Men's Clothing",
            'image': 'https://fakestoreapi.com/img/81fPKd-2AYL._AC_SL1500_t.png',
            'rating': {'rate': 3.9, 'count': 120},
          },
        ]);
        return http.Response(realSampleJson, 200);
      });
      final products = await ApiService.fetchProducts(fakeClient);
      expect(products.length, 1);
      expect(products[0]['category'], "men's clothing");
      expect(products[0]['buyPrice'], 8796);
      expect(products[0]['dailyRent'], 23);
      expect(products[0]['rate'], 3.9);
    });
    // TEST 2: Edge Case — Low price ($2) + Missing rating/description (Null Safety)
    test('Applies ₹10 minimum daily rent and handles missing fields safely', () async {
      final fakeClient = MockClient((request) async {
        final incompleteJson = jsonEncode([
          {
            'id': 2,
            'title': 'USB Cable',
            'price': 2.0, // Bahut sasta item
            'category': 'Electronics',
            'image': 'https://example.com/usb.png',
            // description aur rating jaan-boojh kar nahi diye
          },
        ]);
        return http.Response(incompleteJson, 200);
      });

      final products = await ApiService.fetchProducts(fakeClient);

      expect(products[0]['dailyRent'], 10); // Minimum ₹10/day rule
      expect(products[0]['rate'], 4.0); // Default fallback rating
      expect(products[0]['description'], ''); // Empty string fallback
    });

    // TEST 3: Server Error (500) par Exception throw honi chahiye
    test('Throws Exception when API fails with 500 error', () async {
      final errorClient = MockClient((request) async => http.Response('Server Down', 500));
      expect(() async => await ApiService.fetchProducts(errorClient), throwsException);
    });

    // TEST 4: Rental Date Picker (Valid range + Invalid past end-date)
    test('Calculates inclusive rental days and blocks negative duration', () {
      final normalBill = ApiService.calculateRentalBill(
        DateTime(2026, 12, 10),
        DateTime(2026, 12, 14),
        30,
      );
      expect(normalBill['days'], 5);
      expect(normalBill['totalRent'], 150);
      final wrongDateBill = ApiService.calculateRentalBill(
        DateTime(2026, 12, 20),
        DateTime(2026, 12, 15),
        30,
      );
      expect(wrongDateBill['days'], 1);
      expect(wrongDateBill['totalRent'], 30);
    });
  });
  // Test 5: Security Deposit Calculation (Rent vs Buy & Minimum ₹200 rule)
  test('Security Deposit calculates 5x daily rent with min 200 and 0 for Buy', () {
    expect(ApiService.calculateSecurityDeposit('Buy', 50, 2), 0); // Buy par ₹0
    expect(ApiService.calculateSecurityDeposit('Rent', 10, 1), 200); // 10*5=50 -> min ₹200
    expect(ApiService.calculateSecurityDeposit('Rent', 60, 2), 600); // (60*5)*2 = ₹600
  });
  // Test 6: Promo Code Discount Engine (RENT20 & FIRST100)
  test('Promo codes RENT20 and FIRST100 apply valid discounts', () {
    expect(ApiService.getPromoDiscount('RENT20', 500, 200), 100); // 20% of 500 = ₹100
    expect(ApiService.getPromoDiscount('FIRST100', 200, 300), 100); // Total 500 >= 500 -> ₹100
    expect(ApiService.getPromoDiscount('FIRST100', 100, 200), 0); // Total 300 < 500 -> ₹0
    expect(ApiService.getPromoDiscount('WRONG50', 500, 500), 0); // Invalid code -> ₹0
  });
}
