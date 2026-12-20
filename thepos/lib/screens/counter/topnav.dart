// File: lib/screens/counter/topnav.dart
import 'package:flutter/material.dart';
import '../admin/admin_dashboard_screen.dart';

class TopNavBar extends StatelessWidget {
  final bool isMobile;
  final String staffName;
  final String shopName;
  final bool isNotepadMode;
  final String globalSearchQuery;
  final TextEditingController searchController;
  final bool showMobileSearch;
  final int notificationCount;
  final int cartListLength;
  final VoidCallback onTakeawayTap;
  final VoidCallback? onDirectBillTap;
  final VoidCallback? onGuestOrderTap;
  final VoidCallback onToggleView;
  final Function onSearchChanged;
  final VoidCallback onClearSearch;
  final VoidCallback onToggleMobileSearch;
  final VoidCallback onSyncData;
  final VoidCallback onShowNotifications;
  final VoidCallback onLogout;
  final VoidCallback onOpenCartDrawer;
  final VoidCallback? onAddExpenseTap;
  final VoidCallback? onMasterKitchenTap;
  final VoidCallback? onAdminTap;

  const TopNavBar({
    super.key,
    required this.isMobile,
    required this.staffName,
    required this.shopName,
    required this.isNotepadMode,
    required this.globalSearchQuery,
    required this.searchController,
    required this.showMobileSearch,
    required this.notificationCount,
    required this.cartListLength,
    required this.onTakeawayTap,
    this.onDirectBillTap,
    this.onGuestOrderTap,
    required this.onToggleView,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onToggleMobileSearch,
    required this.onSyncData,
    required this.onShowNotifications,
    required this.onLogout,
    required this.onOpenCartDrawer,
    this.onAddExpenseTap,
    this.onMasterKitchenTap,
    this.onAdminTap,
  });

