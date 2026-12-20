// File: lib/screens/admin/floor_plan_tab.dart
import 'package:flutter/material.dart';
import '../../services/database_service.dart';

class FloorPlanTab extends StatefulWidget {
  const FloorPlanTab({super.key});

  @override
  State<FloorPlanTab> createState() => _FloorPlanTabState();
}

class _FloorPlanTabState extends State<FloorPlanTab> {
  final CDSEngine _cds = CDSEngine.instance;

  late Stream<List<Map<String, dynamic>>> _zonesStream;
  late Stream<List<Map<String, dynamic>>> _tablesStream;
  String? _selectedZone;

  @override
  void initState() {
    super.initState();
    _zonesStream = _cds.streamZones();
    _tablesStream = _cds.streamTables();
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

  void _showAddZoneDialog() {
    String zoneName = '';
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Add New Zone',
          style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1E293B)),
        ),
        content: TextField(
          autofocus: true,
          onChanged: (v) => zoneName = v,
          decoration: InputDecoration(
            labelText: 'Zone Name (e.g. AC Hall, Garden)',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            filled: true,
            fillColor: const Color(0xFFF8FAFC),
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
              final clean = zoneName.trim();
              if (clean.isEmpty) return;
              Navigator.pop(c);
              try {
                await _cds.client.from('zones').insert({'zone_name': clean});
                if (mounted) setState(() => _selectedZone = clean);
                _showToast('Zone "$clean" added ✅', color: const Color(0xFF05CD99));
              } catch (e) {
                _showToast('Error: $e', color: Colors.red);
              }
            },
            child: const Text('Add Zone'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteZone(int zoneId, String zoneName) async {
    final bool confirm =
        await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            backgroundColor: Colors.white,
            title: Text(
              'Delete "$zoneName"?',
              style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.red),
            ),
            content: const Text(
              'Is zone ko delete karne se iske tables bhi remove ho sakte hain. Continue?',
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
      await _cds.client.from('tables').delete().eq('zone_name', zoneName);
      await _cds.client.from('zones').delete().eq('id', zoneId);
      if (mounted && _selectedZone == zoneName) {
        setState(() => _selectedZone = null);
      }
      _showToast('Zone "$zoneName" deleted', color: Colors.red);
    } catch (e) {
      _showToast('Error: $e', color: Colors.red);
    }
  }

  void _showAddTableDialog(List<String> zoneNames) {
    if (zoneNames.isEmpty) {
      _showToast('Pehle kam se kam ek Zone add karein', color: Colors.orange);
      return;
    }

    String targetZone = zoneNames.contains(_selectedZone)
        ? _selectedZone!
        : zoneNames.first;
    String mode = 'number'; // 'single' | 'number' | 'alpha'

    final singleCtrl = TextEditingController();
    final prefixCtrl = TextEditingController(text: 'Table');
    final startNumCtrl = TextEditingController(text: '1');
    final qtyCtrl = TextEditingController(text: '8');

    final List<String> alphaList = List.generate(
      26,
      (i) => String.fromCharCode(65 + i),
    );
    String startAlpha = 'A';
    String endAlpha = 'H';

    List<String> buildGeneratedNames() {
      final prefix = prefixCtrl.text.trim();
      if (mode == 'single') {
        final clean = singleCtrl.text.trim();
        return clean.isEmpty ? <String>[] : <String>[clean];
      }
      if (mode == 'number') {
        final start = int.tryParse(startNumCtrl.text.trim()) ?? 1;
        final qty = (int.tryParse(qtyCtrl.text.trim()) ?? 0).clamp(0, 100);
        if (qty <= 0) return <String>[];
        return List.generate(
          qty,
          (i) => prefix.isEmpty ? '${start + i}' : '$prefix ${start + i}',
        );
      }
      final sIdx = alphaList.indexOf(startAlpha);
      final eIdx = alphaList.indexOf(endAlpha);
      if (sIdx < 0 || eIdx < 0 || eIdx < sIdx) return <String>[];
      return List.generate(
        eIdx - sIdx + 1,
        (i) => prefix.isEmpty
            ? alphaList[sIdx + i]
            : '$prefix ${alphaList[sIdx + i]}',
      );
    }

    showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (ctx, setStateSB) {
          final preview = buildGeneratedNames();
          final String previewText = preview.isEmpty
              ? 'Valid values dalein'
              : (preview.length <= 4
                    ? preview.join(', ')
                    : '${preview.first}, ${preview[1]} ... ${preview.last} (${preview.length} tables)');

          Widget modePill(String key, String label) {
            final bool selected = mode == key;
            return Expanded(
              child: InkWell(
                onTap: () => setStateSB(() => mode = key),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? const Color(0xFF4318FF)
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: selected
                          ? Colors.white
                          : const Color(0xFF475569),
                    ),
                  ),
                ),
              ),
            );
          }

          return AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Text(
              'Add / Bulk Generate Tables',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                color: Color(0xFF1E293B),
                fontSize: 17,
              ),
            ),
            content: SizedBox(
              width: 400,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: targetZone,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Select Zone',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                      ),
                      items: zoneNames
                          .map(
                            (z) => DropdownMenuItem(value: z, child: Text(z)),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setStateSB(() => targetZone = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        modePill('single', 'Single'),
                        const SizedBox(width: 6),
                        modePill('number', 'Bulk 1–N'),
                        const SizedBox(width: 6),
                        modePill('alpha', 'Bulk A–Z'),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (mode == 'single')
                      TextField(
                        controller: singleCtrl,
                        autofocus: true,
                        onChanged: (_) => setStateSB(() {}),
                        decoration: InputDecoration(
                          labelText: 'Table Name (e.g. Table 1, Cabin 2)',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                        ),
                      )
                    else ...[
                      TextField(
                        controller: prefixCtrl,
                        onChanged: (_) => setStateSB(() {}),
                        decoration: InputDecoration(
                          labelText: 'Prefix (e.g. Table, Cabin, T)',
                          hintText: 'Blank chhod sakte hain',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (mode == 'number')
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: startNumCtrl,
                                keyboardType: TextInputType.number,
                                onChanged: (_) => setStateSB(() {}),
                                decoration: InputDecoration(
                                  labelText: 'Start No.',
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
                                controller: qtyCtrl,
                                keyboardType: TextInputType.number,
                                onChanged: (_) => setStateSB(() {}),
                                decoration: InputDecoration(
                                  labelText: 'Quantity (Max 100)',
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                ),
                              ),
                            ),
                          ],
                        )
                      else
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: startAlpha,
                                decoration: InputDecoration(
                                  labelText: 'From',
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                ),
                                items: alphaList
                                    .map(
                                      (a) => DropdownMenuItem(
                                        value: a,
                                        child: Text(a),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) {
                                  if (v == null) return;
                                  setStateSB(() {
                                    startAlpha = v;
                                    if (alphaList.indexOf(endAlpha) <
                                        alphaList.indexOf(startAlpha)) {
                                      endAlpha = startAlpha;
                                    }
                                  });
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                key: ValueKey('end_$endAlpha'),
                                initialValue: endAlpha,
                                decoration: InputDecoration(
                                  labelText: 'To',
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                ),
                                items: alphaList
                                    .map(
                                      (a) => DropdownMenuItem(
                                        value: a,
                                        child: Text(a),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) {
                                    setStateSB(() => endAlpha = v);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                    ],
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF2FF),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFC7D2FE)),
                      ),
                      child: Text(
                        'Preview: $previewText',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF3730A3),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text(
                  'Cancel',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4318FF),
                  foregroundColor: Colors.white,
                ),
                onPressed: preview.isEmpty
                    ? null
                    : () async {
                        final names = List<String>.from(preview);
                        Navigator.pop(c);
                        try {
                          final existingRows = await _cds.client
                              .from('tables')
                              .select('table_name')
                              .eq('zone_name', targetZone);
                          final Set<String> existing = (existingRows as List)
                              .map(
                                (e) => (e['table_name'] ?? '')
                                    .toString()
                                    .trim()
                                    .toLowerCase(),
                              )
                              .toSet();
                          final List<Map<String, dynamic>> toInsert = names
                              .where(
                                (n) => !existing.contains(
                                  n.trim().toLowerCase(),
                                ),
                              )
                              .map(
                                (n) => {
                                  'table_name': n,
                                  'zone_name': targetZone,
                                },
                              )
                              .toList();
                          if (toInsert.isEmpty) {
                            _showToast(
                              'Yeh sabhi tables "$targetZone" mein pehle se hain',
                              color: Colors.orange,
                            );
                            return;
                          }
                          await _cds.client.from('tables').insert(toInsert);
                          _showToast(
                            '${toInsert.length} table(s) added to $targetZone ✅',
                            color: const Color(0xFF05CD99),
                          );
                        } catch (e) {
                          _showToast('Error: $e', color: Colors.red);
                        }
                      },
                child: Text(
                  preview.length > 1
                      ? 'Create ${preview.length} Tables'
                      : 'Add Table',
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _deleteTable(int tableId, String tableName) async {
    final bool confirm =
        await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            backgroundColor: Colors.white,
            title: Text(
              'Delete "$tableName"?',
              style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.red),
            ),
            content: const Text('Kya aap is table ko floor plan se hatana chahte hain?'),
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
      await _cds.client.from('tables').delete().eq('id', tableId);
      _showToast('Table "$tableName" deleted', color: Colors.red);
    } catch (e) {
      _showToast('Error: $e', color: Colors.red);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List>(
      stream: _zonesStream,
      builder: (context, zoneSnap) {
        final zones = zoneSnap.data ?? [];
        final zoneNames = zones.map((z) => z['zone_name'].toString()).toList();
        final String? activeZone =
            (_selectedZone != null && zoneNames.contains(_selectedZone))
                ? _selectedZone
                : (zoneNames.isNotEmpty ? zoneNames.first : null);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header & Actions
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Floor Plan & Tables',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      Text(
                        'Manage dining zones and table layout',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _showAddZoneDialog,
                        icon: const Icon(Icons.add_location_alt_outlined, size: 16),
                        label: const Text(
                          'ADD ZONE',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF4318FF),
                          side: const BorderSide(color: Color(0xFF4318FF)),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        onPressed: () => _showAddTableDialog(zoneNames),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text(
                          'ADD TABLE',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF4318FF),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Zones Bar
            if (zones.isNotEmpty)
              SizedBox(
                height: 42,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  scrollDirection: Axis.horizontal,
                  itemCount: zones.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final z = zones[idx];
                    final int zId = z['id'] as int;
                    final String zName = z['zone_name'].toString();
                    final bool isSel = zName == activeZone;

                    return GestureDetector(
                      onTap: () => setState(() => _selectedZone = zName),
                      child: Container(
                        padding: const EdgeInsets.only(left: 16, right: 8),
                        decoration: BoxDecoration(
                          color: isSel ? const Color(0xFF4318FF) : Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isSel
                                ? const Color(0xFF4318FF)
                                : Colors.grey.shade300,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              zName,
                              style: TextStyle(
                                color: isSel ? Colors.white : const Color(0xFF334155),
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(width: 4),
                            InkWell(
                              onTap: () => _deleteZone(zId, zName),
                              borderRadius: BorderRadius.circular(12),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  Icons.close,
                                  size: 14,
                                  color: isSel ? Colors.white70 : Colors.redAccent,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),

            const SizedBox(height: 12),

            // Tables Grid
            Expanded(
              child: StreamBuilder<List>(
                stream: _tablesStream,
                builder: (context, tableSnap) {
                  if (!tableSnap.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final allTables = tableSnap.data ?? [];
                  final filtered = activeZone == null
                      ? allTables
                      : allTables
                            .where((t) => t['zone_name']?.toString() == activeZone)
                            .toList();

                  if (filtered.isEmpty) {
                    return Center(
                      child: Text(
                        zones.isEmpty
                            ? 'Pehle ek Zone add karein, phir Tables add karein.'
                            : 'Is zone mein abhi koi table nahi hai.',
                        style: const TextStyle(
                          color: Colors.grey,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    );
                  }

                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final int cols = constraints.maxWidth > 900
                          ? 5
                          : (constraints.maxWidth > 600 ? 3 : 2);

                      return GridView.builder(
                        padding: const EdgeInsets.all(20),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                          childAspectRatio: 1.25,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, idx) {
                          final t = filtered[idx];
                          final int tId = t['id'] as int;
                          final String tName = t['table_name'].toString();
                          final String tZone = (t['zone_name'] ?? '').toString();

                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.grey.shade200),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Icon(
                                      Icons.table_restaurant_rounded,
                                      color: Color(0xFF4318FF),
                                      size: 24,
                                    ),
                                    InkWell(
                                      onTap: () => _deleteTable(tId, tName),
                                      borderRadius: BorderRadius.circular(8),
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          color: Colors.red.shade50,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: const Icon(
                                          Icons.delete_outline,
                                          size: 16,
                                          color: Colors.red,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  tName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFF1E293B),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    tZone,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                              ],
                            ),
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
      },
    );
  }
}