// File: lib/screens/splash_screen.dart
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'counter_pos_screen.dart';
import 'kitchen_kds_screen.dart' as kds; 
import 'waiter_app_screen.dart';
import 'admin_dashboard_screen.dart'; 

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 2500))..forward();
    _playStartupSound(); 
  }

  void _playStartupSound() async {
    try {
      final player = AudioPlayer();
      await player.play(AssetSource('startup.mp3'));
    } catch (e) {
      debugPrint("Startup Audio Error: $e");
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
  
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF0F172A), Color(0xFF1E293B)], begin: Alignment.topCenter, end: Alignment.bottomCenter)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ScaleTransition(
              scale: Tween<double>(begin: 0.0, end: 1.0).animate(CurvedAnimation(parent: _controller, curve: const Interval(0.0, 0.5, curve: Curves.elasticOut))),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF4318FF), Color(0xFF868CFF)]), shape: BoxShape.circle, boxShadow: [BoxShadow(color: const Color(0xFF4318FF).withValues(alpha: 0.6), blurRadius: 40, spreadRadius: 10)]),
                child: const Icon(Icons.point_of_sale_rounded, size: 90, color: Colors.white)
              )
            ),
            const SizedBox(height: 30),
            FadeTransition(
              opacity: CurvedAnimation(parent: _controller, curve: const Interval(0.4, 0.8)),
              child: Column(
                children: [
                  const Text("THE POS", style: TextStyle(fontSize: 48, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 8, shadows: [Shadow(color: Colors.black54, blurRadius: 15, offset: Offset(0, 5))])),
                  const SizedBox(height: 12),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8), decoration: BoxDecoration(color: Colors.amber.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(30), border: Border.all(color: Colors.amber.withValues(alpha: 0.6), width: 1.5)), child: const Text("BY Mr. R.K. Rathor", style: TextStyle(fontSize: 16, color: Colors.amberAccent, fontWeight: FontWeight.bold, letterSpacing: 3)))
                ]
              )
            ),
            const SizedBox(height: 70),
            FadeTransition(
              opacity: Tween<double>(begin: 0.0, end: 1.0).animate(CurvedAnimation(parent: _controller, curve: const Interval(0.7, 1.0, curve: Curves.easeIn))),
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF0F172A), padding: const EdgeInsets.symmetric(horizontal: 50, vertical: 18), elevation: 15, shadowColor: Colors.white.withValues(alpha: 0.4), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30))),
                onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const StaffLoginScreen())),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [Text("START SYSTEM", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 1.5)), SizedBox(width: 10), Icon(Icons.arrow_forward_rounded)])
              )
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
  final SupabaseClient _client = Supabase.instance.client;
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _pinController = TextEditingController();
  
  bool _isLoading = false;
  bool _isPasswordVisible = false;

  void _verifyLogin() async {
    String user = _usernameController.text.trim().toUpperCase();
    String pin = _pinController.text.trim();

    if (user.isEmpty || pin.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('⚠️ Username and Password Required!'), backgroundColor: Colors.orange));
      return;
    }

    setState(() => _isLoading = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    
    try {
      final response = await _client.from('staff_accounts').select().eq('username', user).eq('pin', pin).maybeSingle();
          
      if (!mounted) return;
      
      if (response == null) {
        messenger.showSnackBar(const SnackBar(content: Text('❌ Invalid Credentials!'), backgroundColor: Colors.redAccent));
        setState(() => _isLoading = false);
        return;
      }
      
      if (response['is_active'] == false) {
        messenger.showSnackBar(const SnackBar(content: Text('🚫 Account Blocked. Contact Owner.'), backgroundColor: Colors.redAccent));
        setState(() => _isLoading = false);
        return;
      }
      
      String role = response['role'].toString().toUpperCase();
      String section = response['assigned_section']?.toString() ?? 'ALL_STATIONS';

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_role', role);
      await prefs.setString('saved_username', user);
      await prefs.setString('saved_section', section);
      
      Widget nextScreen;
      switch (role) {
        case 'COUNTER': nextScreen = const CounterPosScreen(); break;
        case 'KITCHEN': nextScreen = const kds.KitchenKdsScreen(); break; 
        case 'WAITER': nextScreen = const WaiterAppScreen(); break;
        case 'EDITOR': 
        case 'ADMIN': nextScreen = const AdminDashboardScreen(); break; 
        default: nextScreen = const StaffLoginScreen();
      }
      
      navigator.pushReplacement(MaterialPageRoute(builder: (context) => nextScreen));
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('Error connecting to database: $e'), backgroundColor: Colors.redAccent));
      setState(() => _isLoading = false);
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
            padding: const EdgeInsets.all(40),
            decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(20),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 30, offset: const Offset(0, 10))]
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: const BoxDecoration(color: Color(0xFFEEF2FF), shape: BoxShape.circle),
                  child: const Icon(Icons.shield_rounded, size: 50, color: Color(0xFF4318FF))
                ),
                const SizedBox(height: 24),
                const Text('STAFF LOGIN', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Color(0xFF2B3674), letterSpacing: 1.5)),
                const SizedBox(height: 8),
                const Text('Enter your assigned ID & Password', style: TextStyle(fontSize: 14, color: Color(0xFFA3AED0))),
                const SizedBox(height: 40),
                TextField(
                  controller: _usernameController,
                  decoration: InputDecoration(
                    labelText: 'User ID', prefixIcon: const Icon(Icons.person, color: Color(0xFF4318FF)),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _pinController,
                  obscureText: !_isPasswordVisible,
                  decoration: InputDecoration(
                    labelText: 'Password / PIN', prefixIcon: const Icon(Icons.lock, color: Color(0xFF4318FF)),
                    suffixIcon: IconButton(
                      icon: Icon(_isPasswordVisible ? Icons.visibility : Icons.visibility_off, color: Colors.grey),
                      onPressed: () { setState(() { _isPasswordVisible = !_isPasswordVisible; }); },
                    ),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC),
                  ),
                  onSubmitted: (_) => _verifyLogin(),
                ),
                const SizedBox(height: 30),
                SizedBox(
                  width: double.infinity, height: 55,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4318FF), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    onPressed: _isLoading ? null : _verifyLogin,
                    child: _isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text('AUTHORIZE', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 2))
                  )
                ),
              ]
            )
          )
        )
      )
    );
  }
}