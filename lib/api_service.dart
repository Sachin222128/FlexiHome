import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiService {
  static const String baseUrl = 'http://localhost:5202/api';
  static String? authToken; // Login ke baad JWT token yahan save hoga

  // Helper: Protected calls ke liye header
  static Map<String, String> _authHeaders() => {
    'Content-Type': 'application/json',
    if (authToken != null) 'Authorization': 'Bearer $authToken',
  };

  // Helper: Raw product ko app ke INR aur Daily Rent format mein badalne ke liye
  static Map<String, dynamic> _mapProduct(dynamic item) {
    int buy = ((item['price'] as num).toDouble() * 90).round();
    int rentMonth = (buy * 0.08).round();
    int rentDay = (rentMonth / 30).round();
    if (rentDay < 10) rentDay = 10; // Minimum ₹10/day business rule

    return {
      'id': item['id'],
      'title': item['title'],
      'category': item['category'].toString().toLowerCase(),
      'description': item['description'] ?? '',
      'buyPrice': buy,
      'rentPrice': rentMonth,
      'dailyRent': rentDay,
      'rate': (item['rating']?['rate'] ?? 4.0),
      'count': (item['rating']?['count'] ?? 10),
      'image': item['image'],
    };
  }

  // 1. Apne ASP.NET Backend se saare products fetch karna
  static Future<List> fetchProducts(http.Client client) async {
    final res = await client
        .get(Uri.parse('$baseUrl/products'))
        .timeout(const Duration(seconds: 15));

    if (res.statusCode == 200) {
      List rawList = jsonDecode(res.body);
      return rawList.map((item) => _mapProduct(item)).toList();
    } else {
      throw Exception('Server Error: ${res.statusCode}');
    }
  }

  // 1B. Search, Filter, Sorting aur Pagination ke saath products fetch karna
  static Future<List> fetchFilteredProducts({
    String? search,
    String? category,
    double? minPrice,
    double? maxPrice,
    String? sortBy,
    int page = 1,
    int pageSize = 20,
  }) async {
    final queryParams = <String, String>{
      'page': page.toString(),
      'pageSize': pageSize.toString(),
    };

    if (search != null && search.trim().isNotEmpty) {
      queryParams['search'] = search.trim();
    }
    if (category != null && category.trim().isNotEmpty && category != 'All') {
      queryParams['category'] = category.trim();
    }
    if (minPrice != null) {
      queryParams['minPrice'] = minPrice.toString();
    }
    if (maxPrice != null) {
      queryParams['maxPrice'] = maxPrice.toString();
    }
    if (sortBy != null && sortBy.trim().isNotEmpty) {
      queryParams['sortBy'] = sortBy.trim();
    }

    final uri = Uri.parse('$baseUrl/products/filter')
        .replace(queryParameters: queryParams);

    final res = await http.get(uri).timeout(const Duration(seconds: 15));

    if (res.statusCode == 200) {
      final body = jsonDecode(res.body);
      List rawList = body['data'];
      return rawList.map((item) => _mapProduct(item)).toList();
    } else {
      throw Exception('Server Error: ${res.statusCode}');
    }
  }

  // 1C. Single Product Detail API (ID ke base par)
  static Future<dynamic> fetchProductById(int id) async {
    final res = await http
        .get(Uri.parse('$baseUrl/products/$id'))
        .timeout(const Duration(seconds: 15));

    if (res.statusCode == 200) {
      return _mapProduct(jsonDecode(res.body));
    } else {
      throw Exception('Product not found (${res.statusCode})');
    }
  }

  // 2. Start & End Date se Total Days aur Total Rent calculate karna
  static Map<String, int> calculateRentalBill(
      DateTime start,
      DateTime end,
      int dailyRent,
      ) {
    int totalDays = end.difference(start).inDays + 1;
    if (totalDays < 1) totalDays = 1;
    return {
      'days': totalDays,
      'totalRent': totalDays * dailyRent,
    };
  }

  // 3. Rental item par Refundable Security Deposit calculate karna
  static int calculateSecurityDeposit(String mode, int dailyRent, int qty) {
    if (mode != 'Rent') return 0;
    int singleDeposit = dailyRent * 5;
    if (singleDeposit < 200) singleDeposit = 200;
    return singleDeposit * qty;
  }

  // 4. Promo Code Discount Check
  static int getPromoDiscount(String code, int rentTotal, int buyTotal) {
    String promo = code.trim().toUpperCase();
    int grandSub = rentTotal + buyTotal;
    if (promo == 'RENT20') {
      if (rentTotal > 0) {
        return (rentTotal * 20) ~/ 100;
      }
    } else if (promo == 'FIRST100') {
      if (grandSub >= 500) {
        return 100;
      }
    }
    return 0;
  }

  // ==========================================
  // 5. AUTH & ORDERS METHODS
  // ==========================================

  // User Register (Signup)
  static Future<dynamic> register({
    required String name,
    required String email,
    required String mobile,
    required String password,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/auth/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'name': name,
        'email': email,
        'mobile': mobile,
        'password': password,
        'walletBalance': 5000,
      }),
    );
    final data = jsonDecode(res.body);
    if (res.statusCode == 200) {
      final token = data['token'] ?? data['Token'] ?? data['accessToken'];
      if (token != null) {
        authToken = token.toString();
      }
    }
    print('API REGISTER STATUS: ${res.statusCode} | DATA: $data | TOKEN: $authToken');
    return {'status': res.statusCode, 'data': data};
  }

  // User Login
  static Future<dynamic> login(
      String email,
      String password,
      ) async {
    final res = await http.post(
      Uri.parse('$baseUrl/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    final data = jsonDecode(res.body);
    if (res.statusCode == 200) {
      final token = data['token'] ?? data['Token'] ?? data['accessToken'];
      if (token != null) {
        authToken = token.toString(); // Token automatically save ho jayega
      }
    }
    print('API LOGIN STATUS: ${res.statusCode} | DATA: $data | TOKEN: $authToken');
    return {'status': res.statusCode, 'data': data};
  }

  // Logged-in User Profile & Wallet Balance (JWT token ke saath)
  static Future<dynamic> getMyProfile() async {
    final res = await http.get(
      Uri.parse('$baseUrl/users/me'),
      headers: _authHeaders(),
    );
    if (res.statusCode == 200) {
      return jsonDecode(res.body);
    }
    return null;
  }

  // Order Save Karna
  static Future<bool> placeOrder({
    required int userId,
    required String title,
    required String mode,
    required double price,
    required double depositAmount,
    required String address,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/orders'),
      headers: _authHeaders(),
      body: jsonEncode({
        'userId': userId,
        'title': title,
        'mode': mode,
        'price': price,
        'depositAmount': depositAmount,
        'address': address,
      }),
    );
    return res.statusCode == 200;
  }

  // User Ke Saare Orders Lana
  static Future<List> getUserOrders(int userId) async {
    final res = await http.get(
      Uri.parse('$baseUrl/orders/user/$userId'),
      headers: _authHeaders(),
    );
    if (res.statusCode == 200) {
      return jsonDecode(res.body);
    }
    return [];
  }

  // Order Return Request
  static Future<bool> requestReturn(int orderId) async {
    final res = await http.put(
      Uri.parse('$baseUrl/orders/$orderId/return'),
      headers: _authHeaders(),
    );
    return res.statusCode == 200;
  }

  // ==========================================
  // 6. WISHLIST, CART, REVIEWS, CANCEL & EXTEND (NAYA)
  // ==========================================

  // User ki Wishlist Product IDs lana
  static Future<List<int>> getWishlist(int userId) async {
    final res = await http.get(
      Uri.parse('$baseUrl/wishlist/user/$userId'),
      headers: _authHeaders(),
    );
    if (res.statusCode == 200) {
      List data = jsonDecode(res.body);
      return List<int>.from(data);
    }
    return [];
  }

  // Wishlist item add ya remove karna
  static Future<bool> toggleWishlist(int userId, int productId) async {
    final res = await http.post(
      Uri.parse('$baseUrl/wishlist/toggle'),
      headers: _authHeaders(),
      body: jsonEncode({
        'userId': userId,
        'productId': productId,
      }),
    );
    return res.statusCode == 200;
  }

  // User ka saved Cart lana
  static Future<List> getCart(int userId) async {
    final res = await http.get(
      Uri.parse('$baseUrl/cart/user/$userId'),
      headers: _authHeaders(),
    );
    if (res.statusCode == 200) {
      List rawList = jsonDecode(res.body);
      return rawList.map((c) {
        return {
          'id': c['productId'],
          'title': c['title'],
          'image': c['image'],
          'category': c['category'],
          'rate': c['rate'],
          'mode': c['mode'],
          'dateRange': c['dateRange'],
          'days': c['days'],
          'unitPrice': c['unitPrice'],
          'qty': c['qty'],
        };
      }).toList();
    }
    return [];
  }

  // Cart items ko SQL Server mein sync karna
  static Future<bool> syncCart(int userId, List cartItems) async {
    List bodyList = cartItems.map((c) {
      return {
        'userId': userId,
        'productId': c['id'],
        'title': c['title'],
        'image': c['image'] ?? '',
        'category': c['category'] ?? '',
        'rate': (c['rate'] ?? 4.0).toDouble(),
        'mode': c['mode'],
        'dateRange': c['dateRange'] ?? '',
        'days': c['days'] ?? 1,
        'unitPrice': c['unitPrice'],
        'qty': c['qty'],
      };
    }).toList();

    final res = await http.put(
      Uri.parse('$baseUrl/cart/user/$userId/sync'),
      headers: _authHeaders(),
      body: jsonEncode(bodyList),
    );
    return res.statusCode == 200;
  }

  // Product ke saare Reviews lana
  static Future<List> getReviews(String productTitle) async {
    final uri = Uri.parse('$baseUrl/reviews')
        .replace(queryParameters: {'productTitle': productTitle});
    final res = await http.get(uri);
    if (res.statusCode == 200) {
      List rawList = jsonDecode(res.body);
      return rawList.map((r) {
        return {
          'product_title': r['productTitle'],
          'user_name': r['userName'],
          'rating': r['rating'],
          'comment': r['comment'],
          'review_date': r['reviewDate'],
        };
      }).toList();
    }
    return [];
  }

  // Naya Review save karna
  static Future<bool> addReview(
      String productTitle,
      String userName,
      int rating,
      String comment,
      ) async {
    final res = await http.post(
      Uri.parse('$baseUrl/reviews'),
      headers: _authHeaders(),
      body: jsonEncode({
        'productTitle': productTitle,
        'userName': userName,
        'rating': rating,
        'comment': comment,
      }),
    );
    return res.statusCode == 200;
  }

  // Order Cancel karna
  static Future<bool> cancelOrder(int orderId, String reason) async {
    final res = await http.put(
      Uri.parse('$baseUrl/orders/$orderId/cancel'),
      headers: _authHeaders(),
      body: jsonEncode({'reason': reason}),
    );
    return res.statusCode == 200;
  }

  // Rental Order Extend karna
  static Future<bool> extendOrder(
      int orderId,
      int newPrice,
      String newMode,
      ) async {
    final res = await http.put(
      Uri.parse('$baseUrl/orders/$orderId/extend'),
      headers: _authHeaders(),
      body: jsonEncode({
        'newPrice': newPrice,
        'newMode': newMode,
      }),
    );
    return res.statusCode == 200;
  }
}