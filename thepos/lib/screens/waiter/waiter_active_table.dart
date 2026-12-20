// File: lib/screens/waiter/waiter_active_table.dart
import 'package:flutter/material.dart';
import '../../utils/helpers.dart';

class WaiterActiveTable extends StatelessWidget {
  final Stream<List<Map<String, dynamic>>> ordersStream;
  final String? selectedSessionId;
  final Function(String sessionId, String tableName) onAddMore;
  final Function(String sessionId, String tableName) onSplitSession;
  final Function(String tableName)? onTransferTable;
  final Function(String tableName) onRequestBill;
  final Function(int orderId, List<dynamic> items, int idx, String nextStatus, int total, String orderStatus)
      onUpdateItemStatus;

  const WaiterActiveTable({
    super.key,
    required this.ordersStream,
    required this.selectedSessionId,
    required this.onAddMore,
    required this.onSplitSession,
    this.onTransferTable,
    required this.onRequestBill,
    required this.onUpdateItemStatus,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: ordersStream,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final allOrders = snapshot.data ?? [];

        // Group active orders strictly by session_id (fallback to order_type)
        final Map<String, List<Map<String, dynamic>>> grouped = {};
        for (final order in allOrders) {
          final String oType = order['order_type']?.toString() ?? 'Table';
          // Waiter screen focuses on Dine-In tables

          final String sId = order['session_id']?.toString() ?? '';
          final String key = sId.isNotEmpty ? sId : oType;
          grouped.putIfAbsent(key, () => []).add(order);
        }

        final entries = grouped.entries.toList();

        if (entries.isEmpty) {
          return const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.receipt_long_outlined,
                  size: 52,
                  color: Color(0xFFCBD5E1),
                ),
                SizedBox(height: 12),
                Text(
                  'Koi active table nahi hai',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF94A3B8),
                  ),
                ),
              ],
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 90),
          itemCount: entries.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final orders = entries[index].value;
            final firstOrder = orders.first;
            final String sessionId = firstOrder['session_id']?.toString() ?? '';
            final String tableName = firstOrder['order_type']?.toString() ?? 'Table';
            final bool isBillRequested =
                orders.any((o) => o['status']?.toString() == 'BILL_REQUESTED');
            final bool isSelected =
                selectedSessionId != null && selectedSessionId == sessionId;

            int totalBill = 0;
            final List<Map<String, dynamic>> activeItems = [];

            for (final order in orders) {
              final items = List<dynamic>.from(order['items_detail'] ?? []);
              for (int i = 0; i < items.length; i++) {
                final item = Map<String, dynamic>.from(items[i] as Map);
                if (item['status'] != 'CANCELLED') {
                  final p = int.tryParse(item['price'].toString()) ?? 0;
                  final q = int.tryParse(item['qty'].toString()) ?? 0;
                  totalBill += p * q;
                  activeItems.add({
                    'orderId': order['id'] as int,
                    'items': items,
                    'idx': i,
                    'item': item,
                    'orderStatus': order['status']?.toString() ?? 'PENDING',
                  });
                }
              }
            }

            if (activeItems.isEmpty) return const SizedBox.shrink();

            return Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isSelected
                      ? const Color(0xFF4318FF)
                      : (isBillRequested
                            ? Colors.orange.shade400
                            : Colors.grey.shade200),
                  width: isSelected || isBillRequested ? 1.8 : 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Row(
                    children: [
                      const Icon(
                        Icons.table_restaurant_rounded,
                        size: 20,
                        color: Color(0xFF4318FF),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tableName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                      ),
                                            if (onTransferTable != null &&
                          !tableName.toLowerCase().startsWith('takeaway') &&
                          !tableName.toLowerCase().startsWith('parcel'))
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: InkWell(
                            onTap: () => onTransferTable!(tableName),
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: const Color(0xFFBFDBFE),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.swap_horiz_rounded,
                                    size: 14,
                                    color: Color(0xFF2563EB),
                                  ),
                                  SizedBox(width: 3),
                                  Text(
                                    'SHIFT',
                                    style: TextStyle(
                                      color: Color(0xFF2563EB),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (isBillRequested)
                        Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade100,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'BILL REQ',
                            style: TextStyle(
                              color: Colors.orange.shade900,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      Text(
                        '₹$totalBill',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF05CD99),
                        ),
                      ),
                    ],
                  ),

                  const Divider(height: 18),

                  // Items Tracking
                  ...activeItems.map((entry) {
                    final item = entry['item'] as Map<String, dynamic>;
                    final String status =
                        item['status']?.toString() ?? 'PENDING';
                    final bool isReady = status == 'READY';
                    final bool isServed = status == 'SERVED';

                    final Color stColor = isServed
                        ? Colors.grey
                        : (isReady
                              ? const Color(0xFF05CD99)
                              : (status == 'PREPARING'
                                    ? Colors.orange
                                    : Colors.blue));

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${item['qty']}x ${item['item_name']}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: isServed
                                        ? Colors.grey
                                        : const Color(0xFF1E293B),
                                    decoration: isServed
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                                if ((item['note']?.toString() ?? '').isNotEmpty)
                                  Text(
                                    '📝 ${item['note']}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFFEF4444),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if ((item['added_at']?.toString() ?? '').isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Text(
                                formatToAMPM(item['added_at'].toString()),
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Colors.grey,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          InkWell(
                            onTap: isServed
                                ? null
                                : () => onUpdateItemStatus(
                                      entry['orderId'] as int,
                                      entry['items'] as List<dynamic>,
                                      entry['idx'] as int,
                                      'SERVED',
                                      totalBill,
                                      entry['orderStatus'] as String,
                                    ),
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: isReady
                                    ? const Color(0xFF05CD99)
                                    : stColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                isReady ? 'SERVE ✓' : status,
                                style: TextStyle(
                                  color: isReady ? Colors.white : stColor,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),

                  const SizedBox(height: 8),

                  // Bottom Quick Actions
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => onAddMore(sessionId, tableName),
                          icon: const Icon(Icons.add, size: 15),
                          label: const Text(
                            'ADD',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 11,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF4318FF),
                            side: const BorderSide(color: Color(0xFF4318FF)),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: sessionId.isEmpty
                              ? null
                              : () => onSplitSession(sessionId, tableName),
                          icon: const Icon(Icons.call_split, size: 15),
                          label: const Text(
                            'SPLIT',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 11,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.orange.shade800,
                            side: BorderSide(color: Colors.orange.shade400),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                      
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}