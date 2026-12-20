// File: lib/screens/waiter/waiter_menu_view.dart
import 'package:flutter/material.dart';

import '../../utils/helpers.dart';

class WaiterMenuView extends StatelessWidget {
  final Stream<List<Map<String, dynamic>>> menuStream;
  final String? selectedTable;
  final String selectedCategory;
  final String searchQuery;
  final TextEditingController searchController;
  final List<Map<String, dynamic>> cartList;
  final Function(String) onSearchChanged;
  final VoidCallback onClearSearch;
  final Function(String) onCategorySelected;
  final Function(Map<String, dynamic>) onAddToCart;
  final Function(int itemId) onDecrementFromCart;
  final VoidCallback onSelectTableTap;
  final VoidCallback onWaterTap;
  final VoidCallback onLeftoverTap;
  final VoidCallback onCustomOrderTap;

  const WaiterMenuView({
    super.key,
    required this.menuStream,
    required this.selectedTable,
    required this.selectedCategory,
    required this.searchQuery,
    required this.searchController,
    required this.cartList,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onCategorySelected,
    required this.onAddToCart,
    required this.onDecrementFromCart,
    required this.onSelectTableTap,
    required this.onWaterTap,
    required this.onLeftoverTap,
    required this.onCustomOrderTap,
  });

  int _getCartQty(int itemId) {
    int total = 0;
    for (final entry in cartList) {
      if (entry['item']['id'] == itemId) {
        total += (entry['quantity'] as int);
      }
    }
    return total;
  }

