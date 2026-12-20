import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'dart:async';
// File: lib/screens/kitchen_kds_screen.dart
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/database_service.dart';
import '../utils/helpers.dart';
import 'splash_screen.dart';

class KitchenKdsScreen extends StatefulWidget {
  final bool isFromCounter;
  const KitchenKdsScreen({super.key, this.isFromCounter = false});

  @override
  State<KitchenKdsScreen> createState() => _KitchenKdsScreenState();
}

class _KitchenKdsScreenState extends State<KitchenKdsScreen> {


  final CDSEngine _cds = CDSEngine.instance;
  late Stream _ordersStream;
  late Stream _menuStream;

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  String _staffName = 'Chef';
  String? _selectedSection;
  bool _isLoadingPrefs = true;

  // Views: 'TABLE', 'BATCH', 'HISTORY'
  String _activeView = 'TABLE';
  bool _mobilePanelOpen = false;

  @override
  void initState() {
    super.initState();
    _ordersStream = _cds.streamActiveOrders().asBroadcastStream();
    _menuStream = _cds.streamMenu().asBroadcastStream();
    _loadStaffAndSection();
  }

  @override
  void dispose() {
    _stopKdsAlarmLoop();
    _searchController.dispose();
    _kdsAudioPlayer.dispose();
    _newOrderAudioPlayer.dispose();
    super.dispose();
  }

  Future<void> _loadStaffAndSection() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;

