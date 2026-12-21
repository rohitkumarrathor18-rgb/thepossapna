import 'package:flutter/material.dart';
import '../../services/database_service.dart';

typedef JsonMap = Map<String, dynamic>;

class AddonOption {
  final String name;
  final int price;
  const AddonOption({required this.name, required this.price});
}

class AddonPickerDialog extends StatefulWidget {
  final JsonMap item;
  final String currentNote;

  const AddonPickerDialog({
    super.key,
    required this.item,
    required this.currentNote,
  });

  static final RegExp _addonTagRegex = RegExp(
    r'\+([^•\n]+?)\s*\(\+₹\s*(\d+)\s*\)',
  );

  static bool isAddonCategory(String rawCategory) {
    final norm = rawCategory
        .toLowerCase()
        .replaceAll(RegExp(r'[\s\-_]+'), '')
        .trim();
    return norm == 'addon' || norm == 'addons' || norm.contains('addon');
  }

  static String extractPlainNote(String note) {
    final stripped = note.replaceAll(_addonTagRegex, '');
    final parts = stripped
        .split('•')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    return parts.join(' • ');
  }

  static Set<String> extractSelectedNames(String note) {
    final names = <String>{};
    for (final m in _addonTagRegex.allMatches(note)) {
      final n = (m.group(1) ?? '').trim().toLowerCase();
      if (n.isNotEmpty) names.add(n);
    }
    return names;
  }

  static String buildNoteWithAddons(String plainNote, List<AddonOption> selected) {
    final parts = <String>[];
    final cleanPlain = plainNote.trim();
    if (cleanPlain.isNotEmpty) parts.add(cleanPlain);
    for (final a in selected) {
      parts.add('+${a.name} (+₹${a.price})');
    }
    return parts.join(' • ');
  }

  static List<AddonOption>? _cachedAddons;
  static DateTime? _cacheAt;

  static Future<List<AddonOption>> loadAddons({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _cachedAddons != null &&
        _cacheAt != null &&
        DateTime.now().difference(_cacheAt!).inSeconds < 45) {
      return _cachedAddons!;
    }

    final cds = CDSEngine.instance;
    final Map<String, AddonOption> unique = {};

    // Primary: menu_item table ke Addon / Add-on / Addons category items
    final menuRows = await cds.client
        .from('menu_item')
        .select()
        .order('item_name', ascending: true);

    for (final raw in (menuRows as List)) {
      final row = Map<String, dynamic>.from(raw as Map);
      if (row['is_available'] == false) continue;
      final cat = (row['category'] ?? row['category_name'] ?? '').toString();
      if (!isAddonCategory(cat)) continue;
      final name = (row['item_name'] ?? row['name'] ?? '').toString().trim();
      final priceRaw = row['price'] ?? row['selling_price'] ?? row['rate'] ?? 0;
      final price = (num.tryParse(priceRaw.toString()) ?? 0).round();
      if (name.isEmpty) continue;
      unique[name.toLowerCase()] = AddonOption(name: name, price: price);
    }

    // Secondary merge: category_addons table (agar entries hon)
    try {
      final catRows = await cds.client.from('category_addons').select();
      for (final raw in (catRows as List)) {
        final row = Map<String, dynamic>.from(raw as Map);
        final name = (row['addon_name'] ?? row['name'] ?? row['title'] ?? '').toString().trim();
        final priceRaw = row['price'] ?? row['addon_price'] ?? row['extra_price'] ?? 0;
        final price = (num.tryParse(priceRaw.toString()) ?? 0).round();
        if (name.isEmpty) continue;
        unique.putIfAbsent(name.toLowerCase(), () => AddonOption(name: name, price: price));
      }
    } catch (_) {}

    final list = unique.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    _cachedAddons = list;
    _cacheAt = DateTime.now();
    return list;
  }

  static Future<String?> show(
    BuildContext context, {
    required JsonMap item,
    required String currentNote,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => AddonPickerDialog(item: item, currentNote: currentNote),
    );
  }

