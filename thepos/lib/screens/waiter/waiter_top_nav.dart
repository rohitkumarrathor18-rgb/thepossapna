// File: lib/screens/waiter/waiter_top_nav.dart
import 'package:flutter/material.dart';

class WaiterTopNav extends StatelessWidget {
  final String staffName;
  final String shopName;
  final int activeTabIndex;
  final int cartCount;
  final int activeTablesCount;
  final Function(int) onTabChanged;
  final VoidCallback onOpenCart;
  final VoidCallback onSync;
  final VoidCallback onLogout;

  const WaiterTopNav({
    super.key,
    required this.staffName,
    required this.shopName,
    required this.activeTabIndex,
    required this.cartCount,
    required this.activeTablesCount,
    required this.onTabChanged,
    required this.onOpenCart,
    required this.onSync,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final String initials = shopName
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(3)
        .map((w) => w[0].toUpperCase())
        .join();

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: const Color(0xFF4318FF),
                child: Text(
                  initials.isEmpty ? 'POS' : initials,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      shopName.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: Color(0xFF05CD99),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            'Waiter • $staffName',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Cart Quick Button
              Stack(
                clipBehavior: Clip.none,
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.shopping_bag_outlined,
                      color: Color(0xFF4318FF),
                    ),
                    tooltip: 'Order Cart',
                    onPressed: onOpenCart,
                  ),
                  if (cartCount > 0)
                    Positioned(
                      right: 4,
                      top: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: const BoxDecoration(
                          color: Color(0xFF05CD99),
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '$cartCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                ],
              ),

              IconButton(
                icon: const Icon(Icons.sync_rounded, color: Color(0xFF1E293B)),
                tooltip: 'Sync',
                onPressed: onSync,
              ),
              IconButton(
                icon: const Icon(Icons.logout_rounded, color: Colors.redAccent),
                tooltip: 'Logout',
                onPressed: onLogout,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _navPill(
                  icon: Icons.grid_view_rounded,
                  label: 'TABLES',
                  badge: null,
                  selected: activeTabIndex == 0,
                  onTap: () => onTabChanged(0),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _navPill(
                  icon: Icons.restaurant_menu_rounded,
                  label: 'MENU',
                  badge: null,
                  selected: activeTabIndex == 1,
                  onTap: () => onTabChanged(1),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _navPill(
                  icon: Icons.receipt_long_rounded,
                  label: 'ACTIVE',
                  badge: activeTablesCount > 0 ? '$activeTablesCount' : null,
                  selected: activeTabIndex == 2,
                  onTap: () => onTabChanged(2),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _navPill({
    required IconData icon,
    required String label,
    required String? badge,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF4318FF) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? const Color(0xFF4318FF) : Colors.grey.shade200,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? Colors.white : const Color(0xFF475569),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: selected ? Colors.white : const Color(0xFF475569),
                ),
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: selected ? Colors.white : const Color(0xFF05CD99),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    color: selected ? const Color(0xFF4318FF) : Colors.white,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}