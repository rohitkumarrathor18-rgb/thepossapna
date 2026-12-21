// File: lib/screens/counter/right_sidebar.dart
import 'package:flutter/material.dart';

import '../../services/database_service.dart';
import '../../utils/helpers.dart';

class RightSidebar extends StatelessWidget {
  final String? selectedTable;
  final Stream<List<Map<String, dynamic>>> ordersStream;
  final Stream<List<Map<String, dynamic>>> allOrdersStream;
  final String? selectedSessionId;
  final List<Map<String, dynamic>> currentActiveOrders;
  final List<Map<String, dynamic>> cartList;
  final bool isSending;
  final bool isSettling;
  final bool isPaying;
  final Function(String) onTableChanged;
  final Function(String) onTransferTable;
  final VoidCallback onSplitTable;
  final VoidCallback onAddWater;
  final VoidCallback onAddPack;
  final VoidCallback onAddCustom;
  final Function(int) onEditNote;
  final void Function(int)? onPickAddons;
  final Function(int) onEditPrice;
  final Function(int) onToggleParcel;
  final Function(int) onRemoveCartItem;
  final Function(int, int) onUpdateCartQty;
  final VoidCallback onOpenMenu;
  final Function(int) onSendKOT;
  final Function(Map<String, dynamic>) onPrint;
  final Function(int, int, int, int) onPay;
  final Function(int, int, int, int, bool) onSettle;
  final Function(int, List<dynamic>, int, int) onUpdateKitchenQty;
  final Function(int, List<dynamic>, int, int, int) onCancelKitchenItem;
  final VoidCallback onCancelTable;
  final VoidCallback? onDirectBillItem;
  final bool isDirectBillMode;
  final Stream<List<Map<String, dynamic>>> openSessionsStream;
  final Function(String sessionId, String label) onSessionSelected;

  const RightSidebar({
    super.key,
    required this.selectedTable,
    required this.ordersStream,
    required this.allOrdersStream,
    required this.selectedSessionId,
    required this.currentActiveOrders,
    required this.cartList,
    required this.isSending,
    required this.isSettling,
    required this.isPaying,
    required this.onTableChanged,
    required this.onTransferTable,
    required this.onSplitTable,
    required this.onAddWater,
    required this.onAddPack,
    required this.onAddCustom,
    required this.onEditNote,
    this.onPickAddons,
    required this.onEditPrice,
    required this.onToggleParcel,
    required this.onRemoveCartItem,
    required this.onUpdateCartQty,
    required this.onOpenMenu,
    required this.onSendKOT,
    required this.onPrint,
    required this.onPay,
    required this.onSettle,
    required this.onUpdateKitchenQty,
    required this.onCancelKitchenItem,
    required this.onCancelTable,
    this.onDirectBillItem,
    this.isDirectBillMode = false,
    required this.openSessionsStream,
    required this.onSessionSelected,
  });