    setState(() {
      _staffName = prefs.getString('saved_username') ?? 'Chef';
      if (widget.isFromCounter) {
        _selectedSection = prefs.getString('master_kds_section');
      } else {
        _selectedSection = prefs.getString('saved_section') ?? 'All';
      }
      _isLoadingPrefs = false;
    });
  }

  Future<void> _selectSection(String section) async {
    final prefs = await SharedPreferences.getInstance();
    if (widget.isFromCounter) {
      await prefs.setString('master_kds_section', section);
    }
    if (!mounted) return;
    setState(() {
      _selectedSection = section;
    });
  }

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

  int _calculateOrderTotal(List items) {
    int total = 0;
    for (final raw in items) {
      if (raw['status'] != 'CANCELLED') {
        final p = int.tryParse(raw['price'].toString()) ?? 0;
        final q = int.tryParse(raw['qty'].toString()) ?? 0;
        total += p * q;
      }
    }
    return total;
  }

  Future<void> _updateItemStatus({
    required int orderId,
    required List items,
    required int itemIdx,
    required String nextStatus,
    required String orderStatus,
    String? toastMsg,
  }) async {
    HapticFeedback.lightImpact();
    final total = _calculateOrderTotal(items);
    final future = _cds.updateKitchenItemStatus(
      orderId,
      items,
      itemIdx,
      nextStatus,
      total,
      orderStatus,
    );
    if (toastMsg != null && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              toastMsg,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            backgroundColor: const Color(0xFF1E293B),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(milliseconds: 900),
          ),
        );
    }
    unawaited(
      future.then<void>(
        (_) {},
        onError: (Object e) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Update error: $e'),
              backgroundColor: Colors.redAccent,
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
      ),
    );
  }

  bool _matchesSection(String kitchenName) {
    final sec = _selectedSection ?? 'All';
    if (sec == 'All' || sec.isEmpty) return true;
    return kitchenName.toLowerCase() == sec.toLowerCase();
  }

  bool _matchesSearch(String itemName, String tableName) {
    if (_searchQuery.isEmpty) return true;
    final q = _searchQuery.toLowerCase();
    return itemName.toLowerCase().contains(q) ||
        tableName.toLowerCase().contains(q);
  }

  // ==========================================
  // SECTION PICKER SCREEN
  // ==========================================
  Widget _buildSectionPicker() {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
              ),
              child: Row(
                children: [
                  if (widget.isFromCounter)
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(
                        Icons.arrow_back_rounded,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF4318FF).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.soup_kitchen_rounded,
                      color: Color(0xFF4318FF),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Select Kitchen Station',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder(
                stream: _menuStream,
                builder: (context, snapshot) {
                  final Set<String> sectionSet = {'All'};
                  if (snapshot.hasData && snapshot.data is List) {
                    for (final item in (snapshot.data as List)) {
                      final k = (item['kitchen_name'] ?? '').toString().trim();
                      if (k.isNotEmpty) sectionSet.add(k);
                    }
                  }
                  final sections = sectionSet.toList();

                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 780),
                        child: Wrap(
                          spacing: 14,
                          runSpacing: 14,
                          alignment: WrapAlignment.center,
                          children: sections.map((sec) {
                            final isAll = sec == 'All';
                            return Material(
                              color: isAll
                                  ? const Color(0xFF4318FF)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              child: InkWell(
                                onTap: () => _selectSection(sec),
                                borderRadius: BorderRadius.circular(16),
                                child: Container(
                                  width: 180,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 18,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: isAll
                                          ? const Color(0xFF4318FF)
                                          : const Color(0xFFE2E8F0),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF0F172A)
                                            .withValues(alpha: 0.04),
                                        blurRadius: 12,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: isAll
                                              ? Colors.white.withValues(alpha: 0.16)
                                              : const Color(0xFFF1F5F9),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Icon(
                                          isAll
                                              ? Icons.grid_view_rounded
                                              : Icons.restaurant_menu_rounded,
                                          size: 18,
                                          color: isAll
                                              ? Colors.white
                                              : const Color(0xFF334155),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          sec,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                            color: isAll
                                                ? Colors.white
                                                : const Color(0xFF0F172A),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // VIEW 1: TABLE VIEW (DARK HEADER + CLEAN WHITE BODY)
  // ==========================================
  Widget _buildTableView(List allOrders) {
    final List kotCards = [];

    for (final order in allOrders) {
      final items = List.from(order['items_detail'] ?? []);
      final String tableName = (order['order_type'] ?? 'Table').toString();
      final List matchingItems = [];

      for (int i = 0; i < items.length; i++) {
        final item = Map.from(items[i] as Map);
        final st = (item['status'] ?? 'PENDING').toString();
        final kName = (item['kitchen_name'] ?? 'General').toString();
        final iName = (item['item_name'] ?? '').toString();

        if (st != 'PENDING' && st != 'PREPARING' && st != 'READY') continue;
        if (!_matchesSection(kName)) continue;
        if (!_matchesSearch(iName, tableName)) continue;

        matchingItems.add({'idx': i, 'item': item});
      }

      if (matchingItems.isNotEmpty) {
        kotCards.add({
          'order': order,
          'allItems': items,
          'matchingItems': matchingItems,
        });
      }
    }

    if (kotCards.isEmpty) {
      return const Center(
        child: Text(
          'No active orders right now',
          style: TextStyle(
            color: Color(0xFF94A3B8),
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final double w = constraints.maxWidth;
        final double cardWidth = w > 1250
            ? (w - 80) / 4
            : (w > 880 ? (w - 64) / 3 : (w > 560 ? (w - 48) / 2 : w - 32));

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 16,
            runSpacing: 16,
            children: kotCards.map((rawCard) {
              final card = rawCard as Map;
              final order = card['order'] as Map;
              final allItems = card['allItems'] as List;
              final matchingItems = card['matchingItems'] as List;

              final int orderId = order['id'] as int;
              final String tableName = (order['order_type'] ?? 'Table')
                  .toString();
              final String staff = (order['staff_name'] ?? 'Staff').toString();
              final String orderStatus = (order['status'] ?? 'PENDING')
                  .toString();
              final String orderTime =
                  matchingItems.first['item']['added_at']?.toString() ??
                  order['created_at']?.toString() ??
                  '';

              return Container(
                width: cardWidth,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Dark Navy Header (Exact Screenshot Match)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: const BoxDecoration(
                        color: Color(0xFF1E293B),
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(14),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tableName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                                Text(
                                  'By: $staff • #$orderId',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.65),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuButton<String>(
                            padding: EdgeInsets.zero,
                            icon: const Icon(Icons.more_vert_rounded, color: Colors.white70, size: 18),
                            onSelected: (val) {
                              if (val == 'cancel_item') {
                                _showCancelItemSelectorDialog(
                                  order: order,
                                  allItems: allItems,
                                );
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem<String>(
                                value: 'cancel_item',
                                child: Text('Cancel Item'),
                              ),
                            ],
                          ),
                          const SizedBox.shrink(),
                        ],
                      ),
                    ),

                    // Items List
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: List.generate(matchingItems.length, (i) {
                          final entry = matchingItems[i] as Map;
                          final int idx = entry['idx'] as int;
                          final item = entry['item'] as Map;
                          final String st = (item['status'] ?? 'PENDING')
                              .toString();
                          final bool isParcel = item['is_parcel'] == true;
                          final String note = (item['note'] ?? '').toString();
                          final String kName = (item['kitchen_name'] ?? '')
                              .toString();
                          final String rawAddedAt = (item['added_at'] ?? '')
                              .toString()
                              .trim();
                          final String itemTimeIso = rawAddedAt.isNotEmpty
                              ? rawAddedAt
                              : orderTime;

                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (i > 0) ...[
                                const SizedBox(height: 12),
                                const Divider(
                                  height: 1,
                                  color: Color(0xFFF1F5F9),
                                ),
                                const SizedBox(height: 12),
                              ],
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${item['qty']}x',
                                    style: const TextStyle(
                                      color: Color(0xFF4318FF),
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          kName.isNotEmpty
                                              ? '${item['item_name']} • $kName'
                                              : item['item_name'].toString(),
                                          style: const TextStyle(
                                            color: Color(0xFF1E293B),
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                            height: 1.3,
                                          ),
                                        ),
                                        if (isParcel)
                                          Container(
                                            margin: const EdgeInsets.only(
                                              top: 5,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF59E0B),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: const Text(
                                              'PACK PARCEL',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                          ),
                                        if (note.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 4,
                                            ),
                                            child: Text(
                                              'Note: $note',
                                              style: const TextStyle(
                                                color: Colors.redAccent,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _LiveItemTimer(
                                    startTimeIso: itemTimeIso,
                                    status: st,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              _buildFullWidthActionButton(
                                orderId: orderId,
                                allItems: allItems,
                                itemIdx: idx,
                                status: st,
                                orderStatus: orderStatus,
                              ),
                            ],
                          );
                        }),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }

  // ==========================================
  // VIEW 2: BATCH MODE
  // ==========================================
  Widget _buildBatchView(List allOrders) {
    final Map grouped = {};

    for (final order in allOrders) {
      final items = List.from(order['items_detail'] ?? []);
      final int orderId = order['id'] as int;
      final String tableName = (order['order_type'] ?? 'Table').toString();
      final String orderStatus = (order['status'] ?? 'PENDING').toString();

      for (int i = 0; i < items.length; i++) {
        final item = Map.from(items[i] as Map);
        final st = (item['status'] ?? 'PENDING').toString();
        final kName = (item['kitchen_name'] ?? 'General').toString();
        final name = item['item_name'].toString();

        if (st != 'PENDING' && st != 'PREPARING' && st != 'READY') continue;
        if (!_matchesSection(kName)) continue;
        if (!_matchesSearch(name, tableName)) continue;

        grouped.putIfAbsent(name, () => []).add({
          'orderId': orderId,
          'tableName': tableName,
          'orderStatus': orderStatus,
          'allItems': items,
          'idx': i,
          'item': item,
        });
      }
    }

    if (grouped.isEmpty) {
      return const Center(
        child: Text(
          'No active items to batch',
          style: TextStyle(
            color: Color(0xFF94A3B8),
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }

    final entries = grouped.entries.toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: entries.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final itemName = entries[index].key.toString();
            final list = entries[index].value as List;

            int totalQty = 0;
            for (final e in list) {
              totalQty += int.tryParse(e['item']['qty'].toString()) ?? 1;
            }

            return Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: const BoxDecoration(
                      color: Color(0xFF1E293B),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(14),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF4318FF),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${totalQty}x',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            itemName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        Text(
                          '${list.length} order(s)',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.7),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      children: list.map((e) {
                        final item = e['item'] as Map;
                        final String st = (item['status'] ?? 'PENDING')
                            .toString();
                        final String note = (item['note'] ?? '').toString();
                        final bool isParcel = item['is_parcel'] == true;

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${e['tableName']}  •  ${item['qty']}x${isParcel ? " (PARCEL)" : ""}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                        color: Color(0xFF1E293B),
                                      ),
                                    ),
                                    if (note.isNotEmpty)
                                      Text(
                                        'Note: $note',
                                        style: const TextStyle(
                                          color: Colors.redAccent,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              SizedBox(
                                width: 120,
                                child: _buildFullWidthActionButton(
                                  orderId: e['orderId'] as int,
                                  allItems: e['allItems'] as List,
                                  itemIdx: e['idx'] as int,
                                  status: st,
                                  orderStatus: e['orderStatus'] as String,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  // ==========================================
  // VIEW 3: ORDER HISTORY (UNSETTLED SERVED + REMAKE)
  // ==========================================
  Widget _buildHistoryView(List allOrders) {
    final List historyCards = [];

    for (final order in allOrders) {
      final items = List.from(order['items_detail'] ?? []);
      final String tableName = (order['order_type'] ?? 'Table').toString();
      final List servedItems = [];

      for (int i = 0; i < items.length; i++) {
        final item = Map.from(items[i] as Map);
        final st = (item['status'] ?? '').toString();
        final kName = (item['kitchen_name'] ?? 'General').toString();
        final iName = (item['item_name'] ?? '').toString();

        if (st != 'SERVED') continue;
        if (!_matchesSection(kName)) continue;
        if (!_matchesSearch(iName, tableName)) continue;

        servedItems.add({'idx': i, 'item': item});
      }

      if (servedItems.isNotEmpty) {
        historyCards.add({
          'order': order,
          'allItems': items,
          'servedItems': servedItems,
        });
      }
    }

    if (historyCards.isEmpty) {
      return const Center(
        child: Text(
          'No served items in active history',
          style: TextStyle(
            color: Color(0xFF94A3B8),
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: historyCards.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final card = historyCards[index] as Map;
            final order = card['order'] as Map;
            final allItems = card['allItems'] as List;
            final servedItems = card['servedItems'] as List;

            final int orderId = order['id'] as int;
            final String tableName = (order['order_type'] ?? 'Table').toString();
            final String staff = (order['staff_name'] ?? 'Staff').toString();
            final String orderStatus = (order['status'] ?? 'SERVED').toString();
            final String orderTime = order['created_at']?.toString() ?? '';

            return Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: const BoxDecoration(
                      color: Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(16),
                      ),
                      border: Border(
                        bottom: BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF4318FF).withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                tableName,
                                style: const TextStyle(
                                  color: Color(0xFF4318FF),
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '#$orderId',
                              style: const TextStyle(
                                color: Color(0xFF0F172A),
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Text(
                            '$staff • ${formatToAMPM(orderTime)}',
                            style: const TextStyle(
                              color: Color(0xFF475569),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: servedItems.map<Widget>((entry) {
                        final int idx = entry['idx'] as int;
                        final item = entry['item'] as Map;
                        final String note = (item['note'] ?? '').toString().trim();
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFAFBFD),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFF1F5F9)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF05CD99).withValues(alpha: 0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.check_rounded,
                                  color: Color(0xFF059669),
                                  size: 15,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${item['qty']}x ${item['item_name']}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14.5,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                    if (note.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text(
                                          'Note: $note',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFFD97706),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                onPressed: () => _updateItemStatus(
                                  orderId: orderId,
                                  items: allItems,
                                  itemIdx: idx,
                                  nextStatus: 'PENDING',
                                  orderStatus: orderStatus,
                                  toastMsg:
                                      '${item['item_name']} sent back for Remake',
                                ),
                                icon: const Icon(
                                  Icons.replay_rounded,
                                  size: 15,
                                ),
                                label: const Text(
                                  'REMAKE',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11.5,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFFEA580C),
                                  backgroundColor: const Color(0xFFFFF7ED),
                                  side: const BorderSide(
                                    color: Color(0xFFFED7AA),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 8,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildFullWidthActionButton({
    required int orderId,
    required List allItems,
    required int itemIdx,
    required String status,
    required String orderStatus,
  }) {
    final String nextStatus = status == 'PENDING'
        ? 'PREPARING'
        : (status == 'PREPARING' ? 'READY' : 'SERVED');
    final String label = status == 'PENDING'
        ? 'ACCEPT'
        : (status == 'PREPARING' ? 'READY' : 'SERVED');
    final IconData icon = status == 'PENDING'
        ? Icons.play_arrow_rounded
        : (status == 'PREPARING'
            ? Icons.check_circle_outline_rounded
            : Icons.done_all_rounded);
    final Color bgColor = status == 'PENDING'
        ? const Color(0xFFF59E0B)
        : (status == 'PREPARING'
            ? const Color(0xFF05CD99)
            : const Color(0xFF4318FF));

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: status == 'SERVED'
            ? null
            : () => _updateItemStatus(
                  orderId: orderId,
                  items: allItems,
                  itemIdx: itemIdx,
                  nextStatus: nextStatus,
                  orderStatus: orderStatus,
                ),
        icon: Icon(icon, size: 16, color: Colors.white),
        label: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 12,
            letterSpacing: 0.4,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: bgColor,
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFFE2E8F0),
          disabledForegroundColor: const Color(0xFF64748B),
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    );
  }



  Timer? _kdsSoundTimer;
  bool _kdsSoundActive = false;
  final AudioPlayer _kdsAudioPlayer = AudioPlayer();
  final AudioPlayer _newOrderAudioPlayer = AudioPlayer();
  bool _kdsPopupOpen = false;
  bool _kdsShowNotifications = false;
  bool _kdsPanelOpen = false;
  final List<Map<String, dynamic>> _kdsPopupQueue = [];
  final List<Map<String, dynamic>> _kdsSideOrders = [];
  final List<String> _kdsNotifications = [];
  final Set<String> _kdsSeenKeys = {};

  Future<void> _startKdsAlarmLoop() async {
    if (_kdsSoundActive) return;
    _kdsSoundActive = true;
    _kdsSoundTimer?.cancel();
    _kdsSoundTimer = null;
    try {
      await _newOrderAudioPlayer.stop();
      await _newOrderAudioPlayer.setPlaybackRate(1.0);
    } catch (_) {}
    try {
      await _kdsAudioPlayer.stop();
      await _kdsAudioPlayer.setPlaybackRate(2.0);
      await _kdsAudioPlayer.setReleaseMode(ReleaseMode.loop);
      await _kdsAudioPlayer.play(AssetSource('new_order.mp3'));
      _kdsSoundTimer = Timer.periodic(const Duration(milliseconds: 900), (_) async {
        if (!_kdsSoundActive) return;
        try {
          await _kdsAudioPlayer.setPlaybackRate(2.0);
          if (_newOrderAudioPlayer.state != PlayerState.playing) {
            await _kdsAudioPlayer.seek(Duration.zero);
            await _kdsAudioPlayer.resume();
          }
        } catch (_) {}
      });
    } catch (_) {
      SystemSound.play(SystemSoundType.alert);
    }
    HapticFeedback.heavyImpact();
  }

  Future<void> _playKdsSoundAsset(String assetFile) async {
    try {
      await _kdsAudioPlayer.stop();
      await _kdsAudioPlayer.setReleaseMode(ReleaseMode.stop);
      await _kdsAudioPlayer.play(AssetSource(assetFile));
    } catch (_) {
      SystemSound.play(SystemSoundType.alert);
    }
    HapticFeedback.heavyImpact();
  }

  Future<void> _playKdsBeep() async {
    try {
      await _kdsAudioPlayer.stop();
      await _kdsAudioPlayer.setReleaseMode(ReleaseMode.stop);
      await _kdsAudioPlayer.play(AssetSource('new_order.mp3'));
    } catch (_) {
      SystemSound.play(SystemSoundType.alert);
    }
    HapticFeedback.heavyImpact();
  }

  Future<void> _stopKdsAlarmLoop() async {
    _kdsSoundTimer?.cancel();
    _kdsSoundTimer = null;
    _kdsSoundActive = false;
    try {
      await _kdsAudioPlayer.stop();
    } catch (_) {}
  }

  void _logKdsNotification(String message) {
    final now = TimeOfDay.now().format(context);
    _kdsNotifications.insert(0, '$now • $message');
    if (_kdsNotifications.length > 50) {
      _kdsNotifications.removeLast();
    }
  }

  final Map<String, String> _kdsOrderItemSignatures = {};
  final Map<String, String> _kdsOrderTableNames = {};
  final Map<String, Map<String, dynamic>> _kdsAlertOrdersById = {};
  final Map<String, List<Map<String, dynamic>>> _kdsPrevItemsByOrder = {};

  String _itemsSignature(List items) {
    final parts = <String>[];
    for (final raw in items) {
      if (raw is! Map) continue;
      final name = (raw['item_name'] ?? '').toString().trim();
      final qty = (raw['qty'] ?? 1).toString().trim();
      final status = (raw['status'] ?? '').toString().trim();
      final note = (raw['note'] ?? '').toString().trim();
      parts.add('$name|$qty|$status|$note');
    }
    return parts.join(';;');
  }

  void _openOrderPopupManually(Map<String, dynamic> order, {bool loopSound = false}) {
    setState(() {
        _kdsShowNotifications = false;
    });
    _kdsPopupQueue.insert(0, order);
    if (loopSound) {
      _presentNextOrderPopup();
    } else {
      _playKdsBeep();
      _presentNextOrderPopup(forceSingleBeep: true);
    }
  }

  String _orderContentSignature(Map<String, dynamic> order, List items) {
    final String orderType = (order['order_type'] ?? 'Table').toString().trim();
    final String orderNote = (order['note'] ?? order['notes'] ?? '').toString().trim();
    final parts = <String>['TYPE:$orderType', 'ONOTE:$orderNote'];
    for (final raw in items) {
      if (raw is! Map) continue;
      final name = (raw['item_name'] ?? '').toString().trim();
      final qty = (raw['qty'] ?? 1).toString().trim();
      final note = (raw['note'] ?? '').toString().trim();
      final st = (raw['status'] ?? '').toString().trim().toUpperCase();
      // Kitchen status transitions (PENDING/PREPARING/READY/SERVED) map to ACTIVE so they don't re-trigger popups
      final normalizedStatus = st == 'CANCELLED' ? 'CANCELLED' : 'ACTIVE';
      final parcelFlag = (raw['is_parcel'] == true) ? 'PARCEL:1' : 'PARCEL:0';
      parts.add('$name|$qty|$note|$parcelFlag|$normalizedStatus');
    }
    return parts.join(';;');
  }

  bool _isOwnerGuestOrderData(Map<String, dynamic> order) {
    final amt = order['total_amount'];
    final numAmt = (amt is num) ? amt : num.tryParse(amt?.toString() ?? '');
    final items = List.from(order['items_detail'] ?? const []);
    final hasItems = items.isNotEmpty;
    final itemNotes = items
        .whereType()
        .map((it) => '${it['note'] ?? ''} ${it['notes'] ?? ''} ${it['cancel_reason'] ?? ''}')
        .join(' ');
    final combinedText = [
      order['note'] ?? '',
      order['notes'] ?? '',
      order['payment_mode'] ?? '',
      order['order_type'] ?? '',
      itemNotes,
    ].join(' ').toLowerCase();
    final hasGuestTag = combinedText.contains('guest') ||
        combinedText.contains('complimentary') ||
        combinedText.contains('owner');
    return hasGuestTag || (hasItems && numAmt != null && numAmt == 0);
  }

  Map<String, dynamic> _buildChangeMeta({
    required String prevType,
    required String currType,
    required String prevOrderNote,
    required String currOrderNote,
    required List<Map<String, dynamic>> prevItems,
    required List<Map<String, dynamic>> currItems,
  }) {
    final List<String> details = [];
    bool hasAddon = false;
    bool hasCancel = false;
    bool hasQtyChange = false;
    bool hasNoteChange = false;
    bool hasTypeChange = false;

    if (prevType != currType) {
      hasTypeChange = true;
      details.add('Order Type: $prevType -> $currType');
    }
    if (prevOrderNote != currOrderNote) {
      hasNoteChange = true;
      details.add('Order Note: "${currOrderNote.isEmpty ? 'Cleared' : currOrderNote}"');
    }

    final Map<String, Map<String, dynamic>> prevMap = {};
    for (final it in prevItems) {
      final k = (it['item_name'] ?? '').toString().trim();
      if (k.isNotEmpty) prevMap[k] = it;
    }
    final Map<String, Map<String, dynamic>> currMap = {};
    for (final it in currItems) {
      final k = (it['item_name'] ?? '').toString().trim();
      if (k.isNotEmpty) currMap[k] = it;
    }

    // Check added, qty changed, note changed, cancelled
    for (final entry in currMap.entries) {
      final name = entry.key;
      final curr = entry.value;
      final currQty = (curr['qty'] ?? 1).toString();
      final currNote = (curr['note'] ?? '').toString().trim();
      final currSt = (curr['status'] ?? '').toString().toUpperCase();

      if (!prevMap.containsKey(name)) {
        if (currSt != 'CANCELLED') {
          hasAddon = true;
          details.add('Added: $currQty x $name${currNote.isNotEmpty ? ' ($currNote)' : ''}');
        }
      } else {
        final prev = prevMap[name]!;
        final prevQty = (prev['qty'] ?? 1).toString();
        final prevNote = (prev['note'] ?? '').toString().trim();
        final prevSt = (prev['status'] ?? '').toString().toUpperCase();

        if (prevSt != 'CANCELLED' && currSt == 'CANCELLED') {
          hasCancel = true;
          details.add('Cancelled: $currQty x $name');
        }
        if (prevQty != currQty) {
          hasQtyChange = true;
          details.add('Qty: $name ($prevQty -> $currQty)');
        }
        if (prevNote != currNote) {
          hasNoteChange = true;
          details.add('Note on $name: "${currNote.isEmpty ? 'Removed' : currNote}"');
        }
        final bool prevParcel = prev['is_parcel'] == true;
        final bool currParcel = curr['is_parcel'] == true;
        if (prevParcel != currParcel) {
          hasTypeChange = true;
          details.add(currParcel ? 'Parcel ON: $name' : 'Parcel OFF (Dine-in): $name');
        }
      }
    }

    // Check removed items
    for (final entry in prevMap.entries) {
      if (!currMap.containsKey(entry.key)) {
        hasCancel = true;
        final pq = (entry.value['qty'] ?? 1).toString();
        details.add('Removed: $pq x ${entry.key}');
      }
    }

    String title = 'CHANGES ALERT';
    int colorVal = 0xFFF59E0B; // Amber
    String sound = 'delay.mp3';

    if (hasCancel) {
      title = 'ITEM CANCELLED ALERT';
      colorVal = 0xFFDC2626; // Dark Red
      sound = 'dragon-studio-notification-sound-effect-372475.mp3';
    } else if (hasAddon) {
      title = 'ADDON ORDER ALERT';
      colorVal = 0xFF7C3AED; // Purple
      sound = 'addon.mp3';
    } else if (hasQtyChange) {
      title = 'QTY CHANGED ALERT';
      colorVal = 0xFFEA580C; // Orange
      sound = 'delay.mp3';
    } else if (hasNoteChange) {
      title = 'NOTE UPDATED ALERT';
      colorVal = 0xFF0284C7; // Blue
      sound = 'service.mp3';
    } else if (hasTypeChange) {
      final onlyParcel = details.isNotEmpty && details.every((d) => d.startsWith('Parcel '));
      title = onlyParcel ? 'PARCEL UPDATED ALERT' : 'ORDER PACKED / TYPE CHANGED';
      colorVal = 0xFF0D9488; // Teal
      sound = 'delay.mp3';
    }

    return {
      'title': title,
      'color': colorVal,
      'sound': sound,
      'details': details,
    };
  }

  void _syncIncomingOrders(List allOrders) {
    final Set<String> currentIds = {};
    final List reversedOrders = allOrders.reversed.toList();

    for (final raw in reversedOrders) {
      if (raw is! Map) continue;
      final order = Map<String, dynamic>.from(raw);
      final String idStr = (order['id'] ?? '').toString();
      if (idStr.isEmpty) continue;
      currentIds.add(idStr);

      final String tableStr = (order['order_type'] ?? 'Table').toString();
      final String prevTableStr = _kdsOrderTableNames[idStr] ?? tableStr;
      _kdsOrderTableNames[idStr] = tableStr;

      final List items = List.from(order['items_detail'] ?? []);
      final List<Map<String, dynamic>> typedItems = items
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      final String currentSig = _orderContentSignature(order, items);
      final String? prevSig = _kdsOrderItemSignatures[idStr];

      final bool hasPending = typedItems.any(
        (it) => (it['status'] ?? '').toString().toUpperCase() == 'PENDING',
      );

      if (prevSig == null) {
        _kdsOrderItemSignatures[idStr] = currentSig;
        _kdsPrevItemsByOrder[idStr] = typedItems;
        if (!hasPending) continue;
        final String key = 'new:$idStr:${order['created_at'] ?? ''}';
        if (_kdsSeenKeys.contains(key)) continue;
        _kdsSeenKeys.add(key);

        order['_kds_alert_type'] = 'NEW';
        order['_kds_alert_title'] = 'NEW ORDER ALERT';
        order['_kds_alert_color'] = 0xFFEF4444;
        order['_kds_alert_sound'] = 'new_order.mp3';
        order['_kds_alert_details'] = <String>[];

        _kdsSideOrders.removeWhere((o) => (o['id'] ?? '').toString() == idStr);
        _kdsSideOrders.insert(0, order);
        _kdsPanelOpen = true;
        _kdsPopupQueue.add(order);
      } else if (prevSig != currentSig) {
        final prevItems = _kdsPrevItemsByOrder[idStr] ?? <Map<String, dynamic>>[];
        final prevParts = prevSig.split(';;');
        final prevOrderNote = prevParts.length > 1 ? prevParts[1].replaceFirst('ONOTE:', '') : '';
        final currOrderNote = (order['note'] ?? order['notes'] ?? '').toString().trim();

        final meta = _buildChangeMeta(
          prevType: prevTableStr,
          currType: tableStr,
          prevOrderNote: prevOrderNote,
          currOrderNote: currOrderNote,
          prevItems: prevItems,
          currItems: typedItems,
        );

        _kdsOrderItemSignatures[idStr] = currentSig;
        _kdsPrevItemsByOrder[idStr] = typedItems;

        final String changeKey = 'chg:$idStr:$currentSig';
        if (_kdsSeenKeys.contains(changeKey)) continue;
        _kdsSeenKeys.add(changeKey);

        final List<String> details = List<String>.from(meta['details'] as List);
        final String alertTitle = meta['title'] as String;
        final String soundFile = meta['sound'] as String;

        final bool treatGuestAsNew = _isOwnerGuestOrderData(order) && hasPending;
        order['_kds_alert_type'] = treatGuestAsNew ? 'NEW' : 'CHANGE';
        order['_kds_alert_title'] = treatGuestAsNew ? 'NEW ORDER ALERT' : alertTitle;
        order['_kds_alert_color'] = meta['color'] as int;
        order['_kds_alert_sound'] = soundFile;
        order['_kds_alert_details'] = details;

        final String detailSummary = details.isNotEmpty ? ' • ${details.join(', ')}' : '';
        final msg = '$alertTitle • #$idStr ($tableStr)$detailSummary';
        _kdsNotifications.insert(0, msg);
        if (_kdsNotifications.length > 50) {
          _kdsNotifications.removeLast();
        }
        // Keep in Alerts map (NOT in New Orders list)
        _kdsAlertOrdersById[idStr] = order;
        _kdsPanelOpen = true;
        _kdsShowNotifications = true;

        _kdsPopupQueue.add(order);
      }
    }

    // Detect deleted orders from counter
    final List<String> removedIds = _kdsOrderItemSignatures.keys
        .where((id) => !currentIds.contains(id))
        .toList();
    for (final removedId in removedIds) {
      final oldTable = _kdsOrderTableNames.remove(removedId) ?? 'Table';
      _kdsOrderItemSignatures.remove(removedId);
      _kdsPrevItemsByOrder.remove(removedId);
      final delKey = 'del:$removedId';
      if (_kdsSeenKeys.contains(delKey)) continue;
      _kdsSeenKeys.add(delKey);

      _kdsNotifications.insert(0, 'ORDER DELETED ALERT • #$removedId ($oldTable)');
      if (_kdsNotifications.length > 50) {
        _kdsNotifications.removeLast();
      }
      _kdsSideOrders.removeWhere((o) => (o['id'] ?? '').toString() == removedId);
      _playKdsSoundAsset('dragon-studio-notification-sound-effect-372475.mp3');
    }

    if (_kdsPopupQueue.isNotEmpty && !_kdsPopupOpen && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _presentNextOrderPopup();
      });
    }
  }

  Future<void> _showCancelItemSelectorDialog({
    required Map order,
    required List allItems,
  }) async {
    final String orderIdStr = (order['id'] ?? '').toString();
    final String tableStr = (order['order_type'] ?? 'Table').toString();
    final List items = List.from(allItems);
    if (items.isEmpty) return;

    int selectedIdx = 0;
    for (int i = 0; i < items.length; i++) {
      final st = (items[i] is Map ? (items[i]['status'] ?? '') : '').toString().toUpperCase();
      if (st != 'CANCELLED' && st != 'SERVED') {
        selectedIdx = i;
        break;
      }
    }

    final TextEditingController noteCtrl = TextEditingController();
    final bool? done = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: Text('Cancel Item • $tableStr (#$orderIdStr)'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Kaunsa item cancel karna hai select karein:',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
                ),
                const SizedBox(height: 8),
                ...List.generate(items.length, (i) {
                  final raw = items[i];
                  final m = raw is Map ? raw : <dynamic, dynamic>{};
                  final name = (m['item_name'] ?? 'Item').toString();
                  final qty = (m['qty'] ?? 1).toString();
                  final st = (m['status'] ?? 'PENDING').toString().toUpperCase();
                  final alreadyCancelled = st == 'CANCELLED';
                  final bool isSelected = selectedIdx == i;
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    enabled: !alreadyCancelled,
                    leading: Icon(
                      isSelected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                      size: 20,
                      color: alreadyCancelled
                          ? Colors.grey
                          : (isSelected ? const Color(0xFFEF4444) : const Color(0xFF64748B)),
                    ),
                    onTap: alreadyCancelled
                        ? null
                        : () => setLocalState(() => selectedIdx = i),
                    title: Text(
                      '$qty x $name${alreadyCancelled ? ' (Cancelled)' : ''}',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        decoration: alreadyCancelled ? TextDecoration.lineThrough : null,
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Optional note (kyun cancel kiya)',
                    hintText: 'Optional reason note...',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('CLOSE'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
              ),
              child: const Text('DONE'),
            ),
          ],
        ),
      ),
    );

    final String reason = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (done != true) return;

    final rawItem = items[selectedIdx];
    if (rawItem is! Map) return;
    final String itemName = (rawItem['item_name'] ?? 'Item').toString();
    final String qtyStr = (rawItem['qty'] ?? 1).toString();

    final updatedItem = Map<String, dynamic>.from(rawItem);
    updatedItem['status'] = 'CANCELLED';
    if (reason.isNotEmpty) {
      updatedItem['cancel_reason'] = reason;
    }
    items[selectedIdx] = updatedItem;

    final int? orderIdInt = order['id'] is int
        ? order['id'] as int
        : int.tryParse(orderIdStr);
    if (orderIdInt != null) {
      await _updateItemStatus(
        orderId: orderIdInt,
        items: items,
        itemIdx: selectedIdx,
        nextStatus: 'CANCELLED',
        orderStatus: (order['status'] ?? 'ACTIVE').toString(),
      );
    }

    final String summary = reason.isNotEmpty
        ? 'Cancelled $qtyStr x $itemName (#$orderIdStr, $tableStr) — Reason: $reason'
        : 'Cancelled $qtyStr x $itemName (#$orderIdStr, $tableStr)';

    if (!mounted) return;
    setState(() {
      _kdsOrderItemSignatures[orderIdStr] = _orderContentSignature(Map<String, dynamic>.from(order), items);
      _kdsNotifications.insert(0, 'Change Order Alert: $summary');
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Counter & Waiter Notified: $summary'),
        backgroundColor: const Color(0xFFEF4444),
      ),
    );
  }

  Future<void> _cancelKitchenItem({
    required Map<String, dynamic> order,
    required int itemIdx,
  }) async {
    final List items = List.from(order['items_detail'] ?? []);
    if (itemIdx < 0 || itemIdx >= items.length) return;
    final rawItem = items[itemIdx];
    if (rawItem is! Map) return;

    final String itemName = (rawItem['item_name'] ?? 'Item').toString();
    final String qtyStr = (rawItem['qty'] ?? 1).toString();
    final String orderIdStr = (order['id'] ?? '').toString();
    final String tableStr = (order['order_type'] ?? 'Table').toString();

    final TextEditingController reasonCtrl = TextEditingController();
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Cancel $qtyStr x $itemName?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Optional reason (skip kar ke direct cancel bhi kar sakte hain):',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: reasonCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'e.g. Out of stock / Customer changed mind',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('BACK'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            child: const Text('CANCEL ITEM'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    final String reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();

    final updatedItem = Map<String, dynamic>.from(rawItem);
    updatedItem['status'] = 'CANCELLED';
    if (reason.isNotEmpty) {
      updatedItem['cancel_reason'] = reason;
    }
    items[itemIdx] = updatedItem;

    final int? orderIdInt = order['id'] is int
        ? order['id'] as int
        : int.tryParse(orderIdStr);
    if (orderIdInt != null) {
      await _updateItemStatus(
        orderId: orderIdInt,
        items: items,
        itemIdx: itemIdx,
        nextStatus: 'CANCELLED',
        orderStatus: (order['status'] ?? 'ACTIVE').toString(),
      );
    }

    final String detailText = reason.isNotEmpty
        ? 'Cancelled $qtyStr x $itemName (#$orderIdStr, $tableStr) — Reason: $reason'
        : 'Cancelled $qtyStr x $itemName (#$orderIdStr, $tableStr)';

    if (!mounted) return;
    setState(() {
      _kdsOrderItemSignatures[orderIdStr] = _itemsSignature(items);
      _kdsNotifications.insert(0, 'Counter/Waiter Alert: $detailText');
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Sent to Counter & Waiter: $detailText'),
        backgroundColor: const Color(0xFFEF4444),
      ),
    );
  }

  Future<void> _acceptOrderToMainScreen(Map<String, dynamic> order) async {
    final int orderId = order['id'] as int;
    final List items = List.from(order['items_detail'] ?? []);
    final String orderStatus = (order['status'] ?? 'ACTIVE').toString();

    for (int i = 0; i < items.length; i++) {
      if (items[i] is Map && (items[i]['status'] ?? '').toString() == 'PENDING') {
        await _updateItemStatus(
          orderId: orderId,
          items: items,
          itemIdx: i,
          nextStatus: 'PREPARING',
          orderStatus: orderStatus,
        );
      }
    }

    if (!mounted) return;
    setState(() {
      _kdsSideOrders.removeWhere((o) => (o['id'] ?? '').toString() == orderId.toString());
      _logKdsNotification('Accepted #$orderId to Main Screen');
    });
  }

  Future<void> _presentNextOrderPopup({bool forceSingleBeep = false}) async {
    if (_kdsPopupOpen || _kdsPopupQueue.isEmpty || !mounted) return;
    _kdsPopupOpen = true;
    final order = _kdsPopupQueue.removeAt(0);

    final String alertType = (order['_kds_alert_type'] ?? 'NEW').toString();
    final String alertTitle = (order['_kds_alert_title'] ?? 'NEW ORDER ALERT').toString();
    final int alertColorVal = (order['_kds_alert_color'] is int)
        ? order['_kds_alert_color'] as int
        : 0xFFEF4444;
    final String alertSound = (order['_kds_alert_sound'] ?? 'new_order.mp3').toString();
    final List<String> alertDetails = List<String>.from(order['_kds_alert_details'] ?? const []);

    if (forceSingleBeep || alertType != 'NEW') {
      _playKdsSoundAsset(alertSound);
    } else {
      _startKdsAlarmLoop();
    }
    final String tableName = (order['order_type'] ?? 'Table').toString();
    final String orderId = (order['id'] ?? '').toString();
    final String staff = (order['staff_name'] ?? 'Counter').toString();
    final List items = List.from(order['items_detail'] ?? []);

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: const Color(0xFF0F172A).withValues(alpha: 0.72),
      builder: (ctx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(20),
          child: Container(
            width: 680,
            constraints: const BoxConstraints(maxHeight: 620),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0xFF4318FF), width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 32,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Color(alertColorVal),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        alertTitle,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (_isOwnerGuestOrderData(order)) ...[
                      Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF059669),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'OWNER GUEST (₹0)',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 11,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                    Expanded(
                      child: Text(
                        '$tableName  •  #$orderId',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ),
                    Text(
                      'By: $staff',
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                if (_isOwnerGuestOrderData(order)) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF059669).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF059669).withValues(alpha: 0.45)),
                    ),
                    child: const Text(
                      'OWNER GUEST ORDER (₹0) — Complimentary / No Payment Collection',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF065F46),
                      ),
                    ),
                  ),
                ],
                if (alertDetails.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Color(alertColorVal).withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Color(alertColorVal).withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kya Change Hua:',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: Color(alertColorVal),
                          ),
                        ),
                        const SizedBox(height: 4),
                        ...alertDetails.map(
                          (d) => Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              '• $d',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final rawIt = items[idx];
                      final it = rawIt is Map ? rawIt : <dynamic, dynamic>{};
                      final note = (it['note'] ?? '').toString().trim();
                      final sec = (it['kitchen_name'] ?? '').toString().trim();
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${it['qty'] ?? 1}x  ${it['item_name'] ?? ''}',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                  if (note.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 3),
                                      child: Text(
                                        'Note: $note',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFFD97706),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (sec.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEEF2FF),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  sec,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF4318FF),
                                  ),
                                ),
                              ),
                            const SizedBox(width: 8),
                            IconButton(
                              tooltip: 'Cancel item',
                              onPressed: () => _cancelKitchenItem(
                                order: order,
                                itemIdx: idx,
                              ),
                              icon: const Icon(
                                Icons.cancel_outlined,
                                color: Color(0xFFEF4444),
                                size: 22,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          _stopKdsAlarmLoop();
                          setState(() {
                            if (!_kdsSideOrders.any((o) => (o['id'] ?? '').toString() == orderId)) {
                              _kdsSideOrders.insert(0, order);
                            }
                            _logKdsNotification('Dismissed #$orderId -> kept in Side New Orders');
                          });
                          Navigator.of(ctx).pop();
                        },
                        icon: const Icon(Icons.close_rounded),
                        label: const Text(
                          'DISMISS',
                          style: TextStyle(fontWeight: FontWeight.w900),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          foregroundColor: const Color(0xFF334155),
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          _stopKdsAlarmLoop();
                          Navigator.of(ctx).pop();
                          await _acceptOrderToMainScreen(order);
                        },
                        icon: const Icon(Icons.check_circle_rounded),
                        label: const Text(
                          'ACCEPT TO MAIN SCREEN',
                          style: TextStyle(fontWeight: FontWeight.w900),
                        ),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          backgroundColor: const Color(0xFF05CD99),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

    _kdsPopupOpen = false;
    if (_kdsPopupQueue.isEmpty) {
      _stopKdsAlarmLoop();
    } else if (mounted) {
      _presentNextOrderPopup();
    }
  }

  Widget _buildSideOrdersAndNotificationsPanel() {
    return Container(
      width: 320,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(left: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _kdsShowNotifications = false),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: !_kdsShowNotifications
                            ? const Color(0xFF4318FF)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'New Orders (${_kdsSideOrders.length})',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: !_kdsShowNotifications
                              ? Colors.white
                              : const Color(0xFF475569),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _kdsShowNotifications = true),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _kdsShowNotifications
                            ? const Color(0xFF4318FF)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Alerts (${_kdsNotifications.length})',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _kdsShowNotifications
                              ? Colors.white
                              : const Color(0xFF475569),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _kdsShowNotifications
                ? (_kdsNotifications.isEmpty
                    ? const Center(
                        child: Text(
                          'No notifications yet',
                          style: TextStyle(
                            color: Color(0xFF94A3B8),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: _kdsNotifications.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final noteText = _kdsNotifications[idx];
                          final match = RegExp(r'#(\d+)').firstMatch(noteText);
                          final targetId = match?.group(1);
                          return InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: targetId == null
                                ? null
                                : () {
                                    Map<String, dynamic>? found;
                                    for (final o in _kdsSideOrders) {
                                      if ((o['id'] ?? '').toString() == targetId) {
                                        found = o;
                                        break;
                                      }
                                    }
                                    found ??= _kdsAlertOrdersById[targetId];
                                    if (found != null) {
                                      _openOrderPopupManually(found, loopSound: false);
                                    }
                                  },
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      noteText,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF1E293B),
                                      ),
                                    ),
                                  ),
                                  if (targetId != null)
                                    const Icon(
                                      Icons.open_in_new_rounded,
                                      size: 14,
                                      color: Color(0xFF4318FF),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ))
                : (_kdsSideOrders.isEmpty
                    ? const Center(
                        child: Text(
                          'No new counter orders',
                          style: TextStyle(
                            color: Color(0xFF94A3B8),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: _kdsSideOrders.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final ord = _kdsSideOrders[idx];
                          final tName = (ord['order_type'] ?? 'Table').toString();
                          final oId = (ord['id'] ?? '').toString();
                          final items = List.from(ord['items_detail'] ?? []);
                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFAFBFD),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      '$tName • #$oId',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 13.5,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                    Text(
                                      '${items.length} items',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                ...items.take(3).map((it) {
                                  final m = it is Map ? it : {};
                                  return Text(
                                    '• ${m['qty'] ?? 1}x ${m['item_name'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF334155),
                                    ),
                                  );
                                }),
                                const SizedBox(height: 10),
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton.icon(
                                    onPressed: () => _acceptOrderToMainScreen(ord),
                                    icon: const Icon(Icons.check_rounded, size: 15),
                                    label: const Text(
                                      'ACCEPT TO SCREEN',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF05CD99),
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(vertical: 8),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(9),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      )),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingPrefs) {
      return const Scaffold(
        backgroundColor: Color(0xFFF8FAFC),
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_selectedSection == null) {
      return _buildSectionPicker();
    }

    final bool isMobile = MediaQuery.of(context).size.width < 750;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Column(
          children: [
            // Top Bar (Matches Screenshot)
            Container(
              color: Colors.white,
              padding: EdgeInsets.fromLTRB(isMobile ? 10 : 16, 10, isMobile ? 10 : 16, 10),
              child: Column(
                children: [
                  Row(
                    children: [
                      if (widget.isFromCounter)
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: Color(0xFF1E293B),
                          ),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                      if (widget.isFromCounter) const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _selectedSection == 'All'
                                  ? 'Master Kitchen'
                                  : _selectedSection!,
                              style: const TextStyle(
                                color: Color(0xFF1E293B),
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              widget.isFromCounter
                                  ? 'Master 👑'
                                  : 'Chef: $_staffName',
                              style: const TextStyle(
                                color: Color(0xFF64748B),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (widget.isFromCounter)
                        TextButton.icon(
                          onPressed: () =>
                              setState(() => _selectedSection = null),
                          icon: const Icon(
                            Icons.swap_horiz_rounded,
                            size: 16,
                            color: Color(0xFF4318FF),
                          ),
                          label: Text(
                            isMobile ? 'Station' : 'Change Station',
                            style: TextStyle(
                              color: const Color(0xFF4318FF),
                              fontWeight: FontWeight.w700,
                              fontSize: isMobile ? 12 : 13,
                            ),
                          ),
                        ),
                      IconButton(
                        tooltip: 'Order Change Alerts',
                        onPressed: () {
                          showDialog<void>(
                            context: context,
                            builder: (ctx) => StatefulBuilder(
                              builder: (ctx, setDialogState) => AlertDialog(
                                title: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text('Order Change Alerts'),
                                    if (_kdsNotifications.isNotEmpty)
                                      TextButton(
                                        onPressed: () {
                                          setState(() => _kdsNotifications.clear());
                                          setDialogState(() {});
                                        },
                                        child: const Text('Clear All'),
                                      ),
                                  ],
                                ),
                                content: SizedBox(
                                  width: isMobile ? MediaQuery.of(context).size.width * 0.9 : 420,
                                  child: _kdsNotifications.isEmpty
                                      ? const Padding(
                                          padding: EdgeInsets.symmetric(vertical: 20),
                                          child: Text('No edit / change / addon alerts'),
                                        )
                                      : ListView.separated(
                                          shrinkWrap: true,
                                          itemCount: _kdsNotifications.length,
                                          separatorBuilder: (_, _) => const Divider(height: 8),
                                          itemBuilder: (_, idx) {
                                            final txt = _kdsNotifications[idx];
                                            final m = RegExp(r'#(\d+)').firstMatch(txt);
                                            final tid = m?.group(1);
                                            return ListTile(
                                              dense: true,
                                              title: Text(txt, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                                              trailing: tid == null ? null : const Icon(Icons.open_in_new_rounded, size: 16),
                                              onTap: tid == null
                                                  ? null
                                                  : () {
                                                      Navigator.pop(ctx);
                                                      Map<String, dynamic>? found;
                                                      for (final o in _kdsSideOrders) {
                                                        if ((o['id'] ?? '').toString() == tid) {
                                                          found = o;
                                                          break;
                                                        }
                                                      }
                                                      if (found != null) {
                                                        _openOrderPopupManually(found, loopSound: false);
                                                      }
                                                    },
                                            );
                                          },
                                        ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: const Text('CLOSE'),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                        icon: Badge(
                          isLabelVisible: _kdsNotifications.isNotEmpty,
                          label: Text('${_kdsNotifications.length}'),
                          child: const Icon(Icons.notifications_none_rounded, size: 22),
                        ),
                      ),
                      IconButton(
                        tooltip: (isMobile ? _mobilePanelOpen : _kdsPanelOpen)
                            ? 'Hide New Orders Panel'
                            : 'Show New Orders Panel',
                        onPressed: () => setState(() {
                          if (isMobile) {
                            _mobilePanelOpen = !_mobilePanelOpen;
                          } else {
                            _kdsPanelOpen = !_kdsPanelOpen;
                          }
                        }),
                        icon: Icon(
                          (isMobile ? _mobilePanelOpen : _kdsPanelOpen)
                              ? Icons.view_sidebar_rounded
                              : Icons.view_sidebar_outlined,
                          size: 22,
                          color: const Color(0xFF4318FF),
                        ),
                      ),
                      IconButton(
                        onPressed: _logout,
                        icon: const Icon(
                          Icons.logout_rounded,
                          size: 20,
                          color: Colors.redAccent,
                        ),
                        tooltip: 'Logout',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Mode Pills + Search Bar (Responsive for Mobile & Desktop)
                  if (isMobile) ...[
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _buildModePill('TABLE', 'Table'),
                          const SizedBox(width: 6),
                          _buildModePill('BATCH', 'Batch'),
                          const SizedBox(width: 6),
                          _buildModePill('HISTORY', 'History'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 38,
                      child: TextField(
                        controller: _searchController,
                        onChanged: (val) =>
                            setState(() => _searchQuery = val.trim()),
                        style: const TextStyle(fontSize: 13),
                        decoration: InputDecoration(
                          hintText: 'Search food in orders...',
                          hintStyle: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 13,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 18,
                            color: Color(0xFF64748B),
                          ),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                  ),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: const Color(0xFFF1F5F9),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                  ] else
                    Row(
                      children: [
                        _buildModePill('TABLE', 'Table View'),
                        const SizedBox(width: 8),
                        _buildModePill('BATCH', 'Batch Mode'),
                        const SizedBox(width: 8),
                        _buildModePill('HISTORY', 'History'),
                        const SizedBox(width: 14),
                        Expanded(
                          child: SizedBox(
                            height: 40,
                            child: TextField(
                              controller: _searchController,
                              onChanged: (val) =>
                                  setState(() => _searchQuery = val.trim()),
                              style: const TextStyle(fontSize: 13.5),
                              decoration: InputDecoration(
                                hintText: 'Search food in orders...',
                                hintStyle: const TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 13.5,
                                ),
                                prefixIcon: const Icon(
                                  Icons.search_rounded,
                                  size: 18,
                                  color: Color(0xFF64748B),
                                ),
                                suffixIcon: _searchQuery.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(
                                          Icons.close_rounded,
                                          size: 16,
                                        ),
                                        onPressed: () {
                                          _searchController.clear();
                                          setState(() => _searchQuery = '');
                                        },
                                      )
                                    : null,
                                filled: true,
                                fillColor: const Color(0xFFF1F5F9),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0xFFE2E8F0)),

            // Live Orders Content
            Expanded(
              child: StreamBuilder(
                stream: _ordersStream,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final allOrders = (snapshot.data as List?) ?? [];
                  _syncIncomingOrders(allOrders);
                  final Widget activeViewWidget = _activeView == 'BATCH'
                      ? _buildBatchView(allOrders)
                      : (_activeView == 'HISTORY'
                          ? _buildHistoryView(allOrders)
                          : _buildTableView(allOrders));
                  if (isMobile) {
                    return Stack(
                      children: [
                        Positioned.fill(child: activeViewWidget),
                        if (_mobilePanelOpen)
                          Positioned.fill(
                            child: GestureDetector(
                              onTap: () =>
                                  setState(() => _mobilePanelOpen = false),
                              child: Container(color: Colors.black38),
                            ),
                          ),
                        if (_mobilePanelOpen)
                          Positioned(
                            top: 0,
                            bottom: 0,
                            right: 0,
                            width: MediaQuery.of(context).size.width * 0.88,
                            child: Material(
                              elevation: 12,
                              color: Colors.white,
                              child: _buildSideOrdersAndNotificationsPanel(),
                            ),
                          ),
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: activeViewWidget),
                      if (_kdsPanelOpen) _buildSideOrdersAndNotificationsPanel(),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModePill(String key, String label) {
    final bool isSel = _activeView == key;
    return InkWell(
      onTap: () => setState(() => _activeView = key),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: isSel ? const Color(0xFF4318FF) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(10),
          border: isSel ? null : Border.all(color: Colors.grey.shade200),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSel ? Colors.white : const Color(0xFF1E293B),
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

class _LiveItemTimer extends StatefulWidget {
  final String startTimeIso;
  final String status;

  const _LiveItemTimer({
    required this.startTimeIso,
    required this.status,
  });

  @override
  State<_LiveItemTimer> createState() => _LiveItemTimerState();
}

class _LiveItemTimerState extends State<_LiveItemTimer> {
  Timer? _ticker;
  Duration _elapsed = Duration.zero;

  bool get _isStopped =>
      widget.status == 'READY' || widget.status == 'SERVED';

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant _LiveItemTimer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.startTimeIso != widget.startTimeIso ||
        oldWidget.status != widget.status) {
      _syncTimer();
    }
  }

  void _syncTimer() {
    _ticker?.cancel();
    _updateElapsed();
    if (!_isStopped) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) {
          setState(_updateElapsed);
        }
      });
    }
  }

  void _updateElapsed() {
    final start = DateTime.tryParse(widget.startTimeIso)?.toUtc();
    if (start == null) {
      _elapsed = Duration.zero;
      return;
    }
    final diff = DateTime.now().toUtc().difference(start);
    _elapsed = diff.isNegative ? Duration.zero : diff;
  }

  String _formatDuration(Duration d) {
    final hours = d.inHours;
    final mins = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mins:$secs' : '$mins:$secs';
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isStopped) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFECFDF5),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFA7F3D0)),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_rounded, size: 12, color: Color(0xFF059669)),
            SizedBox(width: 4),
            Text(
              'READY',
              style: TextStyle(
                color: Color(0xFF059669),
                fontSize: 10.5,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      );
    }

    final int totalMins = _elapsed.inMinutes;
    final Color fg = totalMins >= 15
        ? const Color(0xFFDC2626)
        : (totalMins >= 10
              ? const Color(0xFFD97706)
              : const Color(0xFF4318FF));
    final Color bg = totalMins >= 15
        ? const Color(0xFFFEE2E2)
        : (totalMins >= 10
              ? const Color(0xFFFEF3C7)
              : const Color(0xFFEEF2FF));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: fg.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.timer_outlined, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            _formatDuration(_elapsed),
            style: TextStyle(
              color: fg,
              fontSize: 11,
              fontWeight: FontWeight.w900,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
