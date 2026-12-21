// File: lib/screens/waiter/waiter_cart_bottom_sheet.dart
import 'package:flutter/material.dart';
import '../../utils/helpers.dart';

class WaiterCartBottomSheet extends StatelessWidget {
  final String tableName;
  final List<Map<String, dynamic>> cartList;
  final bool isSending;
  final Function(int index, int newQty) onUpdateQty;
  final Function(int index) onToggleParcel;
  final Function(int index) onEditNote;
  final ValueChanged<int>? onPickAddons;
  final VoidCallback onClearCart;
  final Function(int cartTotal) onSendKOT;

  const WaiterCartBottomSheet({
    super.key,
    required this.tableName,
    required this.cartList,
    required this.isSending,
    required this.onUpdateQty,
    required this.onToggleParcel,
    required this.onEditNote,
    this.onPickAddons,
    required this.onClearCart,
    required this.onSendKOT,
  });

  @override
  Widget build(BuildContext context) {
    int cartTotal = 0;
    int totalItems = 0;
    for (final entry in cartList) {
      final int qty = entry['quantity'] as int;
      final int price = calculateItemPrice(entry['item'], entry['note'] ?? '');
      cartTotal += price * qty;
      totalItems += qty;
    }

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag Handle
          Container(
            margin: const EdgeInsets.only(top: 10, bottom: 6),
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(4),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 12, 12),
            child: Row(
              children: [
                const Icon(Icons.shopping_bag_rounded, color: Color(0xFF4318FF)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$tableName • Order Cart',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      Text(
                        '$totalItems items ready to send',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                if (cartList.isNotEmpty)
                  TextButton(
                    onPressed: onClearCart,
                    child: const Text(
                      'Clear',
                      style: TextStyle(
                        color: Colors.redAccent,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.grey),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // Cart Items List
          if (cartList.isEmpty)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.remove_shopping_cart_outlined,
                    size: 46,
                    color: Colors.grey,
                  ),
                  SizedBox(height: 10),
                  Text(
                    'Cart khali hai',
                    style: TextStyle(
                      color: Colors.grey,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.all(16),
                itemCount: cartList.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, idx) {
                  final entry = cartList[idx];
                  final item = entry['item'] as Map<String, dynamic>;
                  final int qty = entry['quantity'] as int;
                  final bool isParcel = entry['is_parcel'] == true;
                  final String note = (entry['note'] ?? '').toString();
                  final bool isCounter = item['kitchen_name'] == 'Counter';
                  final int unitPrice = calculateItemPrice(item, note);

                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item['item_name'].toString(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                  color: Color(0xFF1E293B),
                                ),
                              ),
                              if (note.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    '📝 $note',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFFEF4444),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  if (onPickAddons != null && (item['allow_addons'] == true || note.contains('(+₹')))
                                    InkWell(
                                      onTap: () => onPickAddons!(idx),
                                      borderRadius: BorderRadius.circular(6),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF3E8FF),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.add_circle_outline,
                                              size: 13,
                                              color: Color(0xFF7C3AED),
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
                                    onTap: () => onEditNote(idx),
                                    borderRadius: BorderRadius.circular(6),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEEF2FF),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.edit_note,
                                            size: 13,
                                            color: Color(0xFF4318FF),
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
                                  if (!isCounter)
                                    InkWell(
                                      onTap: () => onToggleParcel(idx),
                                      borderRadius: BorderRadius.circular(6),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isParcel
                                              ? Colors.orange.shade50
                                              : Colors.grey.shade200,
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              isParcel
                                                  ? Icons.check_box
                                                  : Icons.check_box_outline_blank,
                                              size: 13,
                                              color: isParcel
                                                  ? Colors.orange
                                                  : Colors.grey.shade700,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              'Pack',
                                              style: TextStyle(
                                                color: isParcel
                                                    ? Colors.orange.shade800
                                                    : Colors.grey.shade700,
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
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  icon: const Icon(
                                    Icons.remove_circle_outline,
                                    color: Color(0xFFEF4444),
                                    size: 22,
                                  ),
                                  onPressed: () => onUpdateQty(idx, qty - 1),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  child: Text(
                                    '$qty',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  icon: const Icon(
                                    Icons.add_circle_outline,
                                    color: Color(0xFF05CD99),
                                    size: 22,
                                  ),
                                  onPressed: () => onUpdateQty(idx, qty + 1),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '₹${unitPrice * qty}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 14,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

          // Footer Send Button
          if (cartList.isNotEmpty)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Colors.grey.shade200)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'NEW KOT TOTAL',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        Text(
                          '₹$cartTotal',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 20,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: isSending ? null : () => onSendKOT(cartTotal),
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
                              Icons.send_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                      label: Text(
                        isSending ? 'SENDING...' : 'SEND KOT TO KITCHEN',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                          letterSpacing: 0.6,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF4318FF),
                        minimumSize: const Size(double.infinity, 52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}