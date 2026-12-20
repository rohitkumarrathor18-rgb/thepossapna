// File: lib/services/notification_service.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';


final ValueNotifier<String?> notificationRoutingNotifier = ValueNotifier<String?>(null);
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  bool _isInitialized = false;

  /// App startup par (main.dart mein) call kar sakte ho
  Future<void> init() async {
    if (_isInitialized) return;
    _isInitialized = true;
    debugPrint('NotificationService initialized');
  }

  /// Alert sound + haptic vibration trigger karne ke liye
  Future<void> playAlertSound({bool vibrate = true}) async {
    try {
      await SystemSound.play(SystemSoundType.alert);
      if (vibrate) {
        await HapticFeedback.heavyImpact();
      }
    } catch (e) {
      debugPrint('Alert sound error: $e');
    }
  }

  /// General floating notification banner
  void showNotification(
    BuildContext context, {
    required String title,
    required String message,
    Color color = const Color(0xFF1E293B),
    IconData icon = Icons.notifications_active_rounded,
    bool withSound = false,
    Duration duration = const Duration(seconds: 3),
  }) {
    if (withSound) {
      playAlertSound();
    }

    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: color,
          duration: duration,
          margin: const EdgeInsets.all(16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          content: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      message,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
  }

  /// Kitchen KDS ke liye: Naya KOT aane par
  void showNewKotAlert(
    BuildContext context, {
    required String tableName,
    required int orderId,
  }) {
    showNotification(
      context,
      title: 'New KOT #$orderId 🔥',
      message: '$tableName se naya order aaya hai.',
      color: Colors.orange.shade800,
      icon: Icons.soup_kitchen_rounded,
      withSound: true,
    );
  }

  /// Waiter ke liye: Kitchen se item READY hone par
  void showOrderReadyAlert(
    BuildContext context, {
    required String tableName,
    required String itemName,
  }) {
    showNotification(
      context,
      title: 'Order Ready ✓',
      message: '$tableName: $itemName serve karne ke liye ready hai.',
      color: const Color(0xFF05CD99),
      icon: Icons.check_circle_rounded,
      withSound: true,
    );
  }

  /// Counter ke liye: Bill request aane par
  void showBillRequestAlert(
    BuildContext context, {
    required String tableName,
  }) {
    showNotification(
      context,
      title: 'Bill Requested 🧾',
      message: '$tableName par bill settle karna hai.',
      color: const Color(0xFF4318FF),
      icon: Icons.receipt_long_rounded,
      withSound: true,
    );
  }
}