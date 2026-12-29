import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'db_helper.dart';
import 'login_page.dart';
import 'api_service.dart';
import 'notification_helper.dart';
import 'invoice_helper.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationHelper.init();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'FlexiHome Store',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00796B)),
        useMaterial3: true,
        fontFamily: 'Arial', // Digits ki spacing Chrome par normal rakhne ke liye
      ),
      home: const SplashCheck(),
    );
  }
}

class SplashCheck extends StatefulWidget {
  const SplashCheck({super.key});
  @override
  State<SplashCheck> createState() => _SplashCheckState();
}

class _SplashCheckState extends State<SplashCheck> {
  @override
  void initState() {
    super.initState();
    checkLogin();
  }

  Future<void> checkLogin() async {
    try {
      Map? user = await DbHelper.getLoggedInUser();
      print('CHECK LOGIN USER: $user | TOKEN: ${ApiService.authToken}');
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => user != null ? HomePage(user: user) : const LoginPage()));
    } catch (e) {
      print('CHECK LOGIN ERROR: $e');
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginPage()));
    }
  }

  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class HomePage extends StatefulWidget {
  final Map user;
  const HomePage({super.key, required this.user});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List allProducts = [], filteredProducts = [], categories = ['all'], cart = [], orders = [];
  List<int> wishlistIds = [];
  bool isLoading = true, isFiltering = false;
  String? errorMessage;
  int tabIndex = 0;
  String selectedCat = 'all', searchText = '', sortType = 'none', orderFilter = 'All', currentLocationLabel = 'Detecting location...';
  LatLng? userCoords;

  @override
  void initState() {
    super.initState();
    initAllData();
  }

  Future<void> initAllData() async {
    fetchStoreData();
    detectUserCity();
    String email = widget.user['email'];
    final savedWishlist = await DbHelper.getWishlist(email);
    final savedCart = await DbHelper.getCart(email);
    final savedOrders = await DbHelper.getUserOrders(email);
    if (!mounted) return;
    setState(() {
      wishlistIds = savedWishlist;
      cart = savedCart;
      orders = savedOrders;
    });
    for (var o in savedOrders) {
      String m = o['mode'].toString();
      if (m.startsWith('Rent') && !m.contains('CANCELLED') && o['return_status'] != 'Returned & Refunded' && m.contains(' to ')) {
        String end = m.split(' to ')[1].split(']')[0];
        var p = end.split('/');
        int add = m.contains('+3 Days') ? 3 : (m.contains('+2 Days') ? 2 : (m.contains('+1 Days') ? 1 : 0));
        DateTime due = DateTime(int.parse(p[2]), int.parse(p[1]), int.parse(p[0])).add(Duration(days: add));
        if (!DateTime.now().isBefore(due)) await NotificationHelper.showDueAlert(o['title'], end);
      }
    }
  }

  Future<void> detectUserCity() async {
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (mounted) setState(() => currentLocationLabel = 'Select Location');
        return;
      }
      Position pos = await Geolocator.getCurrentPosition();
      userCoords = LatLng(pos.latitude, pos.longitude);
      final res = await http.get(Uri.parse('https://nominatim.openstreetmap.org/reverse?format=json&lat=${pos.latitude}&lon=${pos.longitude}'), headers: {'User-Agent': 'FlexiHome/1.0'});
      if (res.statusCode == 200 && mounted) {
        final addr = jsonDecode(res.body)['address'] ?? {};
        setState(() => currentLocationLabel = addr['city'] ?? addr['town'] ?? addr['state_district'] ?? addr['state'] ?? 'Your Location');
      }
    } catch (_) {
      if (mounted) setState(() => currentLocationLabel = 'Select Location');
    }
  }

  Future<void> loadSavedOrders() async {
    final saved = await DbHelper.getUserOrders(widget.user['email']);
    if (mounted) setState(() => orders = saved);
  }

  Future<void> fetchStoreData() async {
    if (mounted) setState(() { isLoading = true; errorMessage = null; });
    try {
      final apiProducts = await ApiService.fetchProducts(http.Client());
      Set<String> catSet = {'all', ...apiProducts.map((p) => p['category'].toString())};
      if (!mounted) return;
      setState(() {
        allProducts = apiProducts;
        filteredProducts = apiProducts;
        categories = catSet.toList();
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { errorMessage = 'API Connection Failed: $e'; isLoading = false; });
    }
  }

  // NAYA: Backend API (/api/Products/filter) se Search, Category aur Sorting karne ke liye
  Future<void> applyBackendFilter() async {
    if (mounted) setState(() => isFiltering = true);
    try {
      String? sortByParam;
      if (sortType == 'low') sortByParam = 'price_asc';
      if (sortType == 'high') sortByParam = 'price_desc';

      final result = await ApiService.fetchFilteredProducts(
        search: searchText,
        category: selectedCat == 'all' ? null : selectedCat,
        sortBy: sortByParam,
      );
      if (!mounted) return;
      setState(() {
        filteredProducts = result;
        isFiltering = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => isFiltering = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Filter failed: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> toggleWishlist(int id) async {
    setState(() => wishlistIds.contains(id) ? wishlistIds.remove(id) : wishlistIds.add(id));
    await DbHelper.toggleWishlistDb(widget.user['email'], id);
  }

  Future<void> addToCart(Map item, String mode, int unitPrice, {int days = 1, String dateRange = ''}) async {
    setState(() {
      int index = cart.indexWhere((c) => c['id'] == item['id'] && c['mode'] == mode && c['dateRange'] == dateRange);
      if (index != -1) {
        cart[index]['qty'] += 1;
      } else {
        cart.add({'id': item['id'], 'title': item['title'], 'image': item['image'], 'category': item['category'], 'rate': item['rate'], 'mode': mode, 'dateRange': dateRange, 'days': days, 'unitPrice': unitPrice, 'qty': 1});
      }
    });
    await DbHelper.syncCart(widget.user['email'], cart);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saved to Cart: ${item['title']}'), duration: const Duration(seconds: 1)));
  }

  Map<String, int> getCartTotals() {
    int subtotal = 0, deposit = 0;
    for (var c in cart) {
      bool isRent = c['mode'].toString().startsWith('Rent');
      subtotal += (c['unitPrice'] as int) * (c['days'] as int) * (c['qty'] as int);
      deposit += ApiService.calculateSecurityDeposit(isRent ? 'Rent' : 'Buy', c['unitPrice'] as int, c['qty'] as int);
    }
    return {'subtotal': subtotal, 'deposit': deposit, 'total': subtotal + deposit};
  }

  // UPDATED: Ab seedha Backend API (/api/orders/{id}/cancel) ko call karega
  Future<void> cancelOrder(int id, String title) async {
    List<String> reasons = ['Ordered by mistake', 'Found a better price elsewhere', 'Delivery taking too long', 'Changed my mind / Not needed'];
    String selectedReason = reasons[0];
    bool? ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Cancel Order', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Select a reason to cancel "$title":', style: const TextStyle(fontSize: 13, color: Colors.black54)),
              ...reasons.map((r) => RadioListTile<String>(
                dense: true, contentPadding: EdgeInsets.zero, activeColor: const Color(0xFF00796B),
                title: Text(r, style: const TextStyle(fontSize: 13)), value: r, groupValue: selectedReason,
                onChanged: (val) => setDialogState(() => selectedReason = val!),
              )),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep Order')),
            ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white), onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirm Cancel')),
          ],
        ),
      ),
    );
    if (ok == true) {
      await DbHelper.cancelOrder(id, selectedReason);
      await loadSavedOrders();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Order Cancelled ($selectedReason)')));
    }
  }

  void openCart() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: StatefulBuilder(
          builder: (ctx, setSheetState) {
            final totals = getCartTotals();
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Shopping & Rental Cart', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  const Divider(),
                  if (cart.isEmpty)
                    const Padding(padding: EdgeInsets.all(20), child: Text('Your cart is empty'))
                  else
                    SizedBox(
                      height: 300,
                      child: ListView.builder(
                        itemCount: cart.length,
                        itemBuilder: (_, i) {
                          final c = cart[i];
                          bool isRent = c['mode'].toString().startsWith('Rent');
                          int days = c['days'] as int, qty = c['qty'] as int, unit = c['unitPrice'] as int;
                          int dep = ApiService.calculateSecurityDeposit(isRent ? 'Rent' : 'Buy', unit, qty);
                          return Card(
                            color: Colors.white,
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 56, height: 56, padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(8)),
                                        child: Image.network(c['image'] ?? '', fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.shopping_bag, color: Colors.teal)),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(c['title'], maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                            if (isRent && (c['dateRange'] ?? '').toString().isNotEmpty)
                                              Text('📅 ${c['dateRange']}', style: const TextStyle(fontSize: 11, color: Color(0xFF00796B), fontWeight: FontWeight.bold)),
                                            Text(isRent ? '₹$unit/day × $days d × $qty (+₹$dep deposit)' : '₹$unit × $qty qty • Free Delivery', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                                          ],
                                        ),
                                      ),
                                      Text('₹${(unit * days * qty) + dep}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF00796B))),
                                    ],
                                  ),
                                  const Divider(height: 14),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(color: Colors.teal.shade50, borderRadius: BorderRadius.circular(6)),
                                        child: Text(isRent ? 'Rental ($days Days)' : 'One-time Buy', style: const TextStyle(fontSize: 11, color: Color(0xFF00796B), fontWeight: FontWeight.bold)),
                                      ),
                                      Row(
                                        children: [
                                          IconButton(
                                            icon: const Icon(Icons.remove_circle_outline, color: Colors.red, size: 20), padding: EdgeInsets.zero, constraints: const BoxConstraints(),
                                            onPressed: () async { setState(() => c['qty'] > 1 ? c['qty'] -= 1 : cart.removeAt(i)); setSheetState(() {}); await DbHelper.syncCart(widget.user['email'], cart); },
                                          ),
                                          Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('${c['qty']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14))),
                                          IconButton(
                                            icon: const Icon(Icons.add_circle_outline, color: Color(0xFF00796B), size: 20), padding: EdgeInsets.zero, constraints: const BoxConstraints(),
                                            onPressed: () async { setState(() => c['qty'] += 1); setSheetState(() {}); await DbHelper.syncCart(widget.user['email'], cart); },
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  const Divider(),
                  if (totals['deposit']! > 0)
                    Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('Includes ₹${totals['deposit']} Refundable Security Deposit', style: TextStyle(fontSize: 11, color: Colors.orange.shade800, fontWeight: FontWeight.w600))),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Total: ₹${totals['total']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00796B), foregroundColor: Colors.white),
                        onPressed: cart.isEmpty ? null : () async {
                          final nav = Navigator.of(context);
                          nav.pop();
                          final result = await nav.push<String>(MaterialPageRoute(builder: (_) => AddressCheckoutPage(user: widget.user, cartItems: List.from(cart), initialLocation: userCoords)));
                          if (result != null && result.isNotEmpty) {
                            await DbHelper.syncCart(widget.user['email'], []);
                            await loadSavedOrders();
                            if (!mounted) return;
                            setState(() {
                              cart.clear();
                              currentLocationLabel = result;
                              orderFilter = 'All'; // Naya order place hone par filter 'All' par reset hoga
                              tabIndex = 3;
                            });
                          }
                        },
                        child: const Text('Proceed to Checkout'),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget productCard(Map item, {bool rentOnly = false}) {
    bool isFav = wishlistIds.contains(item['id']);
    return InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailPage(item: item, onAddCart: addToCart))),
      child: Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 6)]),
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Center(child: Image.network(item['image'], fit: BoxFit.contain, errorBuilder: (_, e, __) => const Icon(Icons.broken_image, size: 40, color: Colors.grey))),
                  Positioned(
                    top: 0, right: 0,
                    child: InkWell(
                      onTap: () => toggleWishlist(item['id']),
                      child: CircleAvatar(radius: 14, backgroundColor: Colors.grey.shade100, child: Icon(isFav ? Icons.favorite : Icons.favorite_border, size: 16, color: isFav ? Colors.red : Colors.grey)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(item['title'], maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            Row(
              children: [
                const Icon(Icons.star, size: 13, color: Colors.amber),
                Text(' ${item['rate']}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                const Spacer(),
                Flexible(child: Text(item['category'].toString().toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9, color: Colors.teal))),
              ],
            ),
            const SizedBox(height: 6),
            if (!rentOnly) Text('Buy ₹${item['buyPrice']}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
            Text('Rent ₹${item['dailyRent']}/day', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF00796B))),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity, height: 30,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00796B), foregroundColor: Colors.white, padding: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                onPressed: () => rentOnly ? Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailPage(item: item, onAddCart: addToCart))) : addToCart(item, 'Buy', item['buyPrice'], days: 1),
                child: Text(rentOnly ? 'Select Dates' : '+ Add', style: const TextStyle(fontSize: 12)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> showRateDialog(Map o) async {
    int stars = 5;
    final commentCtrl = TextEditingController();
    bool? saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Rate ${o['title']}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (i) => IconButton(
                  icon: Icon(i < stars ? Icons.star : Icons.star_border, color: Colors.amber, size: 28),
                  onPressed: () => setDlg(() => stars = i + 1),
                )),
              ),
              TextField(controller: commentCtrl, decoration: const InputDecoration(hintText: 'Write a short review...', border: OutlineInputBorder(), isDense: true)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00796B), foregroundColor: Colors.white), onPressed: () => Navigator.pop(ctx, true), child: const Text('Submit')),
          ],
        ),
      ),
    );
    if (saved == true) {
      String cleanTitle = o['title'].toString().split(' (x')[0];
      await DbHelper.addReview(cleanTitle, widget.user['name'], stars, commentCtrl.text.isEmpty ? 'Great product!' : commentCtrl.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Thank you! Review saved.')));
    }
  }

  Widget orderCard(Map o) {
    String modeText = o['mode'].toString();
    bool isCancelled = modeText.contains('| CANCELLED:');
    bool isRent = modeText.startsWith('Rent');
    int deposit = (o['deposit_amount'] ?? 0) as int;
    bool isRefunded = o['return_status'] == 'Returned & Refunded';
    String plan = isCancelled ? modeText.split('| CANCELLED:')[0].trim() : modeText;
    String reason = isCancelled ? modeText.split('| CANCELLED:')[1].trim() : '';
    String savedAddr = (o['address'] ?? '').toString();
    int dailyRate = 10;
    for (var p in allProducts) {
      if (o['title'].toString().startsWith(p['title'].toString())) { dailyRate = p['dailyRent'] as int; break; }
    }
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(o['title'], maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: isCancelled ? Colors.black54 : Colors.black)),
                      const SizedBox(height: 2),
                      Text('₹${o['price']}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: isCancelled ? Colors.grey : const Color(0xFF00796B))),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.more_vert, color: Colors.black54),
                  onSelected: (val) {
                    if (val == 'pdf') InvoiceHelper.shareOrDownloadInvoice(o, widget.user);
                    if (val == 'cancel') cancelOrder(o['id'], o['title']);
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'pdf', child: Row(children: [Icon(Icons.picture_as_pdf, size: 18, color: Colors.indigo), SizedBox(width: 8), Text('PDF Invoice')])),
                    if (!isCancelled && !isRefunded)
                      const PopupMenuItem(value: 'cancel', child: Row(children: [Icon(Icons.cancel_outlined, size: 18, color: Colors.red), SizedBox(width: 8), Text('Cancel Order', style: TextStyle(color: Colors.red))])),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text('Plan: $plan', style: const TextStyle(fontSize: 12, color: Colors.black87)),
            Text('Ordered on ${o['order_date'] ?? ''}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
            if (isRent && deposit > 0) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: isRefunded ? Colors.green.shade50 : Colors.amber.shade50, borderRadius: BorderRadius.circular(8)),
                child: Text(
                  isRefunded ? '✅ Deposit ₹$deposit Refunded' : '🛡️ Refundable Deposit: ₹$deposit',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: isRefunded ? Colors.green.shade800 : Colors.orange.shade900),
                ),
              ),
            ],
            if (savedAddr.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('📍 $savedAddr', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.black54)),
            ],
            if (isCancelled) ...[
              const SizedBox(height: 4),
              Text('Reason: $reason', style: TextStyle(fontSize: 11, color: Colors.red.shade700)),
            ],
            const Divider(height: 18),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isCancelled ? Colors.red.shade50 : (isRefunded ? Colors.green.shade50 : Colors.teal.shade50),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    isCancelled ? '● Cancelled' : (isRefunded ? '● Returned & Refunded' : '● Confirmed'),
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isCancelled ? Colors.red.shade700 : const Color(0xFF00796B)),
                  ),
                ),
                const Spacer(),
                if (!isCancelled && isRent && !isRefunded && !modeText.contains('Extended'))
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: SizedBox(
                      height: 30,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF00796B), side: const BorderSide(color: Color(0xFF00796B)), padding: const EdgeInsets.symmetric(horizontal: 10)),
                        onPressed: () async {
                          int? d = await showDialog<int>(
                            context: context,
                            builder: (ctx) => SimpleDialog(
                              title: const Text('Extend Rental (Max 3 Days)', style: TextStyle(fontSize: 15)),
                              children: [1, 2, 3].map((day) => SimpleDialogOption(onPressed: () => Navigator.pop(ctx, day), child: Text('$day Day${day > 1 ? 's' : ''} (+₹${dailyRate * day})'))).toList(),
                            ),
                          );
                          if (d == null) return;
                          await DbHelper.extendRentalOrder(o['id'], (o['price'] as int) + (dailyRate * d), '$plan (+$d Days Extended)');
                          await NotificationHelper.showReturnReminder(o['title'], 'Extended +$d Days');
                          await loadSavedOrders();
                        },
                        child: const Text('Extend', style: TextStyle(fontSize: 11)),
                      ),
                    ),
                  ),
                if (!isCancelled && isRent && !isRefunded && deposit > 0)
                  SizedBox(
                    height: 30,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00796B), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 10)),
                      onPressed: () async { await DbHelper.processDepositRefund(o['id']); await loadSavedOrders(); },
                      child: Text('Return ₹$deposit', style: const TextStyle(fontSize: 11)),
                    ),
                  ),
                if (!isCancelled && (!isRent || isRefunded))
                  SizedBox(
                    height: 30,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.amber.shade700, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 10)),
                      icon: const Icon(Icons.star, size: 13),
                      label: const Text('Rate & Review', style: TextStyle(fontSize: 11)),
                      onPressed: () => showRateDialog(o),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    List visible = filteredProducts;
    List wishlistProducts = allProducts.where((p) => wishlistIds.contains(p['id'])).toList();
    // NAYA: Order Status Filter logic (All, Active, Returned, Cancelled)
    List visibleOrders = orders.where((o) {
      String status = (o['return_status'] ?? '').toString();
      String mode = (o['mode'] ?? '').toString();
      bool isCancelled = mode.contains('CANCELLED') || status == 'Cancelled';
      bool isReturned = status == 'Returned & Refunded';

      if (orderFilter == 'Cancelled') return isCancelled;
      if (orderFilter == 'Returned') return isReturned;
      if (orderFilter == 'Active') return !isCancelled && !isReturned;
      return true;
    }).toList();
    int totalCartItems = cart.fold(0, (sum, item) => sum + (item['qty'] as int));
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF00796B),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('FlexiHome Store', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            Text('Delivering to $currentLocationLabel • Hi, ${widget.user['name']}', style: const TextStyle(fontSize: 11)),
          ],
        ),
        actions: [
          if (tabIndex == 0)
            PopupMenuButton<String>(
              icon: const Icon(Icons.sort),
              onSelected: (v) {
                setState(() => sortType = v);
                applyBackendFilter(); // Backend se sort karke layega
              },
              itemBuilder: (_) => const [PopupMenuItem(value: 'none', child: Text('Sort: Default')), PopupMenuItem(value: 'low', child: Text('Price: Low to High')), PopupMenuItem(value: 'high', child: Text('Price: High to Low'))],
            ),
          Stack(
            alignment: Alignment.topRight,
            children: [
              IconButton(icon: const Icon(Icons.shopping_cart_outlined), onPressed: openCart),
              if (totalCartItems > 0) CircleAvatar(radius: 8, backgroundColor: Colors.amber, child: Text('$totalCartItems', style: const TextStyle(fontSize: 10, color: Colors.black, fontWeight: FontWeight.bold))),
            ],
          ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : errorMessage != null
          ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(errorMessage!, style: const TextStyle(color: Colors.red)), ElevatedButton(onPressed: fetchStoreData, child: const Text('Retry API'))]))
          : IndexedStack(
        index: tabIndex,
        children: [
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                child: TextField(
                  onChanged: (v) {
                    searchText = v;
                    if (v.trim().isEmpty) applyBackendFilter(); // Khali karne par sab products wapas aayenge
                  },
                  onSubmitted: (_) => applyBackendFilter(), // Enter dabane par backend API call
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search API products...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.arrow_forward, size: 18, color: Color(0xFF00796B)),
                      onPressed: applyBackendFilter,
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: EdgeInsets.zero,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
              ),
              SizedBox(
                height: 44,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), itemCount: categories.length,
                  itemBuilder: (_, i) {
                    String c = categories[i].toString();
                    bool active = selectedCat == c;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(c.toUpperCase(), style: const TextStyle(fontSize: 11)),
                        selected: active,
                        selectedColor: const Color(0xFF00796B),
                        labelStyle: TextStyle(color: active ? Colors.white : Colors.black87),
                        onSelected: (_) {
                          setState(() => selectedCat = c);
                          applyBackendFilter(); // Category click par backend filter
                        },
                      ),
                    );
                  },
                ),
              ),
              Expanded(
                child: isFiltering
                    ? const Center(child: CircularProgressIndicator())
                    : RefreshIndicator(
                  onRefresh: applyBackendFilter,
                  child: visible.isEmpty
                      ? const Center(child: Text('No products found for this filter.'))
                      : GridView.builder(
                    padding: const EdgeInsets.all(12),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: 0.68, crossAxisSpacing: 10, mainAxisSpacing: 10),
                    itemCount: visible.length,
                    itemBuilder: (_, i) => productCard(visible[i]),
                  ),
                ),
              ),
            ],
          ),
          GridView.builder(padding: const EdgeInsets.all(12), gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: 0.72, crossAxisSpacing: 10, mainAxisSpacing: 10), itemCount: allProducts.length, itemBuilder: (_, i) => productCard(allProducts[i], rentOnly: true)),
          wishlistProducts.isEmpty
              ? const Center(child: Text('No saved items yet. Tap ♡ on any product!'))
              : GridView.builder(padding: const EdgeInsets.all(12), gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: 0.68, crossAxisSpacing: 10, mainAxisSpacing: 10), itemCount: wishlistProducts.length, itemBuilder: (_, i) => productCard(wishlistProducts[i])),
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(color: Colors.white, child: ListTile(leading: const CircleAvatar(backgroundColor: Color(0xFF00796B), child: Icon(Icons.person, color: Colors.white)), title: Text(widget.user['name'], style: const TextStyle(fontWeight: FontWeight.bold)), subtitle: Text('${widget.user['email']}\n+91 ${widget.user['mobile']}'))),
              const SizedBox(height: 12),
              Text('My Orders (${visibleOrders.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              // NAYA: Order Status Filter Chips
              Wrap(
                spacing: 8,
                children: ['All', 'Active', 'Returned', 'Cancelled'].map((status) {
                  bool active = orderFilter == status;
                  return ChoiceChip(
                    label: Text(status, style: const TextStyle(fontSize: 11)),
                    selected: active,
                    selectedColor: const Color(0xFF00796B),
                    labelStyle: TextStyle(color: active ? Colors.white : Colors.black87),
                    onSelected: (_) => setState(() => orderFilter = status),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              if (visibleOrders.isEmpty)
                Card(color: Colors.white, child: Padding(padding: const EdgeInsets.all(16), child: Text(orders.isEmpty ? 'No orders placed yet.' : 'No $orderFilter orders found.')))
              else
                ...visibleOrders.map((o) => orderCard(o)),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade600, foregroundColor: Colors.white),
                icon: const Icon(Icons.logout),
                label: const Text('Logout'),
                onPressed: () async {
                  await DbHelper.logout();
                  if (!context.mounted) return;
                  Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginPage()));
                },
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700, side: BorderSide(color: Colors.red.shade300)),
                icon: const Icon(Icons.delete_forever),
                label: const Text('Delete Account'),
                onPressed: () async {
                  bool? ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Delete Account?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      content: const Text('Your account, orders, cart, and wishlist will be permanently deleted.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                        ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white), onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await DbHelper.deleteAccount(widget.user['email']);
                    if (!context.mounted) return;
                    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginPage()), (route) => false);
                  }
                },
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tabIndex,
        onDestinationSelected: (i) => setState(() => tabIndex = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.storefront_outlined), selectedIcon: Icon(Icons.storefront), label: 'Store'),
          NavigationDestination(icon: Icon(Icons.autorenew), label: 'Rentals'),
          NavigationDestination(icon: Icon(Icons.favorite_border), selectedIcon: Icon(Icons.favorite), label: 'Wishlist'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}