  Widget _buildQuickUtilityBtn({
    required IconData icon,
    required String label,
    required Color color,
    required Color bg,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.28)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (selectedTable == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.table_restaurant_rounded,
                size: 54,
                color: Color(0xFF94A3B8),
              ),
              const SizedBox(height: 12),
              const Text(
                'Pehle Table Select Karein',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: onSelectTableTap,
                icon: const Icon(Icons.grid_view_rounded, size: 18),
                label: const Text('OPEN TABLES'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4318FF),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        // Active Table Banner + Search
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          color: const Color(0xFFF8FAFC),
          child: Row(
            children: [
              InkWell(
                onTap: onSelectTableTap,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF2FF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFF4318FF).withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.table_bar,
                        size: 15,
                        color: Color(0xFF4318FF),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        selectedTable!,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                          color: Color(0xFF4318FF),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: TextField(
                    controller: searchController,
                    onChanged: onSearchChanged,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Search menu...',
                      hintStyle: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF94A3B8),
                      ),
                      prefixIcon: const Icon(
                        Icons.search,
                        size: 18,
                        color: Color(0xFF94A3B8),
                      ),
                      suffixIcon: searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(
                                Icons.clear,
                                size: 16,
                                color: Colors.grey,
                              ),
                              onPressed: onClearSearch,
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
                        borderSide: const BorderSide(color: Color(0xFF4318FF)),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // Quick Utility Buttons: Water, Leftover Packing, Custom Order
        Container(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          color: const Color(0xFFF8FAFC),
          child: Row(
            children: [
              Expanded(
                child: _buildQuickUtilityBtn(
                  icon: Icons.water_drop_rounded,
                  label: 'Water',
                  color: const Color(0xFF0284C7),
                  bg: const Color(0xFFE0F2FE),
                  onTap: onWaterTap,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildQuickUtilityBtn(
                  icon: Icons.takeout_dining_rounded,
                  label: 'Leftover ₹10',
                  color: const Color(0xFFD97706),
                  bg: const Color(0xFFFEF3C7),
                  onTap: onLeftoverTap,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildQuickUtilityBtn(
                  icon: Icons.add_circle_outline_rounded,
                  label: 'Custom',
                  color: const Color(0xFF4318FF),
                  bg: const Color(0xFFEEF2FF),
                  onTap: onCustomOrderTap,
                ),
              ),
            ],
          ),
        ),

        // Categories + Items List
        Expanded(
          child: StreamBuilder<List>(
            stream: menuStream,
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final allItems = snapshot.data ?? [];
              final List<String> categories = [
                'All',
                ...allItems
                    .map((e) => (e['category'] ?? 'General').toString())
                    .toSet()
                    .toList()
                  ..sort(),
              ];

              final normalizedQuery = searchQuery.toLowerCase();
              final filtered = sortMenuLowToHigh(
                allItems.where((item) {
                  final name = (item['item_name'] ?? '').toString().toLowerCase();
                  final cat = (item['category'] ?? 'General').toString();
                  final matchSearch =
                      normalizedQuery.isEmpty || name.contains(normalizedQuery);
                  final matchCat =
                      selectedCategory == 'All' || cat == selectedCategory;
                  return matchSearch && matchCat;
                }),
              );

              return Column(
                children: [
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      scrollDirection: Axis.horizontal,
                      itemCount: categories.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, idx) {
                        final cat = categories[idx];
                        final isSel = cat == selectedCategory;
                        return GestureDetector(
                          onTap: () => onCategorySelected(cat),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: isSel
                                  ? const Color(0xFF4318FF)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isSel
                                    ? const Color(0xFF4318FF)
                                    : Colors.grey.shade300,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              cat,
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
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: filtered.isEmpty
                        ? const Center(
                            child: Text(
                              'No menu items found.',
                              style: TextStyle(
                                color: Colors.grey,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, idx) {
                              final item = filtered[idx];
                              final int itemId = item['id'] as int;
                              final bool isAvailable =
                                  item['is_available'] != false;
                              final int price =
                                  int.tryParse(item['price'].toString()) ?? 0;
                              final int qtyInCart = _getCartQty(itemId);

                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: isAvailable
                                      ? Colors.white
                                      : Colors.grey.shade100,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: qtyInCart > 0
                                        ? const Color(0xFF4318FF)
                                        : Colors.grey.shade200,
                                    width: qtyInCart > 0 ? 1.5 : 1,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item['item_name'].toString(),
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w800,
                                              color: isAvailable
                                                  ? const Color(0xFF1E293B)
                                                  : Colors.grey,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              Text(
                                                '₹$price',
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w900,
                                                  color: isAvailable
                                                      ? const Color(0xFF05CD99)
                                                      : Colors.grey,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                (item['category'] ?? '')
                                                    .toString(),
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: Color(0xFF94A3B8),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (!isAvailable)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.red.shade50,
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: const Text(
                                          'OUT',
                                          style: TextStyle(
                                            color: Colors.red,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      )
                                    else if (qtyInCart == 0)
                                      ElevatedButton(
                                        onPressed: () => onAddToCart(item),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(
                                            0xFFEEF2FF,
                                          ),
                                          foregroundColor: const Color(
                                            0xFF4318FF,
                                          ),
                                          elevation: 0,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 8,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                        ),
                                        child: const Text(
                                          'ADD',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 12,
                                          ),
                                        ),
                                      )
                                    else
                                      Container(
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF4318FF),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              constraints:
                                                  const BoxConstraints(),
                                              padding: const EdgeInsets.all(6),
                                              icon: const Icon(
                                                Icons.remove,
                                                color: Colors.white,
                                                size: 16,
                                              ),
                                              onPressed: () =>
                                                  onDecrementFromCart(itemId),
                                            ),
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                  ),
                                              child: Text(
                                                '$qtyInCart',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w900,
                                                  fontSize: 14,
                                                ),
                                              ),
                                            ),
                                            IconButton(
                                              constraints:
                                                  const BoxConstraints(),
                                              padding: const EdgeInsets.all(6),
                                              icon: const Icon(
                                                Icons.add,
                                                color: Colors.white,
                                                size: 16,
                                              ),
                                              onPressed: () =>
                                                  onAddToCart(item),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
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
}