  @override
  State<AddonPickerDialog> createState() => _AddonPickerDialogState();
}

class _AddonPickerDialogState extends State<AddonPickerDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  List<AddonOption> _allAddons = [];
  late final Set<String> _selectedKeys;
  late final String _plainNote;
  String _query = '';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _plainNote = AddonPickerDialog.extractPlainNote(widget.currentNote);
    _selectedKeys = AddonPickerDialog.extractSelectedNames(widget.currentNote);
    _fetch();
  }

  Future<void> _fetch({bool forceRefresh = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await AddonPickerDialog.loadAddons(forceRefresh: forceRefresh);
      if (mounted) {
        setState(() {
          _allAddons = list;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final int basePrice = int.tryParse((widget.item['price'] ?? '0').toString()) ?? 0;
    final String itemName = (widget.item['item_name'] ?? 'Item').toString();

    final selectedAddons = _allAddons
        .where((a) => _selectedKeys.contains(a.name.toLowerCase()))
        .toList();
    final int addonSum = selectedAddons.fold(0, (sum, a) => sum + a.price);

    final filtered = _allAddons.where((a) {
      if (_query.isEmpty) return true;
      return a.name.toLowerCase().contains(_query);
    }).toList();

    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        children: [
          const Icon(Icons.add_circle_outline_rounded, color: Color(0xFF7C3AED)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Add-ons: $itemName',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'Base ₹$basePrice + Add-ons ₹$addonSum = ₹${basePrice + addonSum}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Refresh Add-ons',
            icon: const Icon(Icons.refresh_rounded, size: 20, color: Color(0xFF64748B)),
            onPressed: () => _fetch(forceRefresh: true),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: _loading
            ? const SizedBox(height: 140, child: Center(child: CircularProgressIndicator()))
            : _error != null
                ? Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text('Add-ons load nahi hue: $_error', style: const TextStyle(color: Colors.red)),
                  )
                : _allAddons.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'Menu mein "Addon" category ka koi available item nahi mila. Admin Menu tab se Addon category mein items add karein.',
                          style: TextStyle(fontSize: 13, color: Color(0xFF475569)),
                        ),
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextField(
                            controller: _searchCtrl,
                            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                            decoration: InputDecoration(
                              hintText: 'Search add-on...',
                              prefixIcon: const Icon(Icons.search, size: 18),
                              isDense: true,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Flexible(
                            child: ListView.separated(
                              shrinkWrap: true,
                              itemCount: filtered.length,
                              separatorBuilder: (_, idx) => const Divider(height: 1),
                              itemBuilder: (_, idx) {
                                final opt = filtered[idx];
                                final key = opt.name.toLowerCase();
                                final checked = _selectedKeys.contains(key);
                                return CheckboxListTile(
                                  dense: true,
                                  value: checked,
                                  activeColor: const Color(0xFF7C3AED),
                                  controlAffinity: ListTileControlAffinity.leading,
                                  title: Text(
                                    opt.name,
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                                  ),
                                  secondary: Text(
                                    '+₹${opt.price}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13.5,
                                      color: Color(0xFF059669),
                                    ),
                                  ),
                                  onChanged: (val) {
                                    setState(() {
                                      if (val == true) {
                                        _selectedKeys.add(key);
                                      } else {
                                        _selectedKeys.remove(key);
                                      }
                                    });
                                  },
                                );
                              },
                            ),
                          ),
                        ],
                      ),
      ),
      actions: [
        if (_selectedKeys.isNotEmpty)
          TextButton(
            onPressed: () => setState(() => _selectedKeys.clear()),
            child: const Text('Clear All', style: TextStyle(color: Color(0xFFEF4444))),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF7C3AED),
            foregroundColor: Colors.white,
          ),
          onPressed: _loading
              ? null
              : () {
                  final updatedNote = AddonPickerDialog.buildNoteWithAddons(
                    _plainNote,
                    selectedAddons,
                  );
                  Navigator.pop(context, updatedNote);
                },
          child: Text('Apply Add-ons (${selectedAddons.length})'),
        ),
      ],
    );
  }
}
