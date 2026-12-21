// File: lib/screens/admin/enhanced_menu_tab.dart
import 'package:flutter/material.dart';
import '../../utils/helpers.dart';
import '../../services/database_service.dart';

class EnhancedMenuTab extends StatefulWidget {
  const EnhancedMenuTab({super.key});

  @override
  State<EnhancedMenuTab> createState() => _EnhancedMenuTabState();
}

class _EnhancedMenuTabState extends State<EnhancedMenuTab> {
  final CDSEngine _cds = CDSEngine.instance;
  late Stream<List<Map<String, dynamic>>> _menuStream;
  late Stream<List<Map<String, dynamic>>> _kitchensStream;

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    _menuStream = _cds.streamMenu();
    _kitchensStream = _cds.streamKitchens();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _showToast(String msg, {Color color = const Color(0xFF1E293B)}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  void _showItemDialog({
    Map<String, dynamic>? existingItem,
    required List<String> kitchenOptions,
  }) {
    final bool isEdit = existingItem != null;
    final nameCtrl = TextEditingController(
      text: existingItem?['item_name']?.toString() ?? '',
    );
    final priceCtrl = TextEditingController(
      text: existingItem?['price']?.toString() ?? '',
    );
    final catCtrl = TextEditingController(
      text: existingItem?['category']?.toString() ?? '',
    );

    final List<String> kitchens = {
      'Counter',
      'General',
      ...kitchenOptions,
    }.toList();

    String selectedKitchen =
        existingItem?['kitchen_name']?.toString() ?? kitchens.first;
    if (!kitchens.contains(selectedKitchen)) {
      kitchens.add(selectedKitchen);
    }

    bool isAvailable = existingItem?['is_available'] != false;
    bool allowAddons = existingItem?['allow_addons'] == true;

    showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (ctx, setStateSB) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            isEdit ? 'Edit Menu Item' : 'Add Menu Item',
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              color: Color(0xFF1E293B),
            ),
          ),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Item Name',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: priceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Price (₹)',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: catCtrl,
                          decoration: InputDecoration(
                            labelText: 'Category',
                            hintText: 'e.g. Shakes, Fast Food',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedKitchen,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Route to Kitchen',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                    ),
                    items: kitchens
                        .map((k) => DropdownMenuItem(value: k, child: Text(k)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setStateSB(() => selectedKitchen = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Available in Stock',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    activeThumbColor: const Color(0xFF05CD99),
                    value: isAvailable,
                    onChanged: (v) => setStateSB(() => isAvailable = v),
                  ),
                                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: allowAddons
                            ? const Color(0xFFC4B5FD)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: SwitchListTile(
                      dense: true,
                      value: allowAddons,
                      activeThumbColor: const Color(0xFF7C3AED),
                      title: const Text(
                        'Allow Add-on Button',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      subtitle: const Text(
                        'ON hone par Counter, Waiter aur QR menu par Add-on dikhega',
                        style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                      ),
                      onChanged: (v) => setStateSB(() => allowAddons = v),
                    ),
                  ),
],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4318FF),
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final name = nameCtrl.text.trim();
                final price = int.tryParse(priceCtrl.text.trim()) ?? -1;
                final cat = catCtrl.text.trim().isEmpty
                    ? 'General'
                    : catCtrl.text.trim();

                if (name.isEmpty || price < 0) {
                  _showToast(
                    'Valid item name aur price dalein',
                    color: Colors.orange,
                  );
                  return;
                }

                Navigator.pop(c);
                try {
                  final payload = {
                    'item_name': name,
                    'price': price,
                    'category': cat,
                    'kitchen_name': selectedKitchen,
                    'is_available': isAvailable,
                    'allow_addons': allowAddons,
                  };

                  if (isEdit) {
                    await _cds.client
                        .from('menu_item')
                        .update(payload)
                        .eq('id', existingItem['id']);
                    _showToast('Item updated ✅', color: const Color(0xFF05CD99));
                  } else {
                    await _cds.client.from('menu_item').insert(payload);
                    _showToast('Item added ✅', color: const Color(0xFF05CD99));
                  }
                } catch (e) {
                  _showToast('Error: $e', color: Colors.red);
                }
              },
              child: Text(isEdit ? 'Save Changes' : 'Add Item'),
            ),
          ],
        ),
      ),
    );
  }

  void _refreshMenuStream() {
    if (mounted) {
      setState(() => _menuStream = _cds.streamMenu());
    }
  }

  Future<void> _toggleAvailability(int id, bool currentVal) async {
    try {
      await _cds.client
          .from('menu_item')
          .update({'is_available': !currentVal})
          .eq('id', id);
      _refreshMenuStream();
    } catch (e) {
      _showToast('Update failed: $e', color: Colors.red);
    }
  }

  Future<void> _toggleAllowAddons(int id, bool currentVal) async {
    try {
      await _cds.client
          .from('menu_item')
          .update({'allow_addons': !currentVal})
          .eq('id', id);
      _refreshMenuStream();
      _showToast(
        !currentVal ? 'Add-on ON ✅' : 'Add-on OFF',
        color: !currentVal ? const Color(0xFF7C3AED) : Colors.grey.shade700,
      );
    } catch (e) {
      _showToast('Add-on update failed: $e', color: Colors.red);
    }
  }

  Future<void> _toggleCategoryAvailability(
    String category,
    List itemsInCategory,
    bool setAvailable,
  ) async {
    try {
      final ids = itemsInCategory
          .map((e) => int.tryParse((e['id'] ?? '').toString()))
          .whereType<int>()
          .toList();
      if (ids.isEmpty) return;
      await _cds.client
          .from('menu_item')
          .update({'is_available': setAvailable})
          .inFilter('id', ids);
      _refreshMenuStream();
      _showToast(
        '$category (${ids.length} items) ${setAvailable ? 'In Stock' : 'Out of Stock'}',
        color: setAvailable ? const Color(0xFF05CD99) : Colors.orange.shade800,
      );
    } catch (e) {
      _showToast('Category update failed: $e', color: Colors.red);
    }
  }

  Future<void> _deleteItem(int id, String name) async {
    final bool confirm =
        await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            backgroundColor: Colors.white,
            title: Text(
              'Delete "$name"?',
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                color: Colors.red,
              ),
            ),
            content: const Text('Kya aap is item ko menu se hatana chahte hain?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        ) ??
        false;

    if (!confirm) return;
    try {
      await _cds.client.from('menu_item').delete().eq('id', id);
      _refreshMenuStream();
      _showToast('Item deleted', color: Colors.red);
    } catch (e) {
      _showToast('Error: $e', color: Colors.red);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List>(
      stream: _kitchensStream,
      builder: (context, kSnap) {
        final kitchenOptions = (kSnap.data ?? [])
            .map((k) => (k['kitchen_name'] ?? k['name'] ?? '').toString())
            .where((k) => k.isNotEmpty)
            .toList();

        return StreamBuilder<List>(
          stream: _menuStream,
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

            final activeCat = categories.contains(_selectedCategory)
                ? _selectedCategory
                : 'All';

            final filtered = sortMenuLowToHigh(allItems.where((item) {
              final name = (item['item_name'] ?? '').toString().toLowerCase();
              final cat = (item['category'] ?? 'General').toString();
              final matchSearch =
                  _searchQuery.isEmpty || name.contains(_searchQuery);
              final matchCat = activeCat == 'All' || cat == activeCat;
              return matchSearch && matchCat;
            }).map((e) => Map<String, dynamic>.from(e as Map)));

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header + Add Button
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Menu Management',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                            Text(
                              '${allItems.length} total items',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: () =>
                            _showItemDialog(kitchenOptions: kitchenOptions),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text(
                          'ADD ITEM',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 12,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF4318FF),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Search Bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: SizedBox(
                    height: 40,
                    child: TextField(
                      controller: _searchController,
                      onChanged: (v) =>
                          setState(() => _searchQuery = v.toLowerCase()),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search menu items...',
                        hintStyle: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF94A3B8),
                        ),
                        prefixIcon: const Icon(
                          Icons.search,
                          size: 18,
                          color: Color(0xFF94A3B8),
                        ),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(
                                  Icons.clear,
                                  size: 16,
                                  color: Colors.grey,
                                ),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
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
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 10),

                // Category Chips
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    scrollDirection: Axis.horizontal,
                    itemCount: categories.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, idx) {
                      final cat = categories[idx];
                      final isSel = cat == activeCat;
                      return GestureDetector(
                        onTap: () => setState(() => _selectedCategory = cat),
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

                                if (activeCat != 'All')
                  Builder(
                    builder: (context) {
                      final catItems = allItems
                          .where((e) => (e['category'] ?? 'General').toString() == activeCat)
                          .toList();
                      final int availCount = catItems
                          .where((e) => e['is_available'] != false)
                          .length;
                      final bool isCategoryInStock = availCount > 0;
                      return Container(
                        margin: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: isCategoryInStock
                              ? const Color(0xFFECFDF5)
                              : const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isCategoryInStock
                                ? const Color(0xFFA7F3D0)
                                : const Color(0xFFFECACA),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isCategoryInStock
                                  ? Icons.inventory_2_rounded
                                  : Icons.remove_shopping_cart_rounded,
                              size: 18,
                              color: isCategoryInStock
                                  ? const Color(0xFF059669)
                                  : const Color(0xFFDC2626),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '$activeCat — ${isCategoryInStock ? "In Stock" : "Out of Stock"}',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: isCategoryInStock
                                          ? const Color(0xFF065F46)
                                          : const Color(0xFF991B1B),
                                    ),
                                  ),
                                  Text(
                                    '$availCount / ${catItems.length} items available • 1 switch se poori category toggle karein',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF64748B),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch.adaptive(
                              value: isCategoryInStock,
                              onChanged: (val) => _toggleCategoryAvailability(
                                activeCat,
                                catItems,
                                val,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),

                const SizedBox(height: 12),

                // Items List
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
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, idx) {
                            final item = filtered[idx];
                            final int id = item['id'] as int;
                            final String name = item['item_name'].toString();
                            final int price =
                                int.tryParse(item['price'].toString()) ?? 0;
                            final String cat =
                                (item['category'] ?? 'General').toString();
                            final String kitchen =
                                (item['kitchen_name'] ?? 'General').toString();
                            final bool isAvailable =
                                item['is_available'] != false;
                            final bool allowAddons =
                                item['allow_addons'] == true;
                            final bool isAddonCatItem = cat
                                .toLowerCase()
                                .replaceAll(RegExp(r'[\s\-_]+'), '')
                                .contains('addon');

                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: isAvailable
                                    ? Colors.white
                                    : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Colors.grey.shade200),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          name,
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w800,
                                            color: isAvailable
                                                ? const Color(0xFF1E293B)
                                                : Colors.grey,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              '₹$price',
                                              style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w900,
                                                color: Color(0xFF05CD99),
                                              ),
                                            ),
                                            _tag(
                                              cat,
                                              const Color(0xFF4318FF),
                                              const Color(0xFFEEF2FF),
                                            ),
                                            _tag(
                                              kitchen,
                                              Colors.orange.shade800,
                                              Colors.orange.shade50,
                                            ),
                                            if (!isAddonCatItem)
                                              InkWell(
                                                onTap: () =>
                                                    _toggleAllowAddons(id, allowAddons),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 3,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: allowAddons
                                                        ? const Color(0xFFF3E8FF)
                                                        : const Color(0xFFF1F5F9),
                                                    borderRadius:
                                                        BorderRadius.circular(8),
                                                    border: Border.all(
                                                      color: allowAddons
                                                          ? const Color(0xFFC4B5FD)
                                                          : const Color(0xFFCBD5E1),
                                                    ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        allowAddons
                                                            ? Icons.check_circle_rounded
                                                            : Icons.add_circle_outline_rounded,
                                                        size: 12,
                                                        color: allowAddons
                                                            ? const Color(0xFF7C3AED)
                                                            : const Color(0xFF64748B),
                                                      ),
                                                      const SizedBox(width: 4),
                                                      Text(
                                                        allowAddons
                                                            ? 'Add-on ON'
                                                            : 'Add-on OFF',
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          color: allowAddons
                                                              ? const Color(0xFF7C3AED)
                                                              : const Color(0xFF64748B),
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
                                  Switch(
                                    value: isAvailable,
                                    activeThumbColor: const Color(0xFF05CD99),
                                    onChanged: (_) =>
                                        _toggleAvailability(id, isAvailable),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      color: Color(0xFF4318FF),
                                      size: 20,
                                    ),
                                    onPressed: () => _showItemDialog(
                                      existingItem: item,
                                      kitchenOptions: kitchenOptions,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: Colors.redAccent,
                                      size: 20,
                                    ),
                                    onPressed: () => _deleteItem(id, name),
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
        );
      },
    );
  }

  Widget _tag(String text, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}