// File: lib/screens/splash_screen.dart
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/database_service.dart';
import 'admin/admin_dashboard_screen.dart';
import 'counter/counter_pos_screen.dart';
import 'waiter/waiter_app_screen.dart';
import 'kitchen_kds_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  final CDSEngine _cds = CDSEngine.instance;
  String _shopName = 'THE POS';

  @override
  void initState() {
    super.initState();
    _initApp();
  }

  Future<void> _initApp() async {
    try {
      final settings = await _cds.getShopSettings();
      if (mounted && (settings['shop_name'] ?? '').toString().isNotEmpty) {
        setState(() => _shopName = settings['shop_name'].toString());
      }
    } catch (_) {}

    await Future.delayed(const Duration(milliseconds: 900));
    final prefs = await SharedPreferences.getInstance();
    final String? savedRole = prefs.getString('saved_role');

    if (!mounted) return;
    _navigateByRole(savedRole);
  }

  void _navigateByRole(String? role) {
    Widget target;
    switch (role) {
      case 'Admin':
        target = const AdminDashboardScreen();
        break;
      case 'Counter':
        target = const CounterPosScreen();
        break;
      case 'Waiter':
        target = const WaiterAppScreen();
        break;
      case 'Kitchen':
        target = const KitchenKdsScreen();
        break;
      default:
        target = const StaffLoginScreen();
    }

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => target),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF4318FF).withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Icon(
                Icons.point_of_sale_rounded,
                size: 64,
                color: Color(0xFF868CFF),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              _shopName,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Multi-Role Restaurant POS',
              style: TextStyle(
                color: Color(0xFF94A3B8),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 30),
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                color: Color(0xFF4318FF),
                strokeWidth: 3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StaffLoginScreen extends StatefulWidget {
  const StaffLoginScreen({super.key});

  @override
  State<StaffLoginScreen> createState() => _StaffLoginScreenState();
}

class _StaffLoginScreenState extends State<StaffLoginScreen> {
  final CDSEngine _cds = CDSEngine.instance;
  final TextEditingController _usernameCtrl = TextEditingController();
  final TextEditingController _pinCtrl = TextEditingController();

  bool _isLoading = false;
  bool _obscurePin = true;
  String _shopName = 'THE POS';

  @override
  void initState() {
    super.initState();
    _cds.getShopSettings().then((s) {
      if (mounted && (s['shop_name'] ?? '').toString().isNotEmpty) {
        setState(() => _shopName = s['shop_name'].toString());
      }
    });
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  void _showToast(String msg, {Color color = Colors.red}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _handleLogin() async {
    if (_isLoading) return;

    final username = _usernameCtrl.text.trim();
    final pin = _pinCtrl.text.trim();

    if (username.isEmpty || pin.isEmpty) {
      _showToast('Username aur PIN dono dalein', color: Colors.orange);
      return;
    }

    setState(() => _isLoading = true);
    try {
      final result = await _cds.client
          .from('staff')
          .select()
          .ilike('username', username)
          .eq('pin', pin)
          .maybeSingle();

      if (result == null) {
        _showToast('Galat Username ya PIN!');
        return;
      }

      final String role = (result['role'] ?? 'Waiter').toString();
      final String exactName = (result['username'] ?? username).toString();
      final String section = (result['section'] ?? 'All').toString();

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_role', role);
      await prefs.setString('saved_username', exactName);
      await prefs.setString('saved_section', section);

      if (!mounted) return;

      Widget target;
      switch (role) {
        case 'Admin':
          target = const AdminDashboardScreen();
          break;
        case 'Counter':
          target = const CounterPosScreen();
          break;
        case 'Kitchen':
          target = const KitchenKdsScreen();
          break;
        default:
          target = const WaiterAppScreen();
      }

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => target),
      );
    } catch (e) {
      _showToast('Login error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            width: 400,
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.grey.shade200),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF2FF),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.point_of_sale_rounded,
                    size: 40,
                    color: Color(0xFF4318FF),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  _shopName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Staff Login',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _usernameCtrl,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'Username',
                    prefixIcon: const Icon(
                      Icons.person_outline_rounded,
                      color: Color(0xFF4318FF),
                    ),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _pinCtrl,
                  obscureText: _obscurePin,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _handleLogin(),
                  decoration: InputDecoration(
                    labelText: 'Login PIN',
                    prefixIcon: const Icon(
                      Icons.lock_outline_rounded,
                      color: Color(0xFF4318FF),
                    ),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePin
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: Colors.grey,
                        size: 20,
                      ),
                      onPressed: () =>
                          setState(() => _obscurePin = !_obscurePin),
                    ),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _handleLogin,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF4318FF),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : const Text(
                            'LOGIN',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                              letterSpacing: 1,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}