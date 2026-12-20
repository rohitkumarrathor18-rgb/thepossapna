// File: lib/screens/admin/admin_dashboard_screen.dart
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../splash_screen.dart';
import 'live_operational_tab.dart';
import 'advanced_graph_screen.dart';
import 'enhanced_menu_tab.dart';
import 'kitchens_tab.dart';
import 'floor_plan_tab.dart';
import 'inventory_tab.dart';
import 'staff_tab.dart';
import 'shop_settings_tab.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int _selectedIndex = 0;

  final List<Widget> _tabs = const [
    LiveOperationalTab(),
    AdvancedGraphScreen(),
    EnhancedMenuTab(),
    KitchensTab(),
    FloorPlanTab(),
    InventoryTab(),
    StaffTab(),
    ShopSettingsTab(),
  ];

  final List<_NavItem> _navItems = const [
    _NavItem(
      label: 'Live Dashboard',
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard_rounded,
    ),
    _NavItem(
      label: 'Analytics',
      icon: Icons.bar_chart_outlined,
      selectedIcon: Icons.bar_chart_rounded,
    ),
    _NavItem(
      label: 'Menu Manager',
      icon: Icons.restaurant_menu_outlined,
      selectedIcon: Icons.restaurant_menu_rounded,
    ),
    _NavItem(
      label: 'Kitchen Stations',
      icon: Icons.soup_kitchen_outlined,
      selectedIcon: Icons.soup_kitchen_rounded,
    ),
    _NavItem(
      label: 'Floor & Tables',
      icon: Icons.table_restaurant_outlined,
      selectedIcon: Icons.table_restaurant_rounded,
    ),
    _NavItem(
      label: 'Inventory',
      icon: Icons.inventory_2_outlined,
      selectedIcon: Icons.inventory_2_rounded,
    ),
    _NavItem(
      label: 'Staff Accounts',
      icon: Icons.people_outline_rounded,
      selectedIcon: Icons.people_rounded,
    ),
    _NavItem(
      label: 'Shop Settings',
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings_rounded,
    ),
  ];

  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('saved_role');
    await prefs.remove('saved_username');
    await prefs.remove('saved_section');
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const StaffLoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = MediaQuery.of(context).size.width >= 900;
    final bool canGoBack = Navigator.canPop(context);

    if (isDesktop) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: Row(
          children: [
            NavigationRail(
              backgroundColor: Colors.white,
              elevation: 4,
              extended: true,
              minExtendedWidth: 230,
              selectedIndex: _selectedIndex,
              onDestinationSelected: (idx) =>
                  setState(() => _selectedIndex = idx),
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: canGoBack
                    ? TextButton.icon(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: Color(0xFF4318FF),
                        ),
                        label: const Text(
                          'Back to POS',
                          style: TextStyle(
                            color: Color(0xFF4318FF),
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      )
                    : const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.admin_panel_settings_rounded,
                            color: Color(0xFF4318FF),
                            size: 26,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Admin Panel',
                            style: TextStyle(
                              color: Color(0xFF1E293B),
                              fontWeight: FontWeight.w900,
                              fontSize: 18,
                            ),
                          ),
                        ],
                      ),
              ),
              trailing: Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: TextButton.icon(
                      onPressed: _logout,
                      icon: const Icon(
                        Icons.logout_rounded,
                        color: Color(0xFFEF4444),
                        size: 18,
                      ),
                      label: const Text(
                        'Logout',
                        style: TextStyle(
                          color: Color(0xFFEF4444),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              selectedIconTheme: const IconThemeData(color: Color(0xFF4318FF)),
              unselectedIconTheme: const IconThemeData(
                color: Color(0xFF64748B),
              ),
              selectedLabelTextStyle: const TextStyle(
                color: Color(0xFF4318FF),
                fontWeight: FontWeight.w900,
              ),
              unselectedLabelTextStyle: const TextStyle(
                color: Color(0xFF64748B),
                fontWeight: FontWeight.w700,
              ),
              destinations: _navItems
                  .map(
                    (item) => NavigationRailDestination(
                      icon: Icon(item.icon),
                      selectedIcon: Icon(item.selectedIcon),
                      label: Text(item.label),
                    ),
                  )
                  .toList(),
            ),
            Expanded(
              child: IndexedStack(index: _selectedIndex, children: _tabs),
            ),
          ],
        ),
      );
    }

    // Mobile / Tablet Layout
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 1,
        leading: canGoBack
            ? IconButton(
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: Color(0xFF4318FF),
                ),
                onPressed: () => Navigator.pop(context),
              )
            : null,
        title: Text(
          _navItems[_selectedIndex].label,
          style: const TextStyle(
            fontWeight: FontWeight.w900,
            color: Color(0xFF1E293B),
            fontSize: 18,
          ),
        ),
        actions: [
          Builder(
            builder: (c) => IconButton(
              icon: const Icon(
                Icons.menu_rounded,
                color: Color(0xFF1E293B),
                size: 26,
              ),
              onPressed: () => Scaffold.of(c).openEndDrawer(),
            ),
          ),
        ],
      ),
      endDrawer: Drawer(
        backgroundColor: Colors.white,
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.only(top: 56, bottom: 20, left: 20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF4318FF), Color(0xFF868CFF)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.admin_panel_settings_rounded,
                    color: Colors.white,
                    size: 38,
                  ),
                  SizedBox(height: 10),
                  Text(
                    'Admin Panel',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: _navItems.length,
                itemBuilder: (ctx, i) {
                  final item = _navItems[i];
                  final bool isSel = _selectedIndex == i;
                  return ListTile(
                    leading: Icon(
                      isSel ? item.selectedIcon : item.icon,
                      color: isSel
                          ? const Color(0xFF4318FF)
                          : const Color(0xFF64748B),
                    ),
                    title: Text(
                      item.label,
                      style: TextStyle(
                        color: isSel
                            ? const Color(0xFF4318FF)
                            : const Color(0xFF334155),
                        fontWeight: isSel ? FontWeight.w900 : FontWeight.w700,
                      ),
                    ),
                    selected: isSel,
                    selectedTileColor: const Color(0xFFEEF2FF),
                    onTap: () {
                      setState(() => _selectedIndex = i);
                      Navigator.pop(ctx);
                    },
                  );
                },
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(16),
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF4444),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _logout,
                icon: const Icon(Icons.logout_rounded),
                label: const Text(
                  'LOGOUT ADMIN',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ),
          ],
        ),
      ),
      body: IndexedStack(index: _selectedIndex, children: _tabs),
    );
  }
}

class _NavItem {
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  const _NavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });
}