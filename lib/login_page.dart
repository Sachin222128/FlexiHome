import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';
import 'db_helper.dart';
import 'signup_page.dart';
import 'main.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final contactCtrl = TextEditingController();
  final passCtrl = TextEditingController();

  bool hidePass = true;
  bool showWelcome = false;
  bool isLoading = false; // Button par loading dikhane ke liye

  @override
  void initState() {
    super.initState();
    checkFirstUser();
  }

  void checkFirstUser() async {
    bool first = await DbHelper.isFirstTime();
    if (mounted) setState(() => showWelcome = first);
  }

  String? validateContact(String? val) {
    if (val == null || val.trim().isEmpty) return 'Enter email or mobile number';
    String text = val.trim();

    bool isEmail = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(text);
    bool isMobile = RegExp(r'^[6-9]\d{9}$').hasMatch(text);

    if (!isEmail && !isMobile) {
      return 'Enter valid email or 10-digit mobile (6-9)';
    }
    return null;
  }

  void submit() async {
    if (!_formKey.currentState!.validate()) return;

    String contact = contactCtrl.text.trim();
    String pass = passCtrl.text.trim();

    setState(() => isLoading = true);

    try {
      final result = await ApiService.login(contact, pass);
      final status = result['status'];
      final data = result['data'];

      if (!mounted) return;

      if (status == 200) {
        // Login success -> Browser/Local Storage mein session save karein
        final user = Map<String, dynamic>.from(data['user']);
        final token = data['token'] ?? data['Token'] ?? ApiService.authToken;

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('saved_user', jsonEncode(user));
        if (token != null && token.toString().isNotEmpty) {
          await prefs.setString('auth_token', token.toString());
          ApiService.authToken = token.toString();
        }

        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => HomePage(user: user)),
        );
      } else if (status == 404) {
        // Account not found -> Create Account page par le jayein
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Account not found — taking you to Create Account!')),
        );
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => SignupPage(initialContact: contact, initialPassword: pass),
          ),
        );
      } else {
        // 401 -> Wrong password
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(data['message'] ?? 'Wrong password! Please try again.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Server error: $e')),
      );
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6F8),
      body: Stack(
        children: [
          Container(
            height: 270,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF00695C), Color(0xFF00897B)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(36),
                bottomRight: Radius.circular(36),
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Column(
                children: [
                  const SizedBox(height: 28),
                  const Icon(Icons.weekend_rounded, color: Colors.white, size: 46),
                  const SizedBox(height: 8),
                  const Text(
                    'FlexiHome',
                    style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                  ),
                  Text(
                    'Buy or Rent Furniture & Appliances',
                    style: TextStyle(color: Colors.teal.shade100, fontSize: 13),
                  ),
                  const SizedBox(height: 26),
                  TweenAnimationBuilder(
                    tween: Tween<double>(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 550),
                    curve: Curves.easeOutCubic,
                    builder: (context, val, child) {
                      return Opacity(
                        opacity: val,
                        child: Transform.translate(offset: Offset(0, 30 * (1 - val)), child: child),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: [
                          BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 18, offset: const Offset(0, 8)),
                        ],
                      ),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (showWelcome)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                margin: const EdgeInsets.only(bottom: 16),
                                decoration: BoxDecoration(
                                  color: Colors.amber.shade50,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: Colors.amber.shade300),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.waving_hand, color: Colors.amber.shade800, size: 18),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Welcome! Enter your details & tap Sign In to create an account.',
                                        style: TextStyle(color: Colors.amber.shade900, fontSize: 12.5, fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            const Text(
                              'Sign In',
                              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.black87),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Login with your registered email or mobile',
                              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                            ),
                            const SizedBox(height: 20),
                            TextFormField(
                              controller: contactCtrl,
                              decoration: InputDecoration(
                                labelText: 'Email or Mobile Number',
                                prefixIcon: const Icon(Icons.person_outline, color: Color(0xFF00796B)),
                                filled: true,
                                fillColor: Colors.grey.shade50,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                              ),
                              validator: validateContact,
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: passCtrl,
                              obscureText: hidePass,
                              decoration: InputDecoration(
                                labelText: 'Password',
                                prefixIcon: const Icon(Icons.lock_outline, color: Color(0xFF00796B)),
                                filled: true,
                                fillColor: Colors.grey.shade50,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                                suffixIcon: IconButton(
                                  icon: Icon(hidePass ? Icons.visibility_off : Icons.visibility, size: 20),
                                  onPressed: () => setState(() => hidePass = !hidePass),
                                ),
                              ),
                              validator: (val) => (val == null || val.trim().length < 6) ? 'Minimum 6 characters' : null,
                            ),
                            const SizedBox(height: 22),
                            SizedBox(
                              width: double.infinity,
                              height: 50,
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF00796B),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                onPressed: isLoading ? null : submit,
                                child: isLoading
                                    ? const SizedBox(
                                  height: 22,
                                  width: 22,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                                )
                                    : const Text('Sign In', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                              ),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text("Don't have an account? ", style: TextStyle(color: Colors.grey.shade600, fontSize: 13.5)),
                                GestureDetector(
                                  onTap: () {
                                    Navigator.push(context, MaterialPageRoute(builder: (_) => const SignupPage()));
                                  },
                                  child: const Text(
                                    'Create Account',
                                    style: TextStyle(color: Color(0xFF00796B), fontWeight: FontWeight.bold, fontSize: 13.5),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}