  @override
  Widget build(BuildContext context) {
    final String? currentTable = selectedTable;
    if (currentTable == null) {
      return Container(
        color: Colors.white,
        child: const Center(
          child: Text(
            "Select a table to start billing",
            style: TextStyle(
              fontSize: 16,
              color: Colors.grey,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
    }

    return StreamBuilder<List<Map<String, dynamic>>>(
      initialData: CDSEngine.instance.cachedActiveOrders ?? currentActiveOrders,
      stream: allOrdersStream,
      builder: (c, snapshot) {
        final allOrders = snapshot.data ?? currentActiveOrders;

        final seenOrderIds = <dynamic>{};
        final sessionOrders = allOrders.where((o) {
          bool matchesSession =
              selectedSessionId != null &&
              o["session_id"]?.toString() == selectedSessionId;
          bool matchesTable = o["order_type"]?.toString() == currentTable;
          if (!(matchesSession || matchesTable)) return false;

          final id = o["id"];
          if (id != null) {
            if (seenOrderIds.contains(id)) return false;
            seenOrderIds.add(id);
          }
          return true;
        }).toList();
        debugPrint('RIGHT_SIDEBAR -> table: $currentTable, sessionId: $selectedSessionId, sessionOrders: ${sessionOrders.length}');

        final Map<String, dynamic>? activeOrderObj = sessionOrders.isNotEmpty
            ? sessionOrders.first
            : null;
        final int activeOrderId = activeOrderObj?["id"] ?? -1;

        final List<Map<String, dynamic>> activeItemsList = [];
        final seenItemKeys = <String>{};
        int grandTotal = 0;
        int paidAmount = 0;
        int payOrderId = -1;

        for (final order in sessionOrders) {
          final orderItems = List<dynamic>.from(order["items_detail"] ?? []);
          int orderTotal = 0;

          for (final rawItem in orderItems) {
            final item = Map<String, dynamic>.from(rawItem as Map);
            if (item["status"] != "CANCELLED") {
              final price = int.tryParse(item["price"].toString()) ?? 0;
              final qty = int.tryParse(item["qty"].toString()) ?? 0;
              orderTotal += price * qty;
            }
          }

          final orderPaid =
              int.tryParse(order["paid_amount"]?.toString() ?? "0") ?? 0;
          final orderDue = (orderTotal - orderPaid).clamp(0, 1 << 30);

          grandTotal += orderTotal;
          paidAmount += orderPaid;

          if (payOrderId == -1 && orderDue > 0 && order["is_paid"] != true) {
            payOrderId = order["id"] as int;
          }

          for (int i = 0; i < orderItems.length; i++) {
            final item = Map<String, dynamic>.from(orderItems[i] as Map);
            final itemKey = "${order['id']}_${item['uid'] ?? i}";
            if (seenItemKeys.contains(itemKey)) continue;
            seenItemKeys.add(itemKey);

            item["_source_order_id"] = order["id"];
            item["_source_index"] = i;
            item["_source_items"] = orderItems;
            item["_source_order_total"] = orderTotal;
            activeItemsList.add(item);
          }
        }

        int dueAmount = (grandTotal - paidAmount).clamp(0, 1 << 30);
        final bool isOrderPaid =
            sessionOrders.isNotEmpty &&
            dueAmount == 0 &&
            sessionOrders.every((o) => o['is_paid'] == true);

        String paymentMode = activeOrderObj?['payment_mode']?.toString() ?? '';
        String paidText = paymentMode.isNotEmpty && paymentMode != 'None'
            ? 'PAID ✅ ($paymentMode)'
            : 'PAID ✅';

        int newCartTotal = 0;
        for (var item in cartList) {
          newCartTotal +=
              (calculateItemPrice(item['item'], item['note'] ?? '') *
              (item['quantity'] as int));
        }

        return Column(
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(bottom: BorderSide(color: Colors.grey.shade100)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(
                              Icons.table_bar,
                              color: Color(0xFF4318FF),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                currentTable,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF1E293B),
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            PopupMenuButton<String>(
                              icon: const Icon(
                                Icons.more_vert,
                                color: Color(0xFF1E293B),
                              ),
                              tooltip: 'Table Options',
                              color: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              onSelected: (value) {
                                if (value == 'transfer') {
                                  onTransferTable(currentTable);
                                } else if (value == 'split') {
                                  onSplitTable();
                                } else if (value == 'direct_bill') {
                                  onDirectBillItem?.call();
                                } else if (value == 'cancel') {
                                  onCancelTable();
                                }
                              },
                              itemBuilder: (context) => [
                                const PopupMenuItem(
                                  value: 'transfer',
                                  child: Row(
                                    children: [
                                      Icon(Icons.multiple_stop, color: Colors.blue, size: 18),
                                      SizedBox(width: 10),
                                      Text(
                                        'Change Table',
                                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                      ),
                                    ],
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: 'split',
                                  child: Row(
                                    children: [
                                      Icon(Icons.call_split, color: Colors.orange, size: 18),
                                      SizedBox(width: 10),
                                      Text(
                                        'Split Table (New Bill)',
                                        style: TextStyle(
                                          color: Colors.orange,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: 'direct_bill',
                                  child: Row(
                                    children: [
                                      Icon(Icons.receipt_long, color: Colors.green, size: 18),
                                      SizedBox(width: 10),
                                      Text(
                                        'Add Direct to Bill (No Kitchen)',
                                        style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 13),
                                      ),
                                    ],
                                  ),
                                ),
                                const PopupMenuDivider(),
                                const PopupMenuItem(
                                  value: 'cancel',
                                  child: Row(
                                    children: [
                                      Icon(Icons.delete_forever, color: Colors.red, size: 18),
                                      SizedBox(width: 10),
                                      Text(
                                        'Cancel Table',
                                        style: TextStyle(
                                          color: Colors.red,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (activeOrderObj != null && isOrderPaid)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            paidText,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ),
                    ],
                  ),
                  StreamBuilder<List<Map<String, dynamic>>>(
                    stream: openSessionsStream,
                    builder: (context, sessSnap) {
                      final allOpen = sessSnap.data ?? [];
                      // Current session ka physical_table_id nikalo
                      final currentSess = allOpen.where(
                        (s) => s['id']?.toString() == selectedSessionId,
                      );
                      final int? physId = currentSess.isNotEmpty
                          ? currentSess.first['physical_table_id'] as int?
                          : null;

                      // Usi physical table ke saare active splits nikalo
                      final tableSplits = physId != null
                          ? allOpen
                              .where((s) => s['physical_table_id'] == physId)
                              .toList()
                          : [];

                      if (tableSplits.isEmpty) return const SizedBox.shrink();

                      return Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              ...tableSplits.map((sess) {
                                final sId = sess['id'].toString();
                                final sLabel = sess['session_label'].toString();
                                final bool isSelected = sId == selectedSessionId;

                                return GestureDetector(
                                  onTap: () => onSessionSelected(sId, sLabel),
                                  child: Container(
                                    margin: const EdgeInsets.only(right: 8),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? const Color(0xFF4318FF)
                                          : Colors.white,
                                      border: Border.all(
                                        color: const Color(0xFF4318FF),
                                      ),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      sLabel,
                                      style: TextStyle(
                                        color: isSelected
                                            ? Colors.white
                                            : const Color(0xFF4318FF),
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                );
                              }),
                              GestureDetector(
                                onTap: onSplitTable,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.orange,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: const Row(
                                    children: [
                                      Icon(
                                        Icons.call_split,
                                        size: 12,
                                        color: Colors.white,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'Split',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(bottom: BorderSide(color: Colors.grey.shade100)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: onAddWater,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          '💧 Water',
                          style: TextStyle(
                            color: Colors.blue,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: InkWell(
                      onTap: onAddPack,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          '📦 Pack ₹10',
                          style: TextStyle(
                            color: Colors.orange,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: InkWell(
                      onTap: onAddCustom,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEEF2FF),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          '➕ Custom',
                          style: TextStyle(
                            color: Color(0xFF4318FF),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Container(
                color: const Color(0xFFF8FAFC),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (activeItemsList.isNotEmpty) ...[
                      const Text(
                        'KITCHEN TRACKING',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF94A3B8),
                          letterSpacing: 1.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...activeItemsList.asMap().entries.map((entry) {
                        Map<String, dynamic> item = entry.value;
                        final int sourceOrderId =
                            item['_source_order_id'] as int;
                        final int sourceIndex = item['_source_index'] as int;
                        final List<dynamic> sourceItems =
                            item['_source_items'] as List<dynamic>;
                        final int sourceOrderTotal =
                            item['_source_order_total'] as int;
                        String status = item['status'] ?? 'PENDING';
                        if (status == 'CANCELLED') return const SizedBox();
                        bool isCounter = item['kitchen_name'] == 'Counter';
                        bool isParcel = item['is_parcel'] == true;
                        String note = item['note'] ?? '';
                        int qty = int.parse(item['qty'].toString());
                        int subT = (int.parse(item['price'].toString()) * qty);

                        String uniqueId = item['uid'] != null
                            ? "#${item['uid'].toString().split('_').first}"
                            : "#$sourceOrderId";
                        String addTime = item['added_at'] ?? '';
                        String displayTime = formatToAMPM(addTime);

                        Color statusColor = status == 'SERVED'
                            ? Colors.grey
                            : (status == 'READY'
                                  ? const Color(0xFF05CD99)
                                  : (status == 'PREPARING'
                                        ? Colors.orange
                                        : Colors.blue));
                        String statusText = status == 'SERVED'
                            ? "✅ Served"
                            : (status == 'READY'
                                  ? "✅ Ready"
                                  : (status == 'PREPARING'
                                        ? "👨‍🍳 Preparing"
                                        : "⏳ Pending"));

                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          "${item['qty']}x  ${item['item_name']}",
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15,
                                            color: Color(0xFF1E293B),
                                          ),
                                        ),
                                        if (isParcel && !isCounter)
                                          Container(
                                            margin: const EdgeInsets.only(
                                              left: 8,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.orange,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: const Text(
                                              '📦 PACK',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 9,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    if (note.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(
                                          "📝 Note: $note",
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFFEF4444),
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.grey.shade200,
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: Text(
                                            uniqueId,
                                            style: const TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.black54,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        const Icon(
                                          Icons.access_time,
                                          size: 12,
                                          color: Colors.grey,
                                        ),
                                        const SizedBox(width: 2),
                                        Text(
                                          displayTime,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.grey,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      statusText,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: statusColor,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        InkWell(
                                          onTap: () {
                                            String currentNote = note;
                                            showDialog(
                                              context: context,
                                              builder: (c) => AlertDialog(
                                                backgroundColor: Colors.white,
                                                title: const Text(
                                                  'Edit Note',
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                                content: TextField(
                                                  autofocus: true,
                                                  controller:
                                                      TextEditingController(
                                                        text: currentNote,
                                                      ),
                                                  onChanged: (v) =>
                                                      currentNote = v,
                                                  decoration: InputDecoration(
                                                    border: OutlineInputBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            12,
                                                          ),
                                                    ),
                                                    filled: true,
                                                    fillColor: const Color(
                                                      0xFFF1F5F9,
                                                    ),
                                                  ),
                                                ),
                                                actions: [
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.pop(c),
                                                    child: const Text('Cancel'),
                                                  ),
                                                  ElevatedButton(
                                                    style:
                                                        ElevatedButton.styleFrom(
                                                          backgroundColor:
                                                              const Color(
                                                                0xFF4318FF,
                                                              ),
                                                          foregroundColor:
                                                              Colors.white,
                                                        ),
                                                    onPressed: () async {
                                                      Navigator.pop(c);
                                                      List<dynamic>
                                                      updatedList = List.from(
                                                        sourceItems,
                                                      );
                                                      updatedList[sourceIndex]['note'] =
                                                          currentNote;
                                                      await CDSEngine
                                                          .instance
                                                          .client
                                                          .from('orders')
                                                          .update({
                                                            'items_detail':
                                                                updatedList,
                                                          })
                                                          .eq(
                                                            'id',
                                                            sourceOrderId,
                                                          );
                                                    },
                                                    child: const Text('Save'),
                                                  ),
                                                ],
                                              ),
                                            );
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFEEF2FF),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: const Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.edit_note,
                                                  color: Color(0xFF4318FF),
                                                  size: 14,
                                                ),
                                                SizedBox(width: 4),
                                                Text(
                                                  'Note',
                                                  style: TextStyle(
                                                    color: Color(0xFF4318FF),
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        InkWell(
                                          onTap: () {
                                            String currentPrice = item['price']
                                                .toString();
                                            int oldPrice =
                                                int.tryParse(currentPrice) ?? 0;
                                            showDialog(
                                              context: context,
                                              builder: (c) => AlertDialog(
                                                backgroundColor: Colors.white,
                                                title: const Text(
                                                  'Edit Price',
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                                content: TextField(
                                                  autofocus: true,
                                                  keyboardType:
                                                      TextInputType.number,
                                                  controller:
                                                      TextEditingController(
                                                        text: currentPrice,
                                                      ),
                                                  onChanged: (v) =>
                                                      currentPrice = v,
                                                  decoration: InputDecoration(
                                                    border: OutlineInputBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            12,
                                                          ),
                                                    ),
                                                    filled: true,
                                                    fillColor: const Color(
                                                      0xFFF1F5F9,
                                                    ),
                                                  ),
                                                ),
                                                actions: [
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.pop(c),
                                                    child: const Text('Cancel'),
                                                  ),
                                                  ElevatedButton(
                                                    style:
                                                        ElevatedButton.styleFrom(
                                                          backgroundColor:
                                                              Colors.green,
                                                          foregroundColor:
                                                              Colors.white,
                                                        ),
                                                    onPressed: () async {
                                                      Navigator.pop(c);
                                                      int newPrice =
                                                          int.tryParse(
                                                            currentPrice,
                                                          ) ??
                                                          0;
                                                      int diff =
                                                          (newPrice -
                                                              oldPrice) *
                                                          qty;
                                                      List<dynamic>
                                                      updatedList = List.from(
                                                        sourceItems,
                                                      );
                                                      updatedList[sourceIndex]['price'] =
                                                          newPrice;
                                                      await CDSEngine
                                                          .instance
                                                          .client
                                                          .from('orders')
                                                          .update({
                                                            'items_detail':
                                                                updatedList,
                                                            'total_amount':
                                                                sourceOrderTotal +
                                                                diff,
                                                          })
                                                          .eq(
                                                            'id',
                                                            sourceOrderId,
                                                          );
                                                    },
                                                    child: const Text('Save'),
                                                  ),
                                                ],
                                              ),
                                            );
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.green.shade50,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.edit,
                                                  color: Colors.green.shade700,
                                                  size: 12,
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  'Price',
                                                  style: TextStyle(
                                                    color:
                                                        Colors.green.shade700,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        if (!isCounter)
                                          InkWell(
                                            onTap: () async {
                                              List<dynamic> updatedList =
                                                  List.from(sourceItems);
                                              updatedList[sourceIndex]['is_parcel'] =
                                                  !isParcel;
                                              await CDSEngine.instance.client
                                                  .from('orders')
                                                  .update({
                                                    'items_detail': updatedList,
                                                  })
                                                  .eq('id', sourceOrderId);
                                            },
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 6,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: isParcel
                                                    ? Colors.orange.shade50
                                                    : const Color(0xFFF1F5F9),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    isParcel
                                                        ? Icons.check_box
                                                        : Icons
                                                              .check_box_outline_blank,
                                                    size: 14,
                                                    color: isParcel
                                                        ? Colors.orange
                                                        : Colors.grey,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    'Pack',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color: isParcel
                                                          ? Colors.orange
                                                          : Colors.grey,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Row(
                                children: [
                                  InkWell(
                                    onTap: () => onUpdateKitchenQty(
                                      sourceOrderId,
                                      sourceItems,
                                      sourceIndex,
                                      qty - 1,
                                    ),
                                    child: const Icon(
                                      Icons.remove_circle,
                                      color: Color(0xFFEF4444),
                                      size: 24,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    "₹$subT",
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 16,
                                      color: Color(0xFF1E293B),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  InkWell(
                                    onTap: () => onUpdateKitchenQty(
                                      sourceOrderId,
                                      sourceItems,
                                      sourceIndex,
                                      qty + 1,
                                    ),
                                    child: const Icon(
                                      Icons.add_circle,
                                      color: Color(0xFF05CD99),
                                      size: 24,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  InkWell(
                                    onTap: () => onCancelKitchenItem(
                                      sourceOrderId,
                                      sourceItems,
                                      sourceIndex,
                                      subT,
                                      grandTotal,
                                    ),
                                    child: const Icon(
                                      Icons.cancel,
                                      color: Color(0xFFEF4444),
                                      size: 24,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      }),
                      const Divider(height: 32, color: Color(0xFFE2E8F0)),
                    ],

                    if (cartList.isNotEmpty) ...[
                      const Text(
                        'NEW ORDER (UNSENT)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF4318FF),
                          letterSpacing: 1.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...cartList.asMap().entries.map((entry) {
                        int listIdx = entry.key;
                        Map<String, dynamic> v = Map<String, dynamic>.from(
                          entry.value,
                        );
                        final i = v['item'];
                        final q = v['quantity'];
                        bool isParc = v['is_parcel'];
                        String nNote = v['note'] ?? '';
                        bool isCounterItem = i['kitchen_name'] == 'Counter';
                        final p = calculateItemPrice(i, nNote);

                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.02),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      children: [
                                        Text(
                                          i['item_name'].toString(),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 16,
                                            color: Color(0xFF1E293B),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (nNote.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          top: 4.0,
                                        ),
                                        child: Text(
                                          "📝 $nNote",
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFFEF4444),
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    const SizedBox(height: 12),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        if (onPickAddons != null && (i['allow_addons'] == true || nNote.contains('(+₹')))
                                          InkWell(
                                            onTap: () => onPickAddons!(listIdx),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 6,
                                              ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFF3E8FF),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: const Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.add_circle_outline,
                                                    color: Color(0xFF7C3AED),
                                                    size: 14,
                                                  ),
                                                  SizedBox(width: 4),
                                                  Text(
                                                    'Add-on',
                                                    style: TextStyle(
                                                      color: Color(0xFF7C3AED),
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        InkWell(
                                          onTap: () => onEditNote(listIdx),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFEEF2FF),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: const Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.edit_note,
                                                  color: Color(0xFF4318FF),
                                                  size: 14,
                                                ),
                                                SizedBox(width: 4),
                                                Text(
                                                  'Note',
                                                  style: TextStyle(
                                                    color: Color(0xFF4318FF),
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        InkWell(
                                          onTap: () => onEditPrice(listIdx),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.green.shade50,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.edit,
                                                  color: Colors.green.shade700,
                                                  size: 12,
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  'Price',
                                                  style: TextStyle(
                                                    color:
                                                        Colors.green.shade700,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        if (!isCounterItem)
                                          InkWell(
                                            onTap: () =>
                                                onToggleParcel(listIdx),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 6,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: isParc
                                                    ? Colors.orange.shade50
                                                    : const Color(0xFFF1F5F9),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    isParc
                                                        ? Icons.check_box
                                                        : Icons
                                                              .check_box_outline_blank,
                                                    size: 14,
                                                    color: isParc
                                                        ? Colors.orange
                                                        : Colors.grey,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    'Pack',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color: isParc
                                                          ? Colors.orange
                                                          : Colors.grey,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        if (isCounterItem)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.teal.shade50,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: const Text(
                                              '✔️ Counter Item',
                                              style: TextStyle(
                                                fontSize: 10,
                                                color: Colors.teal,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Row(
                                    children: [
                                      IconButton(
                                        icon: const Icon(
                                          Icons.remove_circle_outline,
                                          color: Color(0xFFEF4444),
                                          size: 24,
                                        ),
                                        onPressed: () =>
                                            onUpdateCartQty(listIdx, q - 1),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '$q',
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.add_circle_outline,
                                          color: Color(0xFF05CD99),
                                          size: 24,
                                        ),
                                        onPressed: () =>
                                            onUpdateCartQty(listIdx, q + 1),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '₹${(p * q)}',
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 16,
                                      color: Color(0xFF1E293B),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: ElevatedButton.icon(
                        onPressed: onOpenMenu,
                        icon: const Icon(Icons.restaurant_menu, size: 18),
                        label: const Text('OPEN MENU TO ADD ITEMS'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFEEF2FF),
                          foregroundColor: const Color(0xFF4318FF),
                          minimumSize: const Size(double.infinity, 50),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 20,
                    offset: const Offset(0, -5),
                  ),
                ],
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total Saved Bill',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      Text(
                        '₹$grandTotal',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                    ],
                  ),
                  if (newCartTotal > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'New Cart Items',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF4318FF),
                            ),
                          ),
                          Text(
                            '+₹$newCartTotal',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF4318FF),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (paidAmount > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Already Paid',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Colors.green,
                            ),
                          ),
                          Text(
                            '-₹$paidAmount',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: Colors.green,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Divider(height: 1),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'DUE AMOUNT',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      Text(
                        '₹${dueAmount + newCartTotal}',
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: Colors.red,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  if (cartList.isNotEmpty)
                    ElevatedButton.icon(
                      onPressed: isSending
                          ? null
                          : () => onSendKOT(newCartTotal),
                      icon: isSending
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(
                              Icons.send,
                              color: Colors.white,
                              size: 20,
                            ),
                      label: Text(
                        isDirectBillMode
                            ? 'ADD TO BILL (NO KITCHEN)'
                            : 'ROUTE KOT TO KITCHENS',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                          letterSpacing: 1,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF4318FF),
                        minimumSize: const Size(double.infinity, 55),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    )
                  else if (activeItemsList.isNotEmpty)
                    Row(
                      children: [
                        // 1. PRINT BUTTON
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => onPrint(activeOrderObj!),
                            icon: const Icon(Icons.print, color: Colors.white, size: 14),
                            label: const Text(
                              'PRINT',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1E293B),
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),

                        // 2. PAY BUTTON (Advance / Before Eating Payment)
                        if (dueAmount > 0 && payOrderId > 0) ...[
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: isPaying
                                  ? null
                                  : () => onPay(
                                        payOrderId,
                                        dueAmount,
                                        paidAmount,
                                        grandTotal,
                                      ),
                              icon: isPaying
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.currency_rupee,
                                      color: Colors.white,
                                      size: 14,
                                    ),
                              label: Text(
                                isPaying ? 'WAIT...' : 'PAY',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFF59E0B),
                                padding: const EdgeInsets.symmetric(vertical: 18),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],

                        // 3. SETTLE BUTTON (Pay + Close Table)
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: (isSettling || activeOrderId < 0)
                                ? null
                                : () => onSettle(
                                      activeOrderId,
                                      dueAmount,
                                      paidAmount,
                                      grandTotal,
                                      isOrderPaid,
                                    ),
                            icon: isSettling
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(
                                    Icons.check_circle,
                                    color: Colors.white,
                                    size: 14,
                                  ),
                            label: Text(
                              isSettling ? 'WAIT...' : 'SETTLE',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF05CD99),
                              padding: const EdgeInsets.symmetric(vertical: 18),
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
          ],
        );
      },
    );
  }
}
