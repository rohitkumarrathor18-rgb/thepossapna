// File: lib/screens/counter/tables_view.dart
import 'package:flutter/material.dart';
import '../../services/database_service.dart';

class TablesView extends StatelessWidget {
  final Stream<List<Map<String, dynamic>>> zonesStream;
  final Stream<List<Map<String, dynamic>>> tablesStream;
  final Stream<List<Map<String, dynamic>>> ordersStream;
  final String? selectedArea;
  final String? selectedTable;
  final int gridColumns;
  final double ratio;
  final Function(String) onZoneSelected;
  final Function(int, String) onTableSelected;

  const TablesView({
    super.key,
    required this.zonesStream,
    required this.tablesStream,
    required this.ordersStream,
    required this.selectedArea,
    required this.selectedTable,
    required this.gridColumns,
    required this.ratio,
    required this.onZoneSelected,
    required this.onTableSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header + Zone Tabs
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Live Floor Plan',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 12),
              StreamBuilder<List<Map<String, dynamic>>>(
                initialData: CDSEngine.instance.cachedZones,
                stream: zonesStream,
                builder: (context, zoneSnap) {
                  final zones = zoneSnap.data ?? [];
                  if (zones.isEmpty) {
                    return const SizedBox(height: 36);
                  }

                  final activeZone =
                      selectedArea ?? zones.first['zone_name'].toString();

                  return SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: zones.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final zoneName = zones[index]['zone_name'].toString();
                        final bool isSelected = zoneName == activeZone;

                        return GestureDetector(
                          onTap: () => onZoneSelected(zoneName),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 120),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFF4318FF)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isSelected
                                    ? const Color(0xFF4318FF)
                                    : Colors.grey.shade300,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              zoneName,
                              style: TextStyle(
                                color: isSelected
                                    ? Colors.white
                                    : const Color(0xFF475569),
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ],
          ),
        ),

        // Tables Grid
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            initialData: CDSEngine.instance.cachedZones,
            stream: zonesStream,
            builder: (context, zoneSnap) {
              final zones = zoneSnap.data ?? [];
              final activeZone =
                  selectedArea ??
                  (zones.isNotEmpty
                      ? zones.first['zone_name'].toString()
                      : null);

              return StreamBuilder<List<Map<String, dynamic>>>(
                initialData: CDSEngine.instance.cachedTables,
                stream: tablesStream,
                builder: (context, tableSnap) {
                  if (!tableSnap.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final allTables = tableSnap.data ?? [];
                  final filteredTables = activeZone == null
                      ? allTables
                      : allTables
                            .where(
                              (t) => t['zone_name']?.toString() == activeZone,
                            )
                            .toList();

                  if (filteredTables.isEmpty) {
                    return const Center(
                      child: Text(
                        'No tables found in this zone.',
                        style: TextStyle(
                          color: Colors.grey,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    );
                  }

                  return StreamBuilder<List<Map<String, dynamic>>>(
                    initialData: CDSEngine.instance.cachedActiveOrders,
                    stream: ordersStream,
                    builder: (context, orderSnap) {
                      final activeOrders = orderSnap.data ?? [];

                      return GridView.builder(
                        padding: const EdgeInsets.all(20),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: gridColumns,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                          childAspectRatio: ratio,
                        ),
                        itemCount: filteredTables.length,
                        itemBuilder: (context, index) {
                          final table = filteredTables[index];
                          final int tableId = table['id'] as int;
                          final String tableName = table['table_name']
                              .toString();

                          // Match base table name AND its splits (e.g. "Table 6", "Table 6A", "Table 6 (Split 2)")
                          final tableOrders = activeOrders.where((o) {
                            final oType = o['order_type']?.toString() ?? '';
                            if (oType == tableName) return true;
                            if (oType.startsWith('$tableName ')) return true;
                            // Match "Table 6A", "Table 6B" without matching "Table 60"
                            if (oType.startsWith(tableName) &&
                                oType.length > tableName.length) {
                              final nextChar = oType[tableName.length];
                              return RegExp(r'[A-Za-z(]').hasMatch(nextChar);
                            }
                            return false;
                          }).toList();

                          int combinedTotal = 0;
                          int activeItemCount = 0;
                          final Set<String> uniqueSessions = {};

                          for (final order in tableOrders) {
                            final sId =
                                order['session_id']?.toString() ??
                                order['order_type']?.toString() ??
                                '';
                            if (sId.isNotEmpty) uniqueSessions.add(sId);

                            final items = List<dynamic>.from(
                              order['items_detail'] ?? [],
                            );
                            for (final raw in items) {
                              if (raw['status'] != 'CANCELLED') {
                                final p =
                                    int.tryParse(raw['price'].toString()) ?? 0;
                                final q =
                                    int.tryParse(raw['qty'].toString()) ?? 0;
                                combinedTotal += (p * q);
                                activeItemCount += q;
                              }
                            }
                          }

                          final bool isOccupied =
                              tableOrders.isNotEmpty && activeItemCount > 0;
                          final int splitCount = uniqueSessions.length;
                          final bool isSelected =
                              selectedTable != null &&
                              (selectedTable == tableName ||
                                  selectedTable!.startsWith(tableName));

                          return InkWell(
                            onTap: () => onTableSelected(tableId, tableName),
                            borderRadius: BorderRadius.circular(16),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 120),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: isOccupied
                                    ? const Color(0xFFFFF7ED)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isSelected
                                      ? const Color(0xFF4318FF)
                                      : (isOccupied
                                            ? Colors.orange.shade300
                                            : Colors.grey.shade200),
                                  width: isSelected ? 2 : 1,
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
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  // Top icon + optional split badge (ONLY when actual splits > 1)
                                  Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Icon(
                                        Icons.table_restaurant_rounded,
                                        size: 28,
                                        color: isOccupied
                                            ? Colors.orange.shade700
                                            : const Color(0xFF94A3B8),
                                      ),
                                      if (splitCount > 1)
                                        Positioned(
                                          right: -12,
                                          top: -6,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF4318FF),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              '$splitCount',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),

                                  // Table Name
                                  Text(
                                    tableName,
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                      color: isOccupied
                                          ? const Color(0xFF9A3412)
                                          : const Color(0xFF1E293B),
                                    ),
                                  ),

                                  // Status / Bill Pill
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isOccupied
                                          ? Colors.orange.shade500
                                          : const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      isOccupied
                                          ? (splitCount > 1
                                                ? '₹$combinedTotal • $splitCount Splits'
                                                : '₹$combinedTotal')
                                          : 'Available',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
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