import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../services/auth_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../utils/input_formatters.dart';
import '../../../utils/firestore_diagnostics.dart';
import '../../../utils/validators.dart';

class AdminWebLogin extends StatefulWidget {
  const AdminWebLogin({super.key});

  @override
  State<AdminWebLogin> createState() => _AdminWebLoginState();
}

class _AdminWebLoginState extends State<AdminWebLogin> {
  final _formKey = GlobalKey<FormState>();
  final _emailFieldKey = GlobalKey<FormFieldState<String>>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      String email = _emailController.text.trim();
      String password = _passwordController.text;

      // 🔐 Firebase login
      UserCredential userCredential = await AuthService()
          .signInWithEmailPassword(email: email, password: password);

      User? user = userCredential.user;
      if (user == null) {
        _showError('Login fail ho gaya. Dobara try karo.');
        setState(() => _isLoading = false);
        return;
      }

      // ✅ FIX (Issue #8): check role + status in Firestore instead of a
      // hardcoded email list. Only an existing admin can set someone's
      // role to "admin", so this can't be spoofed by editing client code.
      final userPath = 'users/${user.uid}';
      late final DocumentSnapshot<Map<String, dynamic>> userDoc;
      try {
        userDoc = await FirebaseFirestore.instance.doc(userPath).get();
      } on FirebaseException catch (error) {
        logFirestorePermissionDenied(
          error,
          operation: 'read',
          path: userPath,
          fields: const ['role', 'status'],
        );
        rethrow;
      }
      final role = userDoc.data()?['role'];
      final status = userDoc.data()?['status'];

      if (role != 'admin' || status != 'approved') {
        await AuthService().signOut();
        _showError('❌ Yeh account admin ke liye authorized nahi hai.');
        setState(() => _isLoading = false);
        return;
      }

      // ✅ Admin dashboard open karo
      if (mounted) {
        Navigator.pushReplacementNamed(context, '/admin/dashboard');
      }
    } on FirebaseAuthException catch (e) {
      String msg = 'Login fail ho gaya.';
      if (e.code == 'user-not-found') msg = 'Yeh email registered nahi hai.';
      if (e.code == 'wrong-password') msg = 'Password galat hai.';
      if (e.code == 'invalid-credential') msg = 'Email ya password galat hai.';
      if (e.code == 'too-many-requests') {
        msg = 'Zyada attempts. Thodi der baad try karo.';
      }
      _showError(msg);
    } catch (e) {
      _showError(e.toString());
    }

    if (mounted) setState(() => _isLoading = false);
  }

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.red));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.red.shade50, Colors.white, Colors.red.shade50],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Card(
              elevation: 8,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: Container(
                width: 450,
                padding: const EdgeInsets.all(32),
                child: Form(
                  key: _formKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.bloodtype,
                          size: 60,
                          color: Colors.red.shade700,
                        ),
                      ),
                      const SizedBox(height: 24),
                      const Text(
                        'BloodLink Admin Portal',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Colors.red,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Sign in to manage your blood donation platform',
                        style: TextStyle(fontSize: 14, color: Colors.grey),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 32),
                      TextFormField(
                        key: _emailFieldKey,
                        controller: _emailController,
                        inputFormatters: AppInputFormatters.email,
                        decoration: InputDecoration(
                          labelText: AppLocalizations.of(context).adminEmail,
                          prefixIcon: const Icon(Icons.email),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        keyboardType: TextInputType.emailAddress,
                        validator: (value) {
                          final error = AppValidators.validateEmail(value);
                          if (error == null) return null;
                          return value == null || value.trim().isEmpty
                              ? AppLocalizations.of(context).emailRequired
                              : AppLocalizations.of(context).validEmailRequired;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText: AppLocalizations.of(context).password,
                          prefixIcon: const Icon(Icons.lock),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility
                                  : Icons.visibility_off,
                            ),
                            onPressed: () {
                              setState(() {
                                _obscurePassword = !_obscurePassword;
                              });
                            },
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        validator: (value) {
                          if (AppValidators.validateLoginPassword(value) !=
                              null) {
                            return AppLocalizations.of(
                              context,
                            ).passwordRequired;
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          onPressed: _isLoading ? null : _handleLogin,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child:
                              _isLoading
                                  ? const CircularProgressIndicator(
                                    color: Colors.white,
                                  )
                                  : Text(
                                    AppLocalizations.of(context).login,
                                    style: TextStyle(fontSize: 16),
                                  ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: () async {
                          if (!_emailFieldKey.currentState!.validate()) return;
                          String email = _emailController.text.trim();
                          await FirebaseAuth.instance.sendPasswordResetEmail(
                            email: email,
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Password reset email bhej di ✅'),
                                backgroundColor: Colors.green,
                              ),
                            );
                          }
                        },
                        child: Text(
                          AppLocalizations.of(context).forgotPassword,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