class ProductDetailPage extends StatefulWidget {
  final Map item;
  final Function(Map, String, int, {int days, String dateRange}) onAddCart;
  const ProductDetailPage({super.key, required this.item, required this.onAddCart});
  @override
  State<ProductDetailPage> createState() => _ProductDetailPageState();
}

class _ProductDetailPageState extends State<ProductDetailPage> {
  DateTime startDate = DateTime.now(), endDate = DateTime.now().add(const Duration(days: 6));
  String formatDate(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<void> pickStartDate() async {
    DateTime? picked = await showDatePicker(context: context, initialDate: startDate, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
    if (picked != null) setState(() { startDate = picked; if (endDate.isBefore(startDate)) endDate = startDate.add(const Duration(days: 2)); });
  }

  Future<void> pickEndDate() async {
    DateTime? picked = await showDatePicker(context: context, initialDate: endDate.isBefore(startDate) ? startDate : endDate, firstDate: startDate, lastDate: startDate.add(const Duration(days: 365)));
    if (picked != null) setState(() => endDate = picked);
  }

  @override
  Widget build(BuildContext context) {
    int dailyRent = widget.item['dailyRent'];
    final bill = ApiService.calculateRentalBill(startDate, endDate, dailyRent);
    int totalDays = bill['days']!, totalRent = bill['totalRent']!, deposit = ApiService.calculateSecurityDeposit('Rent', dailyRent, 1);
    String rangeLabel = '${formatDate(startDate)} to ${formatDate(endDate)}';
    return Scaffold(
      appBar: AppBar(title: const Text('Product Details')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(height: 210, padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)), child: Image.network(widget.item['image'], fit: BoxFit.contain)),
          const SizedBox(height: 14),
          Text(widget.item['title'], style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          Row(children: [const Icon(Icons.star, color: Colors.amber, size: 18), Text(' ${widget.item['rate']} (${widget.item['count']} reviews)  •  ${widget.item['category'].toString().toUpperCase()}')]),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.teal.shade50, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.teal.shade200)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('📅 Select Rental Dates:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF00796B))),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: OutlinedButton.icon(style: OutlinedButton.styleFrom(backgroundColor: Colors.white), icon: const Icon(Icons.calendar_today, size: 15), label: Text('Start: ${formatDate(startDate)}', style: const TextStyle(fontSize: 12)), onPressed: pickStartDate)),
                    const SizedBox(width: 8),
                    Expanded(child: OutlinedButton.icon(style: OutlinedButton.styleFrom(backgroundColor: Colors.white), icon: const Icon(Icons.event, size: 15), label: Text('End: ${formatDate(endDate)}', style: const TextStyle(fontSize: 12)), onPressed: pickEndDate)),
                  ],
                ),
                const SizedBox(height: 10),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('Duration: $totalDays Days (₹$dailyRent/day)', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)), Text('Total: ₹$totalRent', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF00796B)))]),
                Text('+ ₹$deposit Refundable Security Deposit', style: TextStyle(fontSize: 11, color: Colors.orange.shade900, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(widget.item['description'], style: const TextStyle(color: Colors.black87, height: 1.4)),
          const SizedBox(height: 18),
          const Text('Customer Reviews', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          FutureBuilder<List>(
            future: DbHelper.getReviews(widget.item['title']),
            builder: (_, snap) {
              final list = snap.data ?? [];
              if (list.isEmpty) return const Text('No reviews yet. Order & rate this item!', style: TextStyle(fontSize: 12, color: Colors.black54));
              return Column(
                children: list.map((r) => Card(
                  color: Colors.white,
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    dense: true,
                    title: Row(children: [
                      Text(r['user_name'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(width: 8),
                      ...List.generate(r['rating'] as int, (_) => const Icon(Icons.star, size: 14, color: Colors.amber)),
                    ]),
                    subtitle: Text('${r['comment']} • ${r['review_date']}', style: const TextStyle(fontSize: 12)),
                  ),
                )).toList(),
              );
            },
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(child: OutlinedButton(onPressed: () { widget.onAddCart(widget.item, 'Buy', widget.item['buyPrice'], days: 1, dateRange: ''); Navigator.pop(context); }, child: Text('Buy ₹${widget.item['buyPrice']}'))),
              const SizedBox(width: 10),
              Expanded(child: ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00796B), foregroundColor: Colors.white), onPressed: () { widget.onAddCart(widget.item, 'Rent ($totalDays Days)', dailyRent, days: totalDays, dateRange: rangeLabel); Navigator.pop(context); }, child: Text('Rent ₹$totalRent ($totalDays Days)'))),
            ],
          ),
        ),
      ),
    );
  }
}

