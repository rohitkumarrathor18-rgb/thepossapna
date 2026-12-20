// File: lib/screens/counter/menu_view.dart
import 'package:flutter/material.dart';
import '../../services/database_service.dart';
import '../../utils/helpers.dart';

class MenuView extends StatelessWidget {
  final Stream menuStream;
  final String? selectedTable;
  final String selectedCategory;
  final String searchQuery;
  final TextEditingController searchController;
  final int gridColumns;
  final double ratio;
  final VoidCallback onBack;
  final Function onSearchChanged;
  final VoidCallback onClearSearch;
  final Function onCategorySelected;
  final Function onAddToCart;

  const MenuView({
    super.key,
    required this.menuStream,
    required this.selectedTable,
    required this.selectedCategory,
    required this.searchQuery,
    required this.searchController,
    required this.gridColumns,
    required this.ratio,
    required this.onBack,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onCategorySelected,
    required this.onAddToCart,
  });

  @override
  Widget build(BuildContext context) {
    final bool isTakeaway =
        selectedTable?.toLowerCase().startsWith('takeaway') ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top Bar
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          color: const Color(0xFFF8FAFC),
          child: Row(
            children: [
              InkWell(
                onTap: onBack,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.arrow_back_rounded,
                        size: 16,
                        color: Color(0xFF1E293B),
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Tables',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              if (selectedTable != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isTakeaway
                        ? const Color(0xFFFFF7ED)
                        : const Color(0xFFEEF2FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    selectedTable!,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                      color: isTakeaway
                          ? const Color(0xFFEA580C)
                          : const Color(0xFF4318FF),
                    ),
                  ),
                ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: TextField(
                    controller: searchController,
                    onChanged: (v) => onSearchChanged(v),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Search menu items...',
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

        // Categories + Compact Grid
        Expanded(
          child: StreamBuilder(
            initialData: CDSEngine.instance.cachedMenu,
            stream: menuStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Text('Menu Error: ${snapshot.error}'));
              }

              final List allItems = (snapshot.data as List?) ?? [];
              final List categories = [
                'All',
                ...allItems
                    .map((e) => (e['category'] ?? 'General').toString())
                    .toSet()
                    .toList()
                  ..sort(),
              ];

              final filteredItems = sortMenuLowToHigh(allItems.where((item) {
                final String name = (item['item_name'] ?? '')
                    .toString()
                    .toLowerCase();
                final String cat = (item['category'] ?? 'General').toString();

                final bool matchesSearch =
                    searchQuery.isEmpty ||
                    name.contains(searchQuery.toLowerCase());
                final bool matchesCategory =
                    selectedCategory == 'All' || cat == selectedCategory;

                return matchesSearch && matchesCategory;
              }).map((e) => Map<String, dynamic>.from(e as Map)));

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      scrollDirection: Axis.horizontal,
                      itemCount: categories.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final cat = categories[index].toString();
                        final bool isSelected = cat == selectedCategory;

                        return GestureDetector(
                          onTap: () => onCategorySelected(cat),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 120),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 15,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFF4318FF)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: isSelected
                                  ? null
                                  : Border.all(color: Colors.grey.shade200),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              cat,
                              style: TextStyle(
                                color: isSelected
                                    ? Colors.white
                                    : const Color(0xFF475569),
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: filteredItems.isEmpty
                        ? const Center(
                            child: Text(
                              'No menu items found',
                              style: TextStyle(
                                color: Color(0xFF94A3B8),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          )
                        : GridView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 2, 16, 20),
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: gridColumns,
                                  crossAxisSpacing: 10,
                                  mainAxisSpacing: 10,
                                  mainAxisExtent: 94,
                                ),
                            itemCount: filteredItems.length,
                            itemBuilder: (context, index) {
                              final item = Map.from(
                                filteredItems[index] as Map,
                              );
                              final bool isAvailable =
                                  item['is_available'] != false;
                              final bool isCounter =
                                  item['kitchen_name'] == 'Counter';
                              final int price =
                                  int.tryParse(item['price'].toString()) ?? 0;

                              return InkWell(
                                onTap: isAvailable
                                    ? () => onAddToCart(
                                        item,
                                        isTakeaway && !isCounter,
                                      )
                                    : null,
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isAvailable
                                        ? Colors.white
                                        : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: Colors.grey.shade200,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        item['item_name'].toString(),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13,
                                          height: 1.2,
                                          color: isAvailable
                                              ? const Color(0xFF0F172A)
                                              : const Color(0xFF94A3B8),
                                        ),
                                      ),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            isAvailable ? '₹$price' : 'OUT',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w900,
                                              fontSize: 14,
                                              color: isAvailable
                                                  ? const Color(0xFF05CD99)
                                                  : Colors.redAccent,
                                            ),
                                          ),
                                          if (isAvailable)
                                            Container(
                                              padding: const EdgeInsets.all(4),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFEEF2FF),
                                                borderRadius:
                                                    BorderRadius.circular(7),
                                              ),
                                              child: const Icon(
                                                Icons.add_rounded,
                                                color: Color(0xFF4318FF),
                                                size: 15,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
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