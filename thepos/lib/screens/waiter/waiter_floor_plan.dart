// File: lib/screens/waiter/waiter_floor_plan.dart
import 'package:flutter/material.dart';

class WaiterFloorPlan extends StatelessWidget {
  final Stream<List<Map<String, dynamic>>> zonesStream;
  final Stream<List<Map<String, dynamic>>> tablesStream;
  final Stream<List<Map<String, dynamic>>> ordersStream;
  final String? selectedZone;
  final String? activeTableLabel;
  final Function(String) onZoneSelected;
  final Function(int physicalTableId, String tableName) onTableTap;
  final VoidCallback? onNewTakeaway;

  const WaiterFloorPlan({
    super.key,
    required this.zonesStream,
    required this.tablesStream,
    required this.ordersStream,
    required this.selectedZone,
    required this.activeTableLabel,
    required this.onZoneSelected,
    required this.onTableTap,
    this.onNewTakeaway,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ElevatedButton.icon(
                onPressed: onNewTakeaway,
                icon: const Icon(Icons.takeout_dining_rounded, size: 16),
                label: const Text('New Takeaway', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEA580C),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ),
        // Zone Tabs
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: zonesStream,
            builder: (context, zoneSnap) {
              final zones = zoneSnap.data ?? [];
              if (zones.isEmpty) return const SizedBox(height: 36);

              final currentZone =
                  selectedZone ?? zones.first['zone_name'].toString();

              return SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: zones.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final zName = zones[idx]['zone_name'].toString();
                    final bool isSel = zName == currentZone;

                    return GestureDetector(
                      onTap: () => onZoneSelected(zName),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: isSel ? const Color(0xFF4318FF) : Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isSel
                                ? const Color(0xFF4318FF)
                                : Colors.grey.shade300,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          zName,
                          style: TextStyle(
                            color: isSel
                                ? Colors.white
                                : const Color(0xFF475569),
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),

        // Tables Grid
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: zonesStream,
            builder: (context, zoneSnap) {
              final zones = zoneSnap.data ?? [];
              final currentZone =
                  selectedZone ??
                  (zones.isNotEmpty
                      ? zones.first['zone_name'].toString()
                      : null);

              return StreamBuilder<List<Map<String, dynamic>>>(
                stream: tablesStream,
                builder: (context, tableSnap) {
                  if (!tableSnap.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final allTables = tableSnap.data ?? [];
                  final filteredTables = currentZone == null
                      ? allTables
                      : allTables
                            .where(
                              (t) => t['zone_name']?.toString() == currentZone,
                            )
                            .toList();

                  if (filteredTables.isEmpty) {
                    return const Center(
                      child: Text(
                        'No tables in this zone.',
                        style: TextStyle(
                          color: Colors.grey,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    );
                  }

                  return StreamBuilder<List<Map<String, dynamic>>>(
                    stream: ordersStream,
                    builder: (context, orderSnap) {
                      final activeOrders = orderSnap.data ?? [];

                      return GridView.builder(
                        padding: const EdgeInsets.all(16),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                              childAspectRatio: 0.95,
                            ),
                        itemCount: filteredTables.length,
                        itemBuilder: (context, index) {
                          final table = filteredTables[index];
                          final int tableId = table['id'] as int;
                          final String tableName = table['table_name']
                              .toString();

                          final tableOrders = activeOrders.where((o) {
                            final oType = o['order_type']?.toString() ?? '';
                            if (oType == tableName) return true;
                            if (oType.startsWith('$tableName ')) return true;
                            if (oType.startsWith(tableName) &&
                                oType.length > tableName.length) {
                              final nextChar = oType[tableName.length];
                              return RegExp(r'[A-Za-z(]').hasMatch(nextChar);
                            }
                            return false;
                          }).toList();

                          int totalAmt = 0;
                          int itemCount = 0;
                          final Set<String> sessions = {};

                          for (final order in tableOrders) {
                            final sId =
                                order['session_id']?.toString() ??
                                order['order_type']?.toString() ??
                                '';
                            if (sId.isNotEmpty) sessions.add(sId);

                            final items = List<dynamic>.from(
                              order['items_detail'] ?? [],
                            );
                            for (final raw in items) {
                              if (raw['status'] != 'CANCELLED') {
                                final p =
                                    int.tryParse(raw['price'].toString()) ?? 0;
                                final q =
                                    int.tryParse(raw['qty'].toString()) ?? 0;
                                totalAmt += p * q;
                                itemCount += q;
                              }
                            }
                          }

                          final bool isOccupied =
                              tableOrders.isNotEmpty && itemCount > 0;
                          final int splitCount = sessions.length;
                          final bool isCurrent =
                              activeTableLabel != null &&
                              (activeTableLabel == tableName ||
                                  activeTableLabel!.startsWith(tableName));

                          return Material(
                            color: isOccupied
                                ? const Color(0xFFFFF7ED)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              onTap: () => onTableTap(tableId, tableName),
                              borderRadius: BorderRadius.circular(14),
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: isCurrent
                                        ? const Color(0xFF4318FF)
                                        : (isOccupied
                                              ? Colors.orange.shade300
                                              : Colors.grey.shade200),
                                    width: isCurrent ? 2 : 1,
                                  ),
                                ),
                                child: Column(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Icon(
                                          Icons.table_restaurant_rounded,
                                          size: 26,
                                          color: isOccupied
                                              ? Colors.orange.shade700
                                              : const Color(0xFF94A3B8),
                                        ),
                                        if (splitCount > 1)
                                          Positioned(
                                            right: -12,
                                            top: -6,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 5,
                                                    vertical: 1,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF4318FF),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                '$splitCount',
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
                                    Text(
                                      tableName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w900,
                                        color: isOccupied
                                            ? const Color(0xFF9A3412)
                                            : const Color(0xFF1E293B),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isOccupied
                                            ? Colors.orange.shade500
                                            : const Color(0xFFF1F5F9),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        isOccupied ? '₹$totalAmt' : 'Free',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: isOccupied
                                              ? Colors.white
                                              : const Color(0xFF64748B),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}