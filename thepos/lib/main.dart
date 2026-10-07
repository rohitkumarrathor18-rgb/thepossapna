// File: lib/main.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_fonts/google_fonts.dart'; 
import 'services/notification_service.dart';
import 'screens/splash_screen.dart';
import 'screens/counter_pos_screen.dart';
import 'screens/kitchen_kds_screen.dart' as kds; 
import 'screens/waiter_app_screen.dart';
import 'screens/admin_dashboard_screen.dart';

void main() async {
  try {
    WidgetsFlutterBinding.ensureInitialized();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp, 
      DeviceOrientation.portraitDown, 
      DeviceOrientation.landscapeLeft, 
      DeviceOrientation.landscapeRight
    ]);
    await initNotifications();
    await Supabase.initialize(
      url: 'https://knhaaawevszvjynympde.supabase.co', 
      publishableKey: 'sb_publishable_O_fpelPsUcVIsz30Iw0g6Q_l7GjEmby'
    );
    final prefs = await SharedPreferences.getInstance();
    final String? savedRole = prefs.getString('saved_role');
    runApp(ThePosSystemApp(savedRole: savedRole));
  } catch (e, stacktrace) {
    debugPrint("FATAL ERROR IN MAIN: $e\n$stacktrace");
    runApp(MaterialApp(
      home: Scaffold(
        body: Center(
          child: Text("Startup Error: $e", style: const TextStyle(color: Colors.red))
        )
      )
    ));
  }
}

class ThePosSystemApp extends StatelessWidget {
  final String? savedRole;
  const ThePosSystemApp({super.key, this.savedRole});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SAPNA POS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: GoogleFonts.poppins().fontFamily, 
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        appBarTheme: const AppBarTheme(
          elevation: 0, 
          backgroundColor: Colors.white, 
          surfaceTintColor: Colors.transparent, 
          iconTheme: IconThemeData(color: Color(0xFF1E293B))
        ),
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4318FF))
      ),
      home: savedRole != null ? _getScreenForRole(savedRole!) : const SplashScreen()
    );
  }

  Widget _getScreenForRole(String role) {
    switch (role.toUpperCase()) {
      case 'COUNTER': return const CounterPosScreen();
      case 'KITCHEN': return const kds.KitchenKdsScreen(); 
      case 'WAITER': return const WaiterAppScreen();
      case 'EDITOR': 
      case 'ADMIN': return const AdminDashboardScreen(); 
      default: return const StaffLoginScreen();
    }
  }
}