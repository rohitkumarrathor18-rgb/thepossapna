// File: lib/main.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_fonts/google_fonts.dart';

// ignore: unused_import
import 'services/notification_service.dart';
import 'services/database_service.dart';
import 'screens/splash_screen.dart';
import 'screens/counter/counter_pos_screen.dart';
import 'screens/kitchen_kds_screen.dart' as kds;
import 'screens/waiter/waiter_app_screen.dart';
import 'screens/admin/admin_dashboard_screen.dart';

void main() async {
  try {
    WidgetsFlutterBinding.ensureInitialized();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    
    // 🔥 OFFLINE HIVE SYSTEM COMPLETELY REMOVED 🔥
    
    await initNotifications();
    await Supabase.initialize(
      url: 'https://knhaaawevszvjynympde.supabase.co',
      publishableKey: 'sb_publishable_O_fpelPsUcVIsz30Iw0g6Q_l7GjEmby',
    );
    CDSEngine.instance.warmUp();
    final prefs = await SharedPreferences.getInstance();
    final String? savedRole = prefs.getString('saved_role');
    runApp(ThePosSystemApp(savedRole: savedRole));
  } catch (e, stacktrace) {
    debugPrint("FATAL ERROR IN MAIN: $e\n$stacktrace");
    runApp(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Text(
              "Startup Error: $e",
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ),
        builder: (context, child) {
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Material(
      color: const Color(0xFFF8FAFC),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.refresh, size: 40, color: Color(0xFF4318FF)),
              const SizedBox(height: 12),
              const Text(
                'Display refresh needed',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              const Text(
                'Orders are safe in database. Refresh the page.',
                style: TextStyle(fontSize: 13, color: Colors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  };
  return child ?? const SizedBox.shrink();
},
      ),
    );
  }
}

Future<void> initNotifications() async {}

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
          iconTheme: IconThemeData(color: Color(0xFF1E293B)),
        ),
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4318FF)),
      ),
      home: savedRole != null
          ? _getScreenForRole(savedRole!)
          : const SplashScreen(),
    );
  }

  Widget _getScreenForRole(String role) {
    switch (role.toUpperCase()) {
      case 'COUNTER':
        return const CounterPosScreen();
      case 'KITCHEN':
        return const kds.KitchenKdsScreen();
      case 'WAITER':
        return const WaiterAppScreen();
      case 'EDITOR':
      case 'ADMIN':
        return const AdminDashboardScreen();
      default:
        return const StaffLoginScreen();
    }
  }
}