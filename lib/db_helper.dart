import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';

class DbHelper {
  // Currently logged-in user (memory + shared_preferences mein store hoga)
  static dynamic _currentUser;

  // Dummy method taaki lib/main.dart par compile error na aaye
  static Future<dynamic> getDb() async {
    return null;
  }

  // Helper: Login/Register ke baad user aur JWT token save karne ke liye
  static Future<void> _saveSession(Map user, String? token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('saved_user', jsonEncode(user));
    if (token != null && token.isNotEmpty) {
      await prefs.setString('auth_token', token);
    }
    print('SAVING SESSION -> USER: $user | TOKEN: $token');
  }

  // --- AUTH (.NET Backend + SQL Server Se Connected) ---

  static Future<bool> isFirstTime() async {
    return _currentUser == null;
  }

  static Future<bool> userExists(String emailOrMobile) async {
    return false;
  }

  static Future<String?> registerUser(
      String name,
      String email,
      String mobile,
      String password,
      ) async {
    try {
      final res = await ApiService.register(
        name: name.trim(),
        email: email.trim().toLowerCase(),
        mobile: mobile.trim(),
        password: password.trim(),
      );

      if (res['status'] == 200) {
        final data = res['data'];
        _currentUser = {
          'id': data['id'] ?? data['user']?['id'] ?? 1,
          'name': name.trim(),
          'email': email.trim().toLowerCase(),
          'mobile': mobile.trim(),
          'is_logged_in': 1,
        };
        final token = data['token'] ?? data['Token'] ?? ApiService.authToken;
        await _saveSession(_currentUser, token);
        return null; // Null matlab SUCCESS
      } else {
        return res['data']?['message'] ?? 'Email already registered!';
      }
    } catch (e) {
      return 'Server connection error: $e';
    }
  }

  static Future<dynamic> loginUser(String emailOrMobile, String password) async {
    try {
      final res = await ApiService.login(
        emailOrMobile.trim().toLowerCase(),
        password.trim(),
      );

      if (res['status'] == 200) {
        final data = res['data'];
        print('LOGIN RESPONSE DATA: $data');
        final userObj = data['user'] ?? data;
        _currentUser = {
          'id': userObj['id'] ?? 1,
          'name': userObj['name'] ?? 'User',
          'email': userObj['email'] ?? emailOrMobile.trim().toLowerCase(),
          'mobile': userObj['mobile'] ?? '',
          'is_logged_in': 1,
        };
        final token = data['token'] ?? data['Token'] ?? ApiService.authToken;
        await _saveSession(_currentUser, token);
        return _currentUser;
      }
      return null;
    } catch (e) {
      print('LOGIN ERROR: $e');
      return null;
    }
  }

  static Future<dynamic> getLoggedInUser() async {
    if (_currentUser != null) return _currentUser;

    final prefs = await SharedPreferences.getInstance();
    final userStr = prefs.getString('saved_user');
    final token = prefs.getString('auth_token');

    if (userStr != null) {
      if (token != null && token.isNotEmpty) {
        ApiService.authToken = token;
      }
      _currentUser = jsonDecode(userStr);
      return _currentUser;
    }
    return null;
  }

  static Future<void> logout() async {
    _currentUser = null;
    ApiService.authToken = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('saved_user');
    await prefs.remove('auth_token');
  }

  static Future<void> deleteAccount(String email) async {
    if (_currentUser?['email'] == email) {
      await logout();
    }
  }

  // --- WISHLIST (.NET Backend + SQL Server Se Connected) ---

  static Future<List<int>> getWishlist(String email) async {
    int userId = _currentUser?['id'] ?? 1;
    try {
      return await ApiService.getWishlist(userId);
    } catch (e) {
      print('GET WISHLIST ERROR: $e');
      return [];
    }
  }

  static Future<void> toggleWishlistDb(String email, int productId) async {
    int userId = _currentUser?['id'] ?? 1;
    try {
      await ApiService.toggleWishlist(userId, productId);
    } catch (e) {
      print('TOGGLE WISHLIST ERROR: $e');
    }
  }

  // --- CART (.NET Backend + SQL Server Se Connected) ---

  static Future<List<dynamic>> getCart(String email) async {
    int userId = _currentUser?['id'] ?? 1;
    try {
      return await ApiService.getCart(userId);
    } catch (e) {
      print('GET CART ERROR: $e');
      return [];
    }
  }

  static Future<void> syncCart(String email, List cartItems) async {
    int userId = _currentUser?['id'] ?? 1;
    try {
      await ApiService.syncCart(userId, cartItems);
    } catch (e) {
      print('SYNC CART ERROR: $e');
    }
  }

  // --- ORDERS & DEPOSIT REFUND (.NET Backend + SQL Server Se Connected) ---

  static Future<void> saveOrders(String email, List items, String address) async {
    int userId = _currentUser?['id'] ?? 1;
    for (var item in items) {
      bool success = await ApiService.placeOrder(
        userId: userId,
        title: item['title'].toString(),
        mode: item['mode'].toString(),
        price: (item['price'] as num).toDouble(),
        depositAmount: ((item['deposit'] ?? 0) as num).toDouble(),
        address: address,
      );
      if (!success) {
        throw Exception('The backend did not save the order! (UserId: $userId)');
      }
    }
  }

  static Future<List<dynamic>> getUserOrders(String email) async {
    int userId = _currentUser?['id'] ?? 1;
    try {
      final list = await ApiService.getUserOrders(userId);
      // Backend ke camelCase keys ko main.dart ke snake_case keys mein map karein
      return list.map((o) {
        final rawDeposit = o['depositAmount'] ?? o['deposit_amount'] ?? 0;
        return {
          'id': o['id'],
          'title': o['title'] ?? '',
          'mode': o['mode'] ?? '',
          'price': (o['price'] as num?)?.round() ?? 0,
          'deposit_amount': (rawDeposit as num).round(),
          'return_status': o['returnStatus'] ?? o['return_status'] ?? 'Active',
          'order_date': o['orderDate'] ?? o['order_date'] ?? '',
          'address': o['address'] ?? '',
        };
      }).toList();
    } catch (e) {
      print('GET ORDERS ERROR: $e');
      return [];
    }
  }

  static Future<void> processDepositRefund(int orderId) async {
    await ApiService.requestReturn(orderId);
  }

  static Future<void> cancelOrder(int orderId, String reason) async {
    try {
      await ApiService.cancelOrder(orderId, reason);
    } catch (e) {
      print('CANCEL ORDER ERROR: $e');
    }
  }

  static Future<void> extendRentalOrder(int orderId, int newPrice, String newMode) async {
    try {
      await ApiService.extendOrder(orderId, newPrice, newMode);
    } catch (e) {
      print('EXTEND ORDER ERROR: $e');
    }
  }

  // --- REVIEWS (.NET Backend + SQL Server Se Connected) ---

  static Future<void> addReview(
      String productTitle,
      String userName,
      int rating,
      String comment,
      ) async {
    try {
      await ApiService.addReview(productTitle, userName, rating, comment.trim());
    } catch (e) {
      print('ADD REVIEW ERROR: $e');
    }
  }

  static Future<List<dynamic>> getReviews(String productTitle) async {
    try {
      return await ApiService.getReviews(productTitle);
    } catch (e) {
      print('GET REVIEWS ERROR: $e');
      return [];
    }
  }
}
