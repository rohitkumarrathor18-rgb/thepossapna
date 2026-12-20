// File: lib/screens/admin/kitchens_tab.dart
import 'package:flutter/material.dart';
import '../../services/database_service.dart';

class KitchensTab extends StatefulWidget {
  const KitchensTab({super.key});

  @override
  State<KitchensTab> createState() => _KitchensTabState();
}

class _KitchensTabState extends State<KitchensTab> {
  final CDSEngine _cds = CDSEngine.instance;
  late Stream<List> _kitchensStream;

  @override
  void initState() {
    super.initState();
    _kitchensStream = _cds.client
        .from('kitchens')
        .stream(primaryKey: ['id'])
        .order('id', ascending: true);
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

  void _showAddKitchenDialog() {
    String kitchenName = '';
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Add Kitchen Section',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            color: Color(0xFF1E293B),
          ),
        ),
        content: TextField(
          autofocus: true,
          onChanged: (v) => kitchenName = v,
          decoration: InputDecoration(
            labelText: 'Kitchen Name (e.g. Juice Bar, Fast Food)',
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
              final clean = kitchenName.trim();
              if (clean.isEmpty) return;
              Navigator.pop(c);
              try {
                await _cds.client.from('kitchens').insert({
                  'kitchen_name': clean,
                });
                _showToast(
                  'Kitchen "$clean" added ✅',
                  color: const Color(0xFF05CD99),
                );
              } catch (e) {
                _showToast('Error: $e', color: Colors.red);
              }
            },
            child: const Text('Add Kitchen'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteKitchen(int id, String name) async {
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
              'Kya aap is kitchen section ko remove karna chahte hain?',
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
      await _cds.client.from('kitchens').delete().eq('id', id);
      _showToast('Kitchen "$name" deleted', color: Colors.red);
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
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Kitchen Sections (KDS)',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    Text(
                      'Configure KOT routing stations',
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
                onPressed: _showAddKitchenDialog,
                icon: const Icon(Icons.add, size: 16),
                label: const Text(
                  'ADD KITCHEN',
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
        Expanded(
          child: StreamBuilder<List>(
            stream: _kitchensStream,
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final kitchens = snapshot.data ?? [];
              if (kitchens.isEmpty) {
                return const Center(
                  child: Text(
                    'Abhi koi kitchen section add nahi hua hai.',
                    style: TextStyle(
                      color: Colors.grey,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                itemCount: kitchens.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, idx) {
                  final k = kitchens[idx];
                  final int id = k['id'] as int;
                  final String name =
                      (k['kitchen_name'] ?? k['name'] ?? 'Kitchen').toString();

                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.soup_kitchen_rounded,
                            color: Colors.orange.shade700,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF1E293B),
                                ),
                              ),
                              const Text(
                                'Active KOT Display Station',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.redAccent,
                          ),
                          onPressed: () => _deleteKitchen(id, name),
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