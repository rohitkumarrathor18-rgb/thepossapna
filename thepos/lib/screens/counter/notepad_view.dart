import 'dart:async';
// File: lib/screens/counter/notepad_view.dart
import 'package:flutter/material.dart';
import '../../utils/helpers.dart';



class NotepadView extends StatelessWidget {
  final bool isSmallScreen;
  final TextEditingController searchController;
  final String searchQuery;
  final Stream ordersStream;
  final List currentActiveOrders;
  final String? highlightedTable;
  final int mobileTabIndex;
  final Function onSearchChanged;
  final Function onTableSelected;
  final Function onAddFood;
  final Function onUpdateKitchenStatus;
  final Function onMobileTabChanged;
  final VoidCallback? onNewOrder;

  const NotepadView({
    super.key,
    required this.isSmallScreen,
    required this.searchController,
    required this.searchQuery,
    required this.ordersStream,
    required this.currentActiveOrders,
    required this.highlightedTable,
    required this.mobileTabIndex,
    required this.onSearchChanged,
    required this.onTableSelected,
    required this.onAddFood,
    required this.onUpdateKitchenStatus,
    required this.onMobileTabChanged,
    this.onNewOrder,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Top Header + New Order Button + Search
        Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
          color: const Color(0xFFF8FAFC),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.receipt_long_rounded,
                    size: 20,
                    color: Color(0xFF475569),
                  ),
                  const SizedBox(width: 8),
                  if (!isSmallScreen)
                    const Text(
                      'Live Orders Overview',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  const Spacer(),
                  if (onNewOrder != null) ...[
                    ElevatedButton.icon(
                      onPressed: onNewOrder,
                      icon: const Icon(
                        Icons.add_rounded,
                        size: 16,
                        color: Colors.white,
                      ),
                      label: Text(
                        isSmallScreen ? 'New' : 'New Order',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF4318FF),
                        elevation: 0,
                        padding: EdgeInsets.symmetric(
                          horizontal: isSmallScreen ? 10 : 14,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  SizedBox(
                    width: isSmallScreen ? 150 : 240,
                    height: 38,
                    child: TextField(
                      controller: searchController,
                      onChanged: (v) => onSearchChanged(v),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search table or item...',
                        hintStyle: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF94A3B8),
                        ),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          size: 18,
                          color: Color(0xFF64748B),
                        ),
                        suffixIcon: searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: Colors.grey,
                                ),
                                onPressed: () {
                                  searchController.clear();
                                  onSearchChanged('');
                                },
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
                ],
              ),
              if (isSmallScreen) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _tabButton(
                        label: 'Dine-in',
                        isSelected: mobileTabIndex == 0,
                        color: const Color(0xFF4318FF),
                        onTap: () => onMobileTabChanged(0),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _tabButton(
                        label: 'Takeaway',
                        isSelected: mobileTabIndex == 1,
                        color: const Color(0xFFEA580C),
                        onTap: () => onMobileTabChanged(1),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _tabButton(
                        label: 'Ready to Bill',
                        isSelected: mobileTabIndex == 2,
                        color: const Color(0xFF05CD99),
                        onTap: () => onMobileTabChanged(2),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),

        // Orders Content
        Expanded(
          child: StreamBuilder(
            stream: ordersStream,
            builder: (context, snapshot) {
              final List allOrders =
                  (snapshot.data as List?) ?? currentActiveOrders;

              final Map grouped = {};
              for (final order in allOrders) {
                final String sId = order['session_id']?.toString() ?? '';
                final String oType = order['order_type']?.toString() ?? 'Table';
                final String key = sId.isNotEmpty ? sId : oType;

                if (searchQuery.isNotEmpty) {
                  final items = (order['items_detail'] as List? ?? []);
                  final bool matchTable = oType.toLowerCase().contains(
                    searchQuery.toLowerCase(),
                  );
                  final bool matchItem = items.any(
                    (i) =>
                        i['status'] != 'CANCELLED' &&
                        i['item_name'].toString().toLowerCase().contains(
                          searchQuery.toLowerCase(),
                        ),
                  );
                  if (!matchTable && !matchItem) continue;
                }

                grouped.putIfAbsent(key, () => []).add(order);
              }

              DateTime latestActivity(List list) {
                DateTime? latest;
                for (final o in list) {
                  final oTime = DateTime.tryParse(
                    (o['created_at'] ?? '').toString(),
                  );
                  if (oTime != null && (latest == null || oTime.isAfter(latest))) {
                    latest = oTime;
                  }
                  final items = (o['items_detail'] as List? ?? []);
                  for (final it in items) {
                    if ((it['status'] ?? 'PENDING').toString() == 'CANCELLED') {
                      continue;
                    }
                    final iTime = DateTime.tryParse(
                      (it['added_at'] ?? '').toString(),
                    );
                    if (iTime != null && (latest == null || iTime.isAfter(latest))) {
                      latest = iTime;
                    }
                  }
                }
                return latest ?? DateTime.fromMillisecondsSinceEpoch(0);
              }

              final List<List> dineIn = [];
              final List<List> takeaway = [];
              final List<List> readyToBill = [];

              for (final entry in grouped.entries) {
                final list = entry.value as List;
                final firstType = list.first['order_type']?.toString() ?? '';

                bool isBillRequested = false;
                bool hasAnyActiveItem = false;
                bool allServed = true;

                for (final o in list) {
                  if ((o['status'] ?? '').toString() == 'BILL_REQUESTED') {
                    isBillRequested = true;
                  }
                  final items = (o['items_detail'] as List? ?? []);
                  for (final it in items) {
                    final st = (it['status'] ?? 'PENDING').toString();
                    if (st != 'CANCELLED') {
                      hasAnyActiveItem = true;
                      if (st != 'SERVED') allServed = false;
                    }
                  }
                }

                if (!hasAnyActiveItem) continue;

                if (isBillRequested || allServed) {
                  readyToBill.add(list);
                } else if (firstType.toLowerCase().startsWith('takeaway')) {
                  takeaway.add(list);
                } else {
                  dineIn.add(list);
                }
              }

              dineIn.sort((a, b) => latestActivity(b).compareTo(latestActivity(a)));
              takeaway.sort((a, b) => latestActivity(b).compareTo(latestActivity(a)));
              readyToBill.sort((a, b) => latestActivity(b).compareTo(latestActivity(a)));

              if (isSmallScreen) {
                final list = mobileTabIndex == 0
                    ? dineIn
                    : (mobileTabIndex == 1 ? takeaway : readyToBill);
                final emptyMsg = mobileTabIndex == 0
                    ? 'No active Dine-in orders'
                    : (mobileTabIndex == 1
                          ? 'No active Takeaway orders'
                          : 'No tables ready to bill');
                return _buildOrderList(
                  list,
                  emptyMsg,
                  isReadyCol: mobileTabIndex == 2,
                );
              }

              // Desktop / Tablet: 3 Columns
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _columnHeader(
                          Icons.restaurant_rounded,
                          'Dine-in Tables',
                          dineIn.length,
                          const Color(0xFF4318FF),
                        ),
                        Expanded(
                          child: _buildOrderList(
                            dineIn,
                            'No active Dine-in orders',
                          ),
                        ),
                      ],
                    ),
                  ),
                  VerticalDivider(width: 1, color: Colors.grey.shade200),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _columnHeader(
                          Icons.takeout_dining_rounded,
                          'Takeaways & Parcels',
                          takeaway.length,
                          const Color(0xFFEA580C),
                        ),
                        Expanded(
                          child: _buildOrderList(
                            takeaway,
                            'No active Takeaway orders',
                          ),
                        ),
                      ],
                    ),
                  ),
                  VerticalDivider(width: 1, color: Colors.grey.shade200),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _columnHeader(
                          Icons.receipt_rounded,
                          'Ready to Bill',
                          readyToBill.length,
                          const Color(0xFF05CD99),
                        ),
                        Expanded(
                          child: _buildOrderList(
                            readyToBill,
                            'No tables ready to bill',
                            isReadyCol: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _tabButton({
    required String label,
    required bool isSelected,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? color : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: isSelected ? color : Colors.grey.shade200),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : const Color(0xFF64748B),
            fontWeight: FontWeight.w800,
            fontSize: 11.5,
          ),
        ),
      ),
    );
  }

  Widget _columnHeader(IconData icon, String title, int count, Color color) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Row(
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrderList(
    List orderGroups,
    String emptyMsg, {
    bool isReadyCol = false,
  }) {
    if (orderGroups.isEmpty) {
      return Center(
        child: Text(
          emptyMsg,
          style: const TextStyle(
            color: Color(0xFF94A3B8),
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
      itemCount: orderGroups.length,
      itemBuilder: (context, index) {
        final orders = orderGroups[index] as List;
        final firstOrder = orders.first as Map;
        final String sessionId = firstOrder['session_id']?.toString() ?? '';
        final String tableName = firstOrder['order_type']?.toString() ?? '';
        final bool isHighlighted = highlightedTable == tableName;
        final bool isTakeaway = tableName.toLowerCase().startsWith('takeaway');

        int totalBill = 0;
        DateTime? latestPendingAt;

        for (final order in orders) {
          final orderCreated = DateTime.tryParse(
            (order['created_at'] ?? '').toString(),
          );
          final rawItems = (order['items_detail'] as List? ?? []);
          for (final item in rawItems) {
            final st = (item['status'] ?? 'PENDING').toString();
            if (st != 'CANCELLED') {
              if (st == 'PENDING') {
                final itemTime =
                    DateTime.tryParse((item['added_at'] ?? '').toString()) ??
                    orderCreated;
                if (itemTime != null &&
                    (latestPendingAt == null ||
                        itemTime.isAfter(latestPendingAt))) {
                  latestPendingAt = itemTime;
                }
              }
              final p = int.tryParse(item['price'].toString()) ?? 0;
              final q = int.tryParse(item['qty'].toString()) ?? 0;
              totalBill += p * q;
            }
          }
        }
        final bool hasNewItem =
            latestPendingAt != null &&
            DateTime.now()
                    .toUtc()
                    .difference(latestPendingAt.toUtc())
                    .inSeconds <
                120;

        final Color borderColor = isHighlighted
            ? const Color(0xFF4318FF)
            : (isReadyCol
                  ? const Color(0xFFA7F3D0)
                  : (isTakeaway
                        ? const Color(0xFFFED7AA)
                        : const Color(0xFFDBEAFE)));

        final Color headerBg = isReadyCol
            ? const Color(0xFFECFDF5)
            : (isTakeaway ? const Color(0xFFFFF7ED) : const Color(0xFFF0F4FF));

        return GestureDetector(
          onTap: () => onTableSelected(sessionId, tableName),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: borderColor,
                width: isHighlighted ? 2 : 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Table Header
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: headerBg,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(13),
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
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                color: isReadyCol
                                    ? const Color(0xFF065F46)
                                    : (isTakeaway
                                          ? const Color(0xFF9A3412)
                                          : const Color(0xFF0F172A)),
                              ),
                            ),
                            Text(
                              'Total: ₹$totalBill • ${orders.length} KOT(s)',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (hasNewItem)
                        _AutoExpiringNewBadge(latestTime: latestPendingAt),
                      InkWell(
                        onTap: () => onAddFood(sessionId, tableName),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF4318FF),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Text(
                            '+ Add',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Per-KOT Breakdown (Shows WHO ordered WHAT and WHEN)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  child: Column(
                    children: List.generate(orders.length, (oIdx) {
                      final order = orders[oIdx] as Map;
                      final int orderId = order['id'] as int;
                      final String staff = (order['staff_name'] ?? 'Staff')
                          .toString();
                      final String timeStr = (order['created_at'] ?? '')
                          .toString();
                      final String orderStatus = (order['status'] ?? 'PENDING')
                          .toString();
                      final List rawItems = List.from(
                        order['items_detail'] ?? [],
                      );

                      final List validIndices = [];
                      for (int i = 0; i < rawItems.length; i++) {
                        if ((rawItems[i]['status'] ?? 'PENDING').toString() !=
                            'CANCELLED') {
                          validIndices.add(i);
                        }
                      }
                      if (validIndices.isEmpty) return const SizedBox.shrink();

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (oIdx > 0)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Divider(
                                height: 1,
                                color: Color(0xFFF1F5F9),
                              ),
                            ),
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(child: Text(
                                  'KOT #$orderId • By: ${_cleanOrderBy(staff)}',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF475569),
                                  ), maxLines: 1, overflow: TextOverflow.ellipsis)), const SizedBox(width: 8),
                                Text(
                                  formatToAMPM(timeStr),
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ...validIndices.map((idx) {
                            final item = rawItems[idx] as Map;
                            final String status = (item['status'] ?? 'PENDING')
                                .toString();
                            final bool isParcel = item['is_parcel'] == true;
                            final String note = (item['note'] ?? '').toString();

                            late String btnLabel;
                            late String nextStatus;
                            late Color btnColor;
                            late IconData btnIcon;

                            if (status == 'PENDING') {
                              btnLabel = 'Accept';
                              nextStatus = 'PREPARING';
                              btnColor = const Color(0xFFF59E0B);
                              btnIcon = Icons.play_arrow_rounded;
                            } else if (status == 'PREPARING') {
                              btnLabel = 'Ready';
                              nextStatus = 'READY';
                              btnColor = const Color(0xFF05CD99);
                              btnIcon = Icons.check_rounded;
                            } else if (status == 'READY') {
                              btnLabel = 'Serve';
                              nextStatus = 'SERVED';
                              btnColor = const Color(0xFF4318FF);
                              btnIcon = Icons.done_all_rounded;
                            } else {
                              btnLabel = 'Served';
                              nextStatus = 'SERVED';
                              btnColor = const Color(0xFF94A3B8);
                              btnIcon = Icons.check_circle_outline_rounded;
                            }

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 7),
                              child: Row(
                                children: [
                                  Text(
                                    '${item['qty']}x',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5,
                                      color: status == 'SERVED'
                                          ? const Color(0xFF94A3B8)
                                          : const Color(0xFF0F172A),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          spacing: 5,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              item['item_name'].toString(),
                                              style: TextStyle(
                                                fontWeight: FontWeight.w900,
                                                fontSize: 15.0, color: const Color(0xFF0F172A),
                                              ),
                                            ),
                                            if (isParcel)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 4,
                                                      vertical: 1,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: const Color(
                                                    0xFFF59E0B,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                                child: const Text(
                                                  'PACK',
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 8.5,
                                                    fontWeight: FontWeight.w900,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        if (note.isNotEmpty)
                                          Text(
                                            'Note: $note',
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              color: Color(0xFFEF4444),
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  InkWell(
                                    onTap: status == 'SERVED'
                                        ? null
                                        : () => onUpdateKitchenStatus(
                                            orderId,
                                            rawItems,
                                            idx,
                                            nextStatus,
                                            totalBill,
                                            orderStatus,
                                          ),
                                    borderRadius: BorderRadius.circular(7),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: status == 'SERVED'
                                            ? const Color(0xFFF8FAFC)
                                            : btnColor,
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            btnIcon,
                                            size: 12,
                                            color: status == 'SERVED'
                                                ? const Color(0xFF64748B)
                                                : Colors.white,
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            btnLabel,
                                            style: TextStyle(
                                              color: status == 'SERVED'
                                                  ? const Color(0xFF64748B)
                                                  : Colors.white,
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      );
                    }),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AutoExpiringNewBadge extends StatefulWidget {
  final DateTime latestTime;
  const _AutoExpiringNewBadge({required this.latestTime});

  @override
  State<_AutoExpiringNewBadge> createState() => _AutoExpiringNewBadgeState();
}

class _AutoExpiringNewBadgeState extends State<_AutoExpiringNewBadge> {
  Timer? _expireTimer;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    _syncVisibility();
  }

  @override
  void didUpdateWidget(covariant _AutoExpiringNewBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.latestTime != widget.latestTime) {
      _syncVisibility();
    }
  }

  void _syncVisibility() {
    _expireTimer?.cancel();
    final elapsed = DateTime.now()
        .toUtc()
        .difference(widget.latestTime.toUtc());
    const maxAge = Duration(minutes: 2);
    if (elapsed < maxAge) {
      _visible = true;
      final remaining = elapsed.isNegative ? maxAge : (maxAge - elapsed);
      _expireTimer = Timer(remaining, () {
        if (mounted) setState(() => _visible = false);
      });
    } else {
      _visible = false;
    }
  }

  @override
  void dispose() {
    _expireTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFEF4444),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Text(
        'NEW',
        style: TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

String _cleanOrderBy(dynamic value) {
  final s = (value ?? '').toString().trim();
  return s.replaceFirst(RegExp(r'^by\s*:?\s*', caseSensitive: false), '').trim();
}
