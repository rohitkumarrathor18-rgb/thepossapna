// File: lib/utils/helpers.dart
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'dart:async';
import '../services/notification_service.dart';

String formatToAMPM(String? isoString) {
  if (isoString == null || isoString.isEmpty) return '--:--';
  try {
    DateTime dt = DateTime.parse(isoString).toLocal();
    return DateFormat('hh:mm a').format(dt);
  } catch (e) {
    return '--:--';
  }
}

int calculateItemPrice(Map<String, dynamic> item, String note) {
  int basePrice = int.tryParse(item['price'].toString()) ?? 0;
  return basePrice;
}

void showProfessionalTopNotification(BuildContext context, String title, String message, IconData icon, Color color, {VoidCallback? onTap}) {
  
  // 🔥 FIRE NATIVE SYSTEM NOTIFICATION IN BACKGROUND 🔥
  String payload = "";
  if (message.contains("Table: ")) {
    payload = message.split("Table: ")[1].trim();
  } else if (message.contains("on ")) {
    payload = message.split("on ")[1].trim();
  } else {
    payload = message; 
  }
  showNativeNotification(title, message, payload);

  // --- IN-APP OVERLAY LOGIC ---
  final overlay = Overlay.of(context);
  late OverlayEntry overlayEntry;
  bool isRemoved = false;

  void removeOverlay() {
    if (!isRemoved) {
      isRemoved = true;
      if (overlayEntry.mounted) {
        overlayEntry.remove();
      }
    }
  }

  overlayEntry = OverlayEntry(
    builder: (context) {
      final double screenWidth = MediaQuery.of(context).size.width;
      final bool isMobile = screenWidth < 600;

      final double notifWidth = isMobile ? screenWidth * 0.9 : 400.0;
      final double leftPos = isMobile ? (screenWidth - notifWidth) / 2 : (screenWidth - notifWidth - 24);

      return Positioned(
        top: isMobile ? 50.0 : 24.0, 
        left: leftPos,
        width: notifWidth,
        child: Material(
          color: Colors.transparent,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: -150.0, end: 0.0),
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeOutBack, 
            builder: (context, value, child) {
              return Transform.translate(offset: Offset(0, value), child: child);
            },
            child: Dismissible(
              key: UniqueKey(),
              direction: DismissDirection.horizontal, 
              onDismissed: (direction) { removeOverlay(); },
              child: GestureDetector(
                onTap: () {
                  if (onTap != null) onTap();
                  removeOverlay(); 
                },
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: isMobile ? 16 : 20, vertical: isMobile ? 12 : 16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(isMobile ? 16 : 20),
                    border: Border.all(color: color.withValues(alpha: 0.2), width: 1.5),
                    boxShadow: [
                      BoxShadow(color: color.withValues(alpha: 0.15), blurRadius: 24, offset: const Offset(0, 8))
                    ]
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        padding: EdgeInsets.all(isMobile ? 10 : 12),
                        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), shape: BoxShape.circle),
                        child: Icon(icon, color: color, size: isMobile ? 22 : 26)
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(title, style: TextStyle(fontWeight: FontWeight.w900, fontSize: isMobile ? 15 : 17, color: const Color(0xFF1E293B)), overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 4),
                            Text(message, style: TextStyle(color: const Color(0xFF64748B), fontSize: isMobile ? 12 : 14, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis, maxLines: 2),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close_rounded, color: Colors.grey.shade400, size: isMobile ? 20 : 24),
                        onPressed: removeOverlay, 
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(), 
                        splashRadius: 20,
                      )
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
  );

  overlay.insert(overlayEntry);
  Timer(const Duration(seconds: 4), () { removeOverlay(); });
}