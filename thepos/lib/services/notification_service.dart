// File: lib/services/notification_service.dart
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

final ValueNotifier<String?> notificationRoutingNotifier = ValueNotifier(null);
final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();

Future<void> initNotifications() async {
  // 🔥 FIX 1: Safe Platform Check (Windows aur Web ke liye Native bypass karenge taaki crash na ho)
  if (kIsWeb || Platform.isWindows || Platform.isLinux) {
    debugPrint("Native Local Notifications bypassed for Windows/Web. Using In-App Overlay only.");
    return;
  }

  // Settings for Android
  const AndroidInitializationSettings initializationSettingsAndroid = AndroidInitializationSettings('@mipmap/ic_launcher');
  
  // Settings for iOS
  const IOSInitializationSettings initializationSettingsIOS = IOSInitializationSettings(
    requestAlertPermission: true,
    requestBadgePermission: true,
    requestSoundPermission: true,
  );

  // 🔥 FIX 2: Added Settings for Mac (Isi ki wajah se aapke Mac par null error aaya tha)
  const MacOSInitializationSettings initializationSettingsMacOS = MacOSInitializationSettings(
    requestAlertPermission: true,
    requestBadgePermission: true,
    requestSoundPermission: true,
  );

  const InitializationSettings initializationSettings = InitializationSettings(
    android: initializationSettingsAndroid,
    iOS: initializationSettingsIOS,
    macOS: initializationSettingsMacOS, // Mac ki settings pass ki gayi
  );

  await flutterLocalNotificationsPlugin.initialize(
    initializationSettings,
    onSelectNotification: (String? payload) async {
      if (payload != null) {
        notificationRoutingNotifier.value = payload;
      }
    },
  );

  debugPrint("Native Local Notifications Initialized for Mobile & Mac");
}

Future<void> showNativeNotification(String title, String body, String payloadTable) async {
  // Prevent Native trigger on Windows and Web
  if (kIsWeb || Platform.isWindows || Platform.isLinux) return;

  const AndroidNotificationDetails androidNotificationDetails = AndroidNotificationDetails(
    'sapna_pos_alerts', 
    'POS Alerts',
    'Important alerts for Kitchen and Waiters', 
    importance: Importance.max,
    priority: Priority.high,
    enableVibration: true,
    playSound: true,
  );

  const IOSNotificationDetails iosNotificationDetails = IOSNotificationDetails(
    presentSound: true, presentAlert: true, presentBadge: true
  );

  const MacOSNotificationDetails macOsNotificationDetails = MacOSNotificationDetails(
    presentSound: true, presentAlert: true, presentBadge: true
  );

  const NotificationDetails notificationDetails = NotificationDetails(
    android: androidNotificationDetails,
    iOS: iosNotificationDetails,
    macOS: macOsNotificationDetails,
  );

  await flutterLocalNotificationsPlugin.show(
    DateTime.now().millisecond, 
    title,
    body,
    notificationDetails,
    payload: payloadTable
  );
}