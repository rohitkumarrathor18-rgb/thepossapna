// File: lib/utils/helpers.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/notification_service.dart';

String formatToAMPM(String? isoString) {
  if (isoString == null || isoString.isEmpty) return '--:--';
  try {
    final DateTime dt = DateTime.parse(isoString).toLocal();
    return DateFormat('hh:mm a').format(dt);
  } catch (_) {
    return '--:--';
  }
}

int calculateItemPrice(Map<String, dynamic> item, [String note = '']) {
  final int basePrice = int.tryParse(item['price']?.toString() ?? '0') ?? 0;
  int extraPrice = 0;

  // Addon tags like "+Extra Cheese (+₹30)" ka price auto add karein
  final addonPattern = RegExp(r'\+[^•\n]*?\(\+₹\s*(\d+)\s*\)');
  for (final m in addonPattern.allMatches(note)) {
    extraPrice += int.tryParse(m.group(1) ?? '0') ?? 0;
  }
  final remainingNote = note.replaceAll(addonPattern, '');

  // Fallback for standalone "(+₹N)" tags
  final extraPattern = RegExp(r'\(\+₹\s*(\d+)\s*\)');
  for (final m in extraPattern.allMatches(remainingNote)) {
    extraPrice += int.tryParse(m.group(1) ?? '0') ?? 0;
  }
  final plainNote = remainingNote.replaceAll(extraPattern, '');

  // Plain free-text note mein 'jain' hone par automatic ₹10 add (addon tags se double charge nahi hoga)
  if (plainNote.toLowerCase().contains('jain')) {
    extraPrice += 10;
  }

  return basePrice + extraPrice;
}

num parseMenuPrice(Map<String, dynamic> item) {
  final dynamic raw =
      item['price'] ?? item['selling_price'] ?? item['rate'] ?? 0;
  if (raw is num) return raw;
  return num.tryParse(raw.toString().replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0;
}

List sortMenuLowToHigh(
  Iterable items,
) {
  final sorted = items.map((e) => Map<String, dynamic>.from(e)).toList();
  sorted.sort((a, b) => parseMenuPrice(a).compareTo(parseMenuPrice(b)));
  return sorted;
}

void showProfessionalTopNotification(
  BuildContext context,
  String title,
  String message,
  IconData icon,
  Color color, {
  VoidCallback? onTap,
}) {
  // Play subtle alert sound + haptic feedback
  NotificationService.instance.playAlertSound();

  // --- IN-APP TOP OVERLAY LOGIC ---
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return;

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
    builder: (ctx) {
      final double screenWidth = MediaQuery.of(ctx).size.width;
      final bool isMobile = screenWidth < 600;

      final double notifWidth = isMobile ? screenWidth * 0.9 : 400.0;
      final double leftPos = isMobile
          ? (screenWidth - notifWidth) / 2
          : (screenWidth - notifWidth - 24);

      return Positioned(
        top: isMobile ? 50.0 : 24.0,
        left: leftPos,
        width: notifWidth,
        child: Material(
          color: Colors.transparent,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: -150.0, end: 0.0),
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutBack,
            builder: (context, value, child) {
              return Transform.translate(
                offset: Offset(0, value),
                child: child,
              );
            },
            child: Dismissible(
              key: UniqueKey(),
              direction: DismissDirection.horizontal,
              onDismissed: (_) => removeOverlay(),
              child: GestureDetector(
                onTap: () {
                  onTap?.call();
                  removeOverlay();
                },
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isMobile ? 16 : 20,
                    vertical: isMobile ? 12 : 16,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(isMobile ? 16 : 20),
                    border: Border.all(
                      color: color.withValues(alpha: 0.2),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.15),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        padding: EdgeInsets.all(isMobile ? 10 : 12),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          icon,
                          color: color,
                          size: isMobile ? 22 : 26,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: isMobile ? 15 : 17,
                                color: const Color(0xFF1E293B),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              message,
                              style: TextStyle(
                                color: const Color(0xFF64748B),
                                fontSize: isMobile ? 12 : 14,
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 2,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.close_rounded,
                          color: Colors.grey.shade400,
                          size: isMobile ? 20 : 24,
                        ),
                        onPressed: removeOverlay,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        splashRadius: 20,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  overlay.insert(overlayEntry);
  Timer(const Duration(seconds: 4), removeOverlay);
}