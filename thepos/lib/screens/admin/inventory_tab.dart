// File: lib/screens/admin/inventory_tab.dart
import 'package:flutter/material.dart';
import '../../services/database_service.dart';

class InventoryTab extends StatefulWidget {
  const InventoryTab({super.key});

  @override
  State<InventoryTab> createState() => _InventoryTabState();
}

class _InventoryTabState extends State<InventoryTab> {
  final CDSEngine _cds = CDSEngine.instance;
  late Stream<List> _inventoryStream;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _inventoryStream = _cds.client
        .from('inventory')
        .stream(primaryKey: ['id'])
        .order('id', ascending: false);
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

  void _showInventoryDialog({Map<String, dynamic>? existing}) {
    final bool isEdit = existing != null;
    final nameCtrl = TextEditingController(
      text: existing?['item_name']?.toString() ?? '',
    );
    final qtyCtrl = TextEditingController(
      text: existing?['quantity']?.toString() ?? '1',
    );
    final List<String> units = ['Kg', 'Ltr', 'Pkt', 'Pcs', 'Gm', 'Box'];
    String selectedUnit = existing?['unit']?.toString() ?? 'Kg';
    if (!units.contains(selectedUnit)) units.add(selectedUnit);

    showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (ctx, setStateSB) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            isEdit ? 'Update Stock Item' : 'Add Stock Item',
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              color: Color(0xFF1E293B),
            ),
          ),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Item Name (e.g. Milk, Sugar, Paneer)',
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
                      flex: 2,
                      child: TextField(
                        controller: qtyCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Quantity',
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
                      flex: 1,
                      child: DropdownButtonFormField<String>(
                        initialValue: selectedUnit,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'Unit',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                        ),
                        items: units
                            .map(
                              (u) => DropdownMenuItem(value: u, child: Text(u)),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setStateSB(() => selectedUnit = v);
                        },
                      ),
                    ),
                  ],
                ),
              ],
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
                final qty = double.tryParse(qtyCtrl.text.trim()) ?? -1;
                if (name.isEmpty || qty < 0) {
                  _showToast(
                    'Valid item name aur quantity dalein',
                    color: Colors.orange,
                  );
                  return;
                }
                Navigator.pop(c);
                try {
                  if (isEdit) {
                    await _cds.client
                        .from('inventory')
                        .update({
                          'item_name': name,
                          'quantity': qty,
                          'unit': selectedUnit,
                        })
                        .eq('id', existing['id']);
                    _showToast('Stock updated ✅', color: const Color(0xFF05CD99));
                  } else {
                    await _cds.addInventoryItem(name, qty, selectedUnit);
                    _showToast('Stock added ✅', color: const Color(0xFF05CD99));
                  }
                } catch (e) {
                  _showToast('Error: $e', color: Colors.red);
                }
              },
              child: Text(isEdit ? 'Save' : 'Add Stock'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _adjustQty(int id, double newQty) async {
    final safeQty = newQty < 0 ? 0.0 : newQty;
    try {
      await _cds.client
          .from('inventory')
          .update({'quantity': safeQty})
          .eq('id', id);
    } catch (e) {
      _showToast('Update error: $e', color: Colors.red);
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
            content: const Text(
              'Kya aap is item ko inventory se hatana chahte hain?',
            ),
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
      await _cds.client.from('inventory').delete().eq('id', id);
      _showToast('Item deleted', color: Colors.red);
    } catch (e) {
      _showToast('Error: $e', color: Colors.red);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Inventory & Stock',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    Text(
                      'Track raw materials & daily stock levels',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => _showInventoryDialog(),
                icon: const Icon(Icons.add, size: 16),
                label: const Text(
                  'ADD STOCK',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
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
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: SizedBox(
            height: 40,
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _searchQuery = v.toLowerCase()),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              decoration: InputDecoration(
                hintText: 'Search inventory items...',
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
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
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
        Expanded(
          child: StreamBuilder<List>(
            stream: _inventoryStream,
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final items = (snapshot.data ?? []).where((item) {
                final name = (item['item_name'] ?? '').toString().toLowerCase();
                return _searchQuery.isEmpty || name.contains(_searchQuery);
              }).toList();

              if (items.isEmpty) {
                return const Center(
                  child: Text(
                    'Inventory mein koi item nahi mila.',
                    style: TextStyle(
                      color: Colors.grey,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, idx) {
                  final item = items[idx];
                  final int id = item['id'] as int;
                  final String name = (item['item_name'] ?? 'Item').toString();
                  final double qty =
                      double.tryParse(item['quantity']?.toString() ?? '0') ?? 0;
                  final String unit = (item['unit'] ?? '').toString();
                  final bool isLow = qty <= 2;

                  final String qtyText = qty == qty.roundToDouble()
                      ? qty.toInt().toString()
                      : qty.toStringAsFixed(1);

                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isLow
                            ? Colors.red.shade200
                            : Colors.grey.shade200,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: isLow
                                ? Colors.red.shade50
                                : const Color(0xFFEEF2FF),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.inventory_2_rounded,
                            color: isLow
                                ? Colors.redAccent
                                : const Color(0xFF4318FF),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF1E293B),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isLow ? 'Low Stock ⚠️' : 'In Stock',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: isLow
                                      ? Colors.redAccent
                                      : const Color(0xFF05CD99),
                                ),
                              ),
                            ],
                          ),
                        ),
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
                              onPressed: () => _adjustQty(id, qty - 1),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: Text(
                                '$qtyText $unit',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 14,
                                  color: Color(0xFF1E293B),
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
                              onPressed: () => _adjustQty(id, qty + 1),
                            ),
                          ],
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          icon: const Icon(
                            Icons.edit_outlined,
                            color: Color(0xFF4318FF),
                            size: 20,
                          ),
                          onPressed: () =>
                              _showInventoryDialog(existing: item),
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
              );
            },
          ),
        ),
      ],
    );
  }
}