  void _openAdminScreen(BuildContext context) {
    if (onAdminTap != null) {
      onAdminTap!.call();
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AdminDashboardScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      color: const Color(0xFFF8FAFC),
      child: Column(
        children: [
          // Row 1: Brand Avatar + Search + Bell
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFF4318FF),
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: Text(
                  shopName.isNotEmpty
                      ? shopName
                            .trim()
                            .split(' ')
                            .take(2)
                            .map((w) => w.isNotEmpty ? w[0] : '')
                            .join()
                            .toUpperCase()
                      : 'POS',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        shopName.toUpperCase(),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 14.5,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(width: 5),
                      const Icon(
                        Icons.verified_rounded,
                        size: 15,
                        color: Color(0xFF05CD99),
                      ),
                    ],
                  ),
                  Text(
                    '• Online • $staffName',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF05CD99),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 16),

              if (!isMobile)
                Expanded(
                  child: SizedBox(
                    height: 38,
                    child: TextField(
                      controller: searchController,
                      onChanged: (v) => onSearchChanged(v),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search for tables, orders...',
                        hintStyle: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF94A3B8),
                        ),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          size: 18,
                          color: Color(0xFF64748B),
                        ),
                        suffixIcon: globalSearchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: Colors.grey,
                                ),
                                onPressed: onClearSearch,
                              )
                            : null,
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.grey.shade200),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.grey.shade200),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                            color: Color(0xFF4318FF),
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              else ...[
                const Spacer(),
                IconButton(
                  onPressed: onToggleMobileSearch,
                  icon: const Icon(
                    Icons.search_rounded,
                    color: Color(0xFF475569),
                  ),
                ),
              ],

              const SizedBox(width: 8),

              // Notification Bell
              Stack(
                clipBehavior: Clip.none,
                children: [
                  IconButton(
                    onPressed: onShowNotifications,
                    icon: const Icon(
                      Icons.notifications_none_rounded,
                      color: Color(0xFF334155),
                    ),
                  ),
                  if (notificationCount > 0)
                    Positioned(
                      right: 6,
                      top: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$notificationCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                ],
              ),

              if (isMobile || MediaQuery.of(context).size.width < 1200)
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    IconButton(
                      onPressed: onOpenCartDrawer,
                      icon: const Icon(
                        Icons.receipt_long_rounded,
                        color: Color(0xFF4318FF),
                      ),
                    ),
                    if (cartListLength > 0)
                      Positioned(
                        right: 6,
                        top: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF05CD99),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$cartListLength',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),

          if (isMobile && showMobileSearch) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 38,
              child: TextField(
                controller: searchController,
                onChanged: (v) => onSearchChanged(v),
                decoration: InputDecoration(
                  hintText: 'Search for tables, orders...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: Colors.grey.shade200),
                  ),
                ),
              ),
            ),
          ],

          const SizedBox(height: 10),

          // Row 2: Action Pills (TAKEAWAY | NOTEPAD/TABLES | EXPENSE | MASTER KDS | ADMIN | SYNC | LOGOUT)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _pillButton(
                  icon: Icons.takeout_dining_outlined,
                  label: 'TAKEAWAY',
                  bgColor: const Color(0xFFFFF7ED),
                  borderColor: const Color(0xFFFED7AA),
                  textColor: const Color(0xFFEA580C),
                  onTap: onTakeawayTap,
                ),
                const SizedBox(width: 8),
                _pillButton(
                  icon: Icons.receipt_long_rounded,
                  label: 'DIRECT BILL',
                  bgColor: const Color(0xFFECFDF5),
                  borderColor: const Color(0xFFA7F3D0),
                  textColor: const Color(0xFF059669),
                  onTap: onDirectBillTap ?? onTakeawayTap,
                ),
                if (onGuestOrderTap != null) ...[
                  const SizedBox(width: 8),
                  _pillButton(
                    icon: Icons.person_add_alt_1_outlined,
                    label: 'GUEST ORDER',
                    bgColor: const Color(0xFFF3E8FF),
                    borderColor: const Color(0xFFD8B4FE),
                    textColor: const Color(0xFF7E22CE),
                    onTap: onGuestOrderTap!,
                  ),
                ],

                const SizedBox(width: 8),
                _pillButton(
                  icon: isNotepadMode
                      ? Icons.table_restaurant_outlined
                      : Icons.edit_note_rounded,
                  label: isNotepadMode ? 'TABLES' : 'NOTEPAD',
                  bgColor: isNotepadMode
                      ? const Color(0xFF4318FF)
                      : const Color(0xFFEEF2FF),
                  borderColor: const Color(0xFFC7D2FE),
                  textColor: isNotepadMode
                      ? Colors.white
                      : const Color(0xFF4318FF),
                  onTap: onToggleView,
                ),
                if (onAddExpenseTap != null) ...[
                  const SizedBox(width: 8),
                  _pillButton(
                    icon: Icons.account_balance_wallet_outlined,
                    label: 'EXPENSE',
                    bgColor: const Color(0xFFFEFCE8),
                    borderColor: const Color(0xFFFEF08A),
                    textColor: const Color(0xFFCA8A04),
                    onTap: onAddExpenseTap!,
                  ),
                ],
                if (onMasterKitchenTap != null) ...[
                  const SizedBox(width: 8),
                  _pillButton(
                    icon: Icons.soup_kitchen_outlined,
                    label: 'MASTER KDS',
                    bgColor: const Color(0xFFFDF2F8),
                    borderColor: const Color(0xFFFBCFE8),
                    textColor: const Color(0xFFDB2777),
                    onTap: onMasterKitchenTap!,
                  ),
                ],
                const SizedBox(width: 8),
                _pillButton(
                  icon: Icons.admin_panel_settings_outlined,
                  label: 'ADMIN',
                  bgColor: const Color(0xFFF1F5F9),
                  borderColor: const Color(0xFFCBD5E1),
                  textColor: const Color(0xFF0F172A),
                  onTap: () => _openAdminScreen(context),
                ),
                const SizedBox(width: 8),
                _pillButton(
                  icon: Icons.sync_rounded,
                  label: 'SYNC',
                  bgColor: const Color(0xFFF0F9FF),
                  borderColor: const Color(0xFFBAE6FD),
                  textColor: const Color(0xFF0284C7),
                  onTap: onSyncData,
                ),
                const SizedBox(width: 8),
                _pillButton(
                  icon: Icons.power_settings_new_rounded,
                  label: 'LOGOUT',
                  bgColor: const Color(0xFFFEF2F2),
                  borderColor: const Color(0xFFFECACA),
                  textColor: const Color(0xFFDC2626),
                  onTap: onLogout,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pillButton({
    required IconData icon,
    required String label,
    required Color bgColor,
    required Color borderColor,
    required Color textColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: textColor),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: textColor,
                fontWeight: FontWeight.w800,
                fontSize: 11.5,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}