class AddressCheckoutPage extends StatefulWidget {
  final Map user;
  final List cartItems;
  final LatLng? initialLocation;
  const AddressCheckoutPage({super.key, required this.user, required this.cartItems, this.initialLocation});
  @override
  State<AddressCheckoutPage> createState() => _AddressCheckoutPageState();
}

class _AddressCheckoutPageState extends State<AddressCheckoutPage> {
  final houseCtrl = TextEditingController(), areaCtrl = TextEditingController(), cityPinCtrl = TextEditingController(), upiCtrl = TextEditingController();
  final cardNumCtrl = TextEditingController(), cardExpCtrl = TextEditingController(), cardCvvCtrl = TextEditingController(), promoCtrl = TextEditingController();
  final mapController = MapController();
  late LatLng pin;
  bool showMap = false, loadingLoc = false, processingPayment = false;
  String selectedPayment = 'UPI', promoMsg = '';
  int discount = 0;

  @override
  void initState() {
    super.initState();
    pin = widget.initialLocation ?? const LatLng(20.5937, 78.9629);
    if (widget.initialLocation == null) useCurrentLocation(openMapAutomatically: false);
  }

  Future<void> useCurrentLocation({bool openMapAutomatically = true}) async {
    setState(() { loadingLoc = true; if (openMapAutomatically) showMap = true; });
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) { if (mounted) setState(() => loadingLoc = false); return; }
      Position pos = await Geolocator.getCurrentPosition();
      LatLng current = LatLng(pos.latitude, pos.longitude);
      if (showMap) mapController.move(current, 15);
      await fillFromMap(current);
    } catch (_) {}
    if (mounted) setState(() => loadingLoc = false);
  }

  Future<void> fillFromMap(LatLng point) async {
    setState(() => pin = point);
    try {
      final res = await http.get(Uri.parse('https://nominatim.openstreetmap.org/reverse?format=json&lat=${point.latitude}&lon=${point.longitude}'), headers: {'User-Agent': 'FlexiHome/1.0'});
      if (res.statusCode == 200) {
        final addr = jsonDecode(res.body)['address'] ?? {};
        setState(() {
          areaCtrl.text = addr['suburb'] ?? addr['road'] ?? addr['neighbourhood'] ?? '';
          cityPinCtrl.text = '${addr['city'] ?? addr['town'] ?? addr['state_district'] ?? ''} ${addr['postcode'] ?? ''}'.trim();
        });
      }
    } catch (_) {}
  }

  Future<void> saveAndOrder() async {
    if (houseCtrl.text.trim().isEmpty || areaCtrl.text.trim().isEmpty || cityPinCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter complete delivery address!')));
      return;
    }
    if (selectedPayment == 'UPI' && !upiCtrl.text.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter a valid UPI ID (e.g. name@okaxis)')));
      return;
    }
    if (selectedPayment == 'Credit / Debit Card' && (cardNumCtrl.text.trim().length < 12 || cardCvvCtrl.text.trim().length < 3)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter valid Card details!')));
      return;
    }
    setState(() => processingPayment = true);
    try {
      if (selectedPayment != 'Cash on Delivery') await Future.delayed(const Duration(seconds: 2));
      String fullAddr = '${houseCtrl.text.trim()}, ${areaCtrl.text.trim()}, ${cityPinCtrl.text.trim()}';
      String payInfo = selectedPayment == 'UPI' ? 'UPI (${upiCtrl.text.trim()})' : selectedPayment == 'Credit / Debit Card' ? 'Card (•••• ${cardNumCtrl.text.trim().substring(cardNumCtrl.text.trim().length - 4)})' : 'Cash on Delivery';
      int leftOff = discount;
      List orderList = widget.cartItems.map((c) {
        bool isRent = c['mode'].toString().startsWith('Rent');
        int dep = ApiService.calculateSecurityDeposit(isRent ? 'Rent' : 'Buy', c['unitPrice'] as int, c['qty'] as int);
        int finalPrice = ((c['unitPrice'] as int) * (c['days'] as int) * (c['qty'] as int)) + dep;
        if (leftOff > 0) { int cut = finalPrice >= leftOff ? leftOff : finalPrice; finalPrice -= cut; leftOff -= cut; }
        String dateInfo = (c['dateRange'] ?? '').toString().isNotEmpty ? ' [${c['dateRange']}]' : '';
        return {'title': c['qty'] > 1 ? '${c['title']} (x${c['qty']})' : c['title'], 'mode': '${c['mode']}$dateInfo • $payInfo', 'price': finalPrice, 'deposit': dep};
      }).toList();
      await DbHelper.saveOrders(widget.user['email'], orderList, fullAddr);
      for (var item in orderList) {
        if (item['mode'].toString().startsWith('Rent')) await NotificationHelper.showReturnReminder(item['title'], item['mode']);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Payment Successful! Order Confirmed.')));
      Navigator.pop(context, cityPinCtrl.text.trim());
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Order save error: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => processingPayment = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    int rentSub = 0, buySub = 0, totalDeposit = 0;
    for (var c in widget.cartItems) {
      bool isRent = c['mode'].toString().startsWith('Rent');
      int line = (c['unitPrice'] as int) * (c['days'] as int) * (c['qty'] as int);
      isRent ? rentSub += line : buySub += line;
      totalDeposit += ApiService.calculateSecurityDeposit(isRent ? 'Rent' : 'Buy', c['unitPrice'] as int, c['qty'] as int);
    }
    int grandTotal = (rentSub + buySub - discount) + totalDeposit;
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: AppBar(backgroundColor: const Color(0xFF00796B), foregroundColor: Colors.white, title: const Text('Checkout')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('1. Delivery Location', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00796B), foregroundColor: Colors.white), icon: const Icon(Icons.my_location, size: 16), label: Text(loadingLoc ? 'Fetching GPS...' : 'Current Location', style: const TextStyle(fontSize: 12)), onPressed: loadingLoc ? null : () => useCurrentLocation(openMapAutomatically: true))),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF00796B)), icon: Icon(showMap ? Icons.close : Icons.map_outlined, size: 16), label: Text(showMap ? 'Hide' : 'Map', style: const TextStyle(fontSize: 12)), onPressed: () => setState(() => showMap = !showMap)),
                    ],
                  ),
                  if (showMap) ...[
                    const SizedBox(height: 8),
                    SizedBox(height: 180, child: FlutterMap(mapController: mapController, options: MapOptions(initialCenter: pin, initialZoom: 14, onTap: (_, p) => fillFromMap(p)), children: [TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.flexihome.app'), MarkerLayer(markers: [Marker(point: pin, child: const Icon(Icons.location_pin, color: Colors.red, size: 36))])])),
                  ],
                  const SizedBox(height: 12),
                  TextField(controller: houseCtrl, decoration: const InputDecoration(labelText: 'Flat / House No. / Building *', border: OutlineInputBorder(), isDense: true)),
                  const SizedBox(height: 10),
                  TextField(controller: areaCtrl, decoration: const InputDecoration(labelText: 'Street / Area *', border: OutlineInputBorder(), isDense: true)),
                  const SizedBox(height: 10),
                  TextField(controller: cityPinCtrl, decoration: const InputDecoration(labelText: 'City & Pincode *', border: OutlineInputBorder(), isDense: true)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('2. Payment Method', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  ...['UPI', 'Credit / Debit Card', 'Cash on Delivery'].map((method) => RadioListTile<String>(value: method, groupValue: selectedPayment, activeColor: const Color(0xFF00796B), contentPadding: EdgeInsets.zero, dense: true, title: Text(method, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)), onChanged: (val) => setState(() => selectedPayment = val!))),
                  if (selectedPayment == 'UPI') TextField(controller: upiCtrl, decoration: const InputDecoration(labelText: 'Enter UPI ID (e.g. sachin@okicici) *', border: OutlineInputBorder(), isDense: true)),
                  if (selectedPayment == 'Credit / Debit Card') ...[
                    TextField(controller: cardNumCtrl, keyboardType: TextInputType.number, maxLength: 16, decoration: const InputDecoration(labelText: 'Card Number *', counterText: '', border: OutlineInputBorder(), isDense: true)),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(child: TextField(controller: cardExpCtrl, decoration: const InputDecoration(labelText: 'MM/YY *', border: OutlineInputBorder(), isDense: true))),
                      const SizedBox(width: 8),
                      Expanded(child: TextField(controller: cardCvvCtrl, keyboardType: TextInputType.number, obscureText: true, maxLength: 3, decoration: const InputDecoration(labelText: 'CVV *', counterText: '', border: OutlineInputBorder(), isDense: true))),
                    ]),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('3. Promo Code (RENT20 / FIRST100)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: TextField(controller: promoCtrl, decoration: const InputDecoration(hintText: 'Enter code', border: OutlineInputBorder(), isDense: true))),
                    const SizedBox(width: 8),
                    ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00796B), foregroundColor: Colors.white), onPressed: () { int off = ApiService.getPromoDiscount(promoCtrl.text, rentSub, buySub); setState(() { discount = off; promoMsg = off > 0 ? 'Applied! Saved ₹$off' : 'Invalid or min ₹500 required'; }); }, child: const Text('Apply')),
                  ]),
                  if (promoMsg.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(promoMsg, style: TextStyle(fontSize: 12, color: discount > 0 ? Colors.green.shade700 : Colors.red))),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Total Payable (Free Delivery)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)), Text('₹$grandTotal', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Color(0xFF00796B)))]),
                  if (discount > 0) Text('Promo Discount Applied: -₹$discount', style: TextStyle(fontSize: 11, color: Colors.green.shade700)),
                  if (totalDeposit > 0) Text('Includes ₹$totalDeposit Refundable Security Deposit', style: TextStyle(fontSize: 11, color: Colors.orange.shade800)),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00796B), foregroundColor: Colors.white, minimumSize: const Size.fromHeight(46)),
            onPressed: processingPayment ? null : saveAndOrder,
            child: Text(processingPayment ? 'Processing Payment...' : 'Pay & Place Order • ₹$grandTotal', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          ),
        ),
      ),
    );
  }
}