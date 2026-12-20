// File: lib/screens/admin/staff_tab.dart
import 'package:flutter/material.dart';
import '../../services/database_service.dart';

class StaffTab extends StatefulWidget {
  const StaffTab({super.key});

  @override
  State<StaffTab> createState() => _StaffTabState();
}

class _StaffTabState extends State<StaffTab> {
  final CDSEngine _cds = CDSEngine.instance;
  late Stream<List<Map<String, dynamic>>> _staffStream;
  late Stream<List<Map<String, dynamic>>> _kitchensStream;

  @override
  void initState() {
    super.initState();
    _staffStream = _cds.client
        .from('staff')
        .stream(primaryKey: ['id'])
        .order('id', ascending: true);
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

  void _showStaffDialog({
    Map<String, dynamic>? existing,
    required List<String> kitchenOptions,
  }) {
    final bool isEdit = existing != null;
    final nameCtrl = TextEditingController(
      text: (existing?['username'] ?? existing?['name'] ?? '').toString(),
    );
    final pinCtrl = TextEditingController(
      text: (existing?['pin'] ?? existing?['password'] ?? '').toString(),
    );

    final List<String> roles = ['Admin', 'Counter', 'Waiter', 'Kitchen'];
    String selectedRole = (existing?['role'] ?? 'Waiter').toString();
    if (!roles.contains(selectedRole)) roles.add(selectedRole);

    final List<String> sections = {
      'All',
      'General',
      ...kitchenOptions,
    }.toList();
    String selectedSection =
        (existing?['section'] ?? existing?['kitchen_name'] ?? 'All').toString();
    if (!sections.contains(selectedSection)) sections.add(selectedSection);

    showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (ctx, setStateSB) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            isEdit ? 'Edit Staff Member' : 'Add Staff Member',
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              color: Color(0xFF1E293B),
            ),
          ),
          content: SizedBox(
            width: 380,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Staff Name / Username',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pinCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Login PIN / Password',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedRole,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Role',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                    ),
                    items: roles
                        .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setStateSB(() => selectedRole = v);
                    },
                  ),
                  if (selectedRole == 'Kitchen') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedSection,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Assigned Kitchen Section',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                      ),
                      items: sections
                          .map(
                            (s) => DropdownMenuItem(value: s, child: Text(s)),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setStateSB(() => selectedSection = v);
                      },
                    ),
                  ],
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
                final username = nameCtrl.text.trim();
                final pin = pinCtrl.text.trim();
                if (username.isEmpty || pin.isEmpty) {
                  _showToast(
                    'Username aur PIN dono zaroori hain',
                    color: Colors.orange,
                  );
                  return;
                }
                Navigator.pop(c);
                try {
                  final payload = {
                    'username': username,
                    'pin': pin,
                    'role': selectedRole,
                    'section': selectedRole == 'Kitchen'
                        ? selectedSection
                        : 'All',
                  };

                  if (isEdit) {
                    await _cds.client
                        .from('staff')
                        .update(payload)
                        .eq('id', existing['id']);
                    _showToast('Staff updated ✅', color: const Color(0xFF05CD99));
                  } else {
                    await _cds.client.from('staff').insert(payload);
                    _showToast('Staff added ✅', color: const Color(0xFF05CD99));
                  }
                } catch (e) {
                  _showToast('Error: $e', color: Colors.red);
                }
              },
              child: Text(isEdit ? 'Save Changes' : 'Add Staff'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteStaff(int id, String name) async {
    final bool confirm =
        await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            backgroundColor: Colors.white,
            title: Text(
              'Remove "$name"?',
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                color: Colors.red,
              ),
            ),
            content: const Text(
              'Kya aap is staff member ka login access hatana chahte hain?',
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
                child: const Text('Remove'),
              ),
            ],
          ),
        ) ??
        false;

    if (!confirm) return;
    try {
      await _cds.client.from('staff').delete().eq('id', id);
      _showToast('Staff removed', color: Colors.red);
    } catch (e) {
      _showToast('Error: $e', color: Colors.red);
    }
  }

  Color _roleColor(String role) {
    switch (role) {
      case 'Admin':
        return const Color(0xFF4318FF);
      case 'Counter':
        return const Color(0xFF05CD99);
      case 'Kitchen':
        return Colors.orange.shade700;
      default:
        return Colors.blue.shade700;
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _kitchensStream,
      builder: (context, kSnap) {
        final kitchenOptions = (kSnap.data ?? [])
            .map((k) => (k['kitchen_name'] ?? k['name'] ?? '').toString())
            .where((k) => k.isNotEmpty)
            .toList();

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
                          'Staff & Access Control',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                        Text(
                          'Manage logins, PINs & kitchen roles',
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
                    onPressed: () =>
                        _showStaffDialog(kitchenOptions: kitchenOptions),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                    label: const Text(
                      'ADD STAFF',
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
            Expanded(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                stream: _staffStream,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final staffList = snapshot.data ?? [];
                  if (staffList.isEmpty) {
                    return const Center(
                      child: Text(
                        'Abhi koi staff member add nahi hua hai.',
                        style: TextStyle(
                          color: Colors.grey,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                    itemCount: staffList.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, idx) {
                      final s = staffList[idx];
                      final int id = s['id'] as int;
                      final String username =
                          (s['username'] ?? s['name'] ?? 'Staff').toString();
                      final String role = (s['role'] ?? 'Waiter').toString();
                      final String pin =
                          (s['pin'] ?? s['password'] ?? '****').toString();
                      final String section = (s['section'] ?? '').toString();
                      final Color rColor = _roleColor(role);

                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 20,
                              backgroundColor: rColor.withValues(alpha: 0.12),
                              child: Text(
                                username.isNotEmpty
                                    ? username[0].toUpperCase()
                                    : 'S',
                                style: TextStyle(
                                  color: rColor,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    username,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFF1E293B),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: rColor.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Text(
                                          role.toUpperCase(),
                                          style: TextStyle(
                                            color: rColor,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                      if (role == 'Kitchen' &&
                                          section.isNotEmpty)
                                        Text(
                                          'Section: $section',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF64748B),
                                          ),
                                        ),
                                      Text(
                                        'PIN: $pin',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF94A3B8),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.edit_outlined,
                                color: Color(0xFF4318FF),
                                size: 20,
                              ),
                              onPressed: () => _showStaffDialog(
                                existing: s,
                                kitchenOptions: kitchenOptions,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.delete_outline,
                                color: Colors.redAccent,
                                size: 20,
                              ),
                              onPressed: () => _deleteStaff(id, username),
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
      },
    );
  }
}