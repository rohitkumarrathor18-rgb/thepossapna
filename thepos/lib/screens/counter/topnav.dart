// File: lib/screens/counter/topnav.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../admin_dashboard_screen.dart';

class TopNavBar extends StatefulWidget {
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
  final VoidCallback onToggleView;
  final Function(String) onSearchChanged;
  final VoidCallback onClearSearch;
  final VoidCallback onToggleMobileSearch;
  final VoidCallback onSyncData;
  final VoidCallback onShowNotifications;
  final VoidCallback onLogout;
  final VoidCallback onOpenCartDrawer;
  final VoidCallback onAddExpenseTap; 
  final VoidCallback onMasterKitchenTap; 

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
    required this.onToggleView,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onToggleMobileSearch,
    required this.onSyncData,
    required this.onShowNotifications,
    required this.onLogout,
    required this.onOpenCartDrawer,
    required this.onAddExpenseTap,
    required this.onMasterKitchenTap,
  });

  @override
  State<TopNavBar> createState() => _TopNavBarState();
}

class _TopNavBarState extends State<TopNavBar> with SingleTickerProviderStateMixin {
  late AnimationController _syncController;

  @override
  void initState() {
    super.initState();
    _syncController = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));
  }

  @override
  void dispose() {
    _syncController.dispose();
    super.dispose();
  }

  void _handleSync() {
    _syncController.repeat();
    widget.onSyncData();
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) {
        _syncController.stop();
        _syncController.reset();
      }
    });
  }

  String _getInitials(String name) {
    if (name.isEmpty) {
      return 'POS';
    }
    List<String> words = name.trim().split(RegExp(r'\s+'));
    if (words.length == 1) {
      return words[0].length <= 3 ? words[0].toUpperCase() : words[0].substring(0, 3).toUpperCase();
    }
    String initials = '';
    for (int i = 0; i < words.length && i < 3; i++) {
      if (words[i].isNotEmpty) {
        initials += words[i][0];
      }
    }
    return initials.toUpperCase();
  }

  Widget _buildDesktopChip({required String title, required IconData icon, required Color color, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.only(right: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12), border: Border.all(color: color.withValues(alpha: 0.15), width: 1.5)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, color: color, size: 18), const SizedBox(width: 8), Text(title, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 13, letterSpacing: 0.5))]),
      ),
    );
  }

  Widget _buildMobileActionNode({required Widget child, required Color color, required VoidCallback onTap, bool isOutlined = false}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(8), 
        decoration: BoxDecoration(color: isOutlined ? Colors.white : color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12), border: Border.all(color: isOutlined ? Colors.grey.shade300 : color.withValues(alpha: 0.2), width: 1.5)),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarIconBrightness: Brightness.dark, statusBarColor: Colors.white));

    String displayShopName = widget.shopName.isEmpty ? 'THE POS' : widget.shopName;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Colors.grey.shade200, width: 1)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10, offset: const Offset(0, 4))]),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.isMobile ? 12 : 24, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 40, height: 40,
                    decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF4318FF), Color(0xFF868CFF)], begin: Alignment.topLeft, end: Alignment.bottomRight), shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x664318FF), blurRadius: 8, offset: Offset(0, 3))]),
                    alignment: Alignment.center,
                    child: Text(_getInitials(displayShopName), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: 1)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(children: [Flexible(child: Text(displayShopName.toUpperCase(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Color(0xFF1E293B), letterSpacing: -0.5), overflow: TextOverflow.ellipsis)), const SizedBox(width: 4), const Icon(Icons.verified, color: Color(0xFF05CD99), size: 16)]),
                        Row(children: [Container(width: 6, height: 6, decoration: const BoxDecoration(color: Color(0xFF05CD99), shape: BoxShape.circle)), const SizedBox(width: 6), Flexible(child: Text('Online • ${widget.staffName.toUpperCase()}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B)), overflow: TextOverflow.ellipsis))])
                      ]
                    ),
                  ),
                  InkWell(
                    onTap: widget.onShowNotifications, borderRadius: BorderRadius.circular(50),
                    child: Stack(
                      alignment: Alignment.center, 
                      children: [
                        const Padding(padding: EdgeInsets.all(6.0), child: Icon(Icons.notifications_none_rounded, size: 26, color: Color(0xFF1E293B))),
                        if (widget.notificationCount > 0)
                          Positioned(right: 2, top: 2, child: Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: const Color(0xFFEF4444), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)), child: Text('${widget.notificationCount}', style: const TextStyle(fontSize: 8, color: Colors.white, fontWeight: FontWeight.bold))))
                      ]
                    ),
                  ),
                  if (widget.isMobile) ...[
                    const SizedBox(width: 8),
                    InkWell(
                        onTap: widget.onOpenCartDrawer, borderRadius: BorderRadius.circular(12),
                        child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF4318FF), Color(0xFF868CFF)]), borderRadius: BorderRadius.circular(12)),
                            child: Row(children: [const Icon(Icons.shopping_cart_outlined, color: Colors.white, size: 18), if (widget.cartListLength > 0) ...[const SizedBox(width: 6), Text('${widget.cartListLength}', style: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w900))]])
                        )
                    )
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Container(
                height: 45,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 4))], border: Border.all(color: Colors.grey.shade200)),
                child: TextField(
                  controller: widget.searchController, onChanged: widget.onSearchChanged,
                  decoration: InputDecoration(
                    hintText: 'Search for tables, orders...', hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13, fontWeight: FontWeight.bold), border: InputBorder.none,
                    prefixIcon: const Icon(Icons.search, color: Color(0xFFF97316), size: 20),
                    suffixIcon: widget.globalSearchQuery.isNotEmpty ? IconButton(icon: const Icon(Icons.close, size: 18, color: Colors.grey), onPressed: widget.onClearSearch) : const Icon(Icons.mic_none, color: Colors.grey, size: 20),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  )
                )
              ),
              const SizedBox(height: 12),
              if (!widget.isMobile) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildDesktopChip(title: 'TAKEAWAY', icon: Icons.shopping_bag_outlined, color: const Color(0xFFF97316), onTap: widget.onTakeawayTap),
                      _buildDesktopChip(title: widget.isNotepadMode ? 'TABLES' : 'NOTEPAD', icon: widget.isNotepadMode ? Icons.table_restaurant : Icons.receipt_long, color: const Color(0xFF4318FF), onTap: widget.onToggleView),
                      _buildDesktopChip(title: 'EXPENSE', icon: Icons.account_balance_wallet_outlined, color: const Color(0xFFEAB308), onTap: widget.onAddExpenseTap),
                      _buildDesktopChip(title: 'MASTER KDS', icon: Icons.soup_kitchen, color: const Color(0xFFEF4444), onTap: widget.onMasterKitchenTap),
                      _buildDesktopChip(title: 'ADMIN', icon: Icons.admin_panel_settings_outlined, color: const Color(0xFF1E293B), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const AdminDashboardScreen()))),
                      _buildDesktopChip(title: 'SYNC', icon: Icons.sync, color: const Color(0xFF8B5CF6), onTap: _handleSync),
                      _buildDesktopChip(title: 'LOGOUT', icon: Icons.power_settings_new, color: const Color(0xFFEF4444), onTap: widget.onLogout),
                    ],
                  )
                )
              ] else ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildMobileActionNode(child: const Icon(Icons.shopping_bag_outlined, color: Color(0xFFF97316), size: 20), color: const Color(0xFFF97316), onTap: widget.onTakeawayTap),
                      const SizedBox(width: 8),
                      _buildMobileActionNode(child: Icon(widget.isNotepadMode ? Icons.table_restaurant : Icons.receipt_long, color: const Color(0xFF4318FF), size: 20), color: const Color(0xFF4318FF), onTap: widget.onToggleView),
                      const SizedBox(width: 8),
                      _buildMobileActionNode(child: const Icon(Icons.account_balance_wallet_outlined, color: Color(0xFFEAB308), size: 20), color: const Color(0xFFEAB308), onTap: widget.onAddExpenseTap),
                      const SizedBox(width: 8),
                      _buildMobileActionNode(child: const Icon(Icons.soup_kitchen, color: Color(0xFFEF4444), size: 20), color: const Color(0xFFEF4444), onTap: widget.onMasterKitchenTap),
                      const SizedBox(width: 8),
                      _buildMobileActionNode(child: const Icon(Icons.admin_panel_settings_outlined, color: Color(0xFF1E293B), size: 20), color: const Color(0xFF1E293B), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const AdminDashboardScreen())), isOutlined: true),
                      const SizedBox(width: 8),
                      _buildMobileActionNode(child: RotationTransition(turns: Tween(begin: 0.0, end: 1.0).animate(_syncController), child: const Icon(Icons.sync, color: Color(0xFF8B5CF6), size: 20)), color: const Color(0xFF8B5CF6), onTap: _handleSync, isOutlined: true),
                      const SizedBox(width: 8),
                      _buildMobileActionNode(child: const Icon(Icons.power_settings_new, color: Color(0xFFEF4444), size: 20), color: const Color(0xFFEF4444), onTap: widget.onLogout, isOutlined: true),
                    ],
                  ),
                )
              ],
            ],
          ),
        ),
      ),
    );
  }
}