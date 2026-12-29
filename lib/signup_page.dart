import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'db_helper.dart';
import 'main.dart';
class SignupPage extends StatefulWidget {
  final String? initialContact;
  final String? initialPassword;
  const SignupPage({super.key, this.initialContact, this.initialPassword});
  @override
  State<SignupPage> createState() => _SignupPageState();
}
class _SignupPageState extends State<SignupPage> {
  final _formKey = GlobalKey<FormState>();
  final nameCtrl = TextEditingController();
  final emailCtrl = TextEditingController();
  final mobileCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  final confirmPassCtrl = TextEditingController();
  bool agreed = false;
  bool hidePass = true;
  @override
  void initState() {
    super.initState();
    String contact = (widget.initialContact ?? '').trim();
    if (contact.contains('@')) {
      emailCtrl.text = contact;
    } else if (contact.isNotEmpty) {
      mobileCtrl.text = contact;
    }
    if ((widget.initialPassword ?? '').isNotEmpty) {
      passCtrl.text = widget.initialPassword!;
      confirmPassCtrl.text = widget.initialPassword!;
    }
  }
  void createAccount() async {
    if (!_formKey.currentState!.validate()) return;
    if (!agreed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please agree to Terms & Conditions')),
      );
      return;
    }
    String? error = await DbHelper.registerUser(
      nameCtrl.text.trim(),
      emailCtrl.text.trim(),
      mobileCtrl.text.trim(),
      passCtrl.text.trim(),
    );
    if (error != null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    Map? user = await DbHelper.getLoggedInUser();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => HomePage(user: user!)),
          (route) => false,
    );
  }
  InputDecoration fieldStyle(String label, String hint, IconData icon, {Widget? suffix}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, color: const Color(0xFF00796B)),
      suffixIcon: suffix,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    );
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6F8),
      appBar: AppBar(
        title: const Text('Create Account'),
        backgroundColor: const Color(0xFF00796B),
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Full Name
              TextFormField(
                controller: nameCtrl,
                decoration: fieldStyle('Full Name', 'Enter your full name', Icons.person_outline),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Full name is required' : null,
              ),
              const SizedBox(height: 14),
              // 2. Email Validation
              TextFormField(
                controller: emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: fieldStyle('Email Address', 'Enter your email', Icons.email_outlined),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Email is required';
                  if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(v.trim())) {
                    return 'Enter a valid email address';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              // 3. Mobile Validation (6-9 start, 10 digits)
              TextFormField(
                controller: mobileCtrl,
                keyboardType: TextInputType.phone,
                maxLength: 10,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: fieldStyle('Mobile Number', 'Enter mobile number', Icons.phone_android).copyWith(
                  prefixText: '+91 ',
                  counterText: '',
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Mobile number is required';
                  if (!RegExp(r'^[6-9]\d{9}$').hasMatch(v.trim())) {
                    return 'Must start with 6-9 and be 10 digits';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              // 4. Password Validation
              TextFormField(
                controller: passCtrl,
                obscureText: hidePass,
                decoration: fieldStyle(
                  'Password',
                  'Minimum 6 characters',
                  Icons.lock_outline,
                  suffix: IconButton(
                    icon: Icon(hidePass ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => hidePass = !hidePass),
                  ),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Password is required';
                  if (v.trim().length < 6) return 'Minimum 6 characters required';
                  return null;
                },
              ),
              const SizedBox(height: 14),
              // 5. Confirm Password
              TextFormField(
                controller: confirmPassCtrl,
                obscureText: hidePass,
                decoration: fieldStyle('Confirm Password', 'Re-enter password', Icons.lock_reset),
                validator: (v) {
                  if (v == null || v.isEmpty) return 'Please confirm password';
                  if (v != passCtrl.text) return 'Passwords do not match';
                  return null;
                },
              ),
              const SizedBox(height: 10),
              // 6. Terms Checkbox
              CheckboxListTile(
                value: agreed,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: const Color(0xFF00796B),
                title: const Text('I agree to Terms & Conditions', style: TextStyle(fontSize: 14)),
                onChanged: (val) => setState(() => agreed = val ?? false),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00796B),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: createAccount,
                  child: const Text(
                    'CREATE ACCOUNT',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text(
                    'Already have an account? Login',
                    style: TextStyle(color: Color(0xFF00796B), fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}