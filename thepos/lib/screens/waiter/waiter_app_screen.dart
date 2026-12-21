import '../shared/addon_picker_dialog.dart';
// File: lib/screens/waiter/waiter_app_screen.dart
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/database_service.dart';
import '../../utils/helpers.dart';
import '../splash_screen.dart';

import 'waiter_top_nav.dart';
import 'waiter_floor_plan.dart';
import 'waiter_menu_view.dart';
import 'waiter_cart_bottom_sheet.dart';
import 'waiter_active_table.dart';

class WaiterAppScreen extends StatefulWidget {
  const WaiterAppScreen({super.key});

  @override
  State<WaiterAppScreen> createState() => _WaiterAppScreenState();
}

class _WaiterAppScreenState extends State<WaiterAppScreen> {
  final CDSEngine _cds = CDSEngine.instance;

  late Stream<List<Map<String, dynamic>>> _menuStream;
  late Stream<List<Map<String, dynamic>>> _ordersStream;
  late Stream<List<Map<String, dynamic>>> _zonesStream;
  late Stream<List<Map<String, dynamic>>> _tablesStream;
  
  StreamSubscription? _ordersSub;

  String _staffName = 'Waiter';
  String _shopName = 'THE POS';

  int _activeTabIndex = 0; // 0 = Tables, 1 = Menu, 2 = Active
  int _activeTablesCount = 0;

  String? _selectedZone;
  String? _selectedSessionId;
  String? _selectedTable;

  String _selectedCategory = 'All';
  String _menuSearchQuery = '';
  final TextEditingController _menuSearchController = TextEditingController();

  final List<Map<String, dynamic>> _cartList = [];
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _loadStaffInfo();
    _syncData();
  }

  Future<void> _loadStaffInfo() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _staffName = prefs.getString('saved_username') ?? 'Waiter';
    });
  }

  void _syncData() {
    _ordersSub?.cancel();

    _cds.getShopSettings().then((settings) {
      if (mounted) {
        setState(() {
          _shopName = settings['shop_name'] ?? 'THE POS';
        });
      }
    });

    setState(() {
      _zonesStream = _cds.streamZones();
      _tablesStream = _cds.streamTables();
      _ordersStream = _cds.streamActiveOrders();
      _menuStream = _cds.streamMenu();
    });

    _ordersSub = _ordersStream.listen((orders) {
      if (!mounted) return;
      final Set<String> activeSessions = {};
      for (final o in orders) {
        final oStatus = (o['status'] ?? '').toString().toUpperCase();
        if (oStatus == 'PAID' || oStatus == 'COMPLETED' || oStatus == 'CANCELLED') {
          continue;
        }
        final oType = (o['order_type'] ?? '').toString().trim();
        final items = List.from(o['items_detail'] ?? []);
        final hasActiveItem = items.any(
          (it) => it is Map && (it['status'] ?? '').toString().toUpperCase() != 'CANCELLED',
        );
        if (!hasActiveItem) continue;

        final rawSid = (o['session_id'] ?? '').toString().trim();
        final sId = rawSid.isNotEmpty ? rawSid : oType;
        if (sId.isNotEmpty) activeSessions.add(sId);
      }
      if (activeSessions.length != _activeTablesCount) {
        setState(() => _activeTablesCount = activeSessions.length);
      }
    });
  }

  @override
  void dispose() {
    _ordersSub?.cancel();
    _menuSearchController.dispose();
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

  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('saved_role');
    await prefs.remove('saved_username');
    await prefs.remove('saved_section');
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const StaffLoginScreen()),
    );
  }

  // Helper: 0 -> A, 1 -> B, 2 -> C ... (Matches Counter POS)
  String _getSplitSuffix(int index) {
    String suffix = '';
    int n = index;
    while (n >= 0) {
      suffix = String.fromCharCode(65 + (n % 26)) + suffix;
      n = (n ~/ 26) - 1;
    }
    return suffix;
  }

  Future<void> _onTableTap(int physicalTableId, String tableName) async {
    try {
      final cached = _cds.cachedOpenSessions;
      List<Map<String, dynamic>> sessions = cached == null
          ? <Map<String, dynamic>>[]
          : cached
              .where((s) =>
                  int.tryParse((s['physical_table_id'] ?? '').toString()) == physicalTableId &&
                  (s['status'] ?? 'OPEN').toString().toUpperCase() == 'OPEN')
              .map((e) => Map<String, dynamic>.from(e))
              .toList();

      if (sessions.isEmpty) {
        final result = await _cds.client
            .from('table_sessions')
            .select('id, session_label, physical_table_id, opened_at')
            .eq('physical_table_id', physicalTableId)
            .eq('status', 'OPEN')
            .order('opened_at', ascending: true);

        if (!mounted) return;

        sessions = List<Map<String, dynamic>>.from(
          (result as List).map((e) => Map<String, dynamic>.from(e)),
        );
      }
Map<String, dynamic>? chosen;

      if (sessions.isEmpty) {
        chosen = await _cds.createTableSession(
          physicalTableId: physicalTableId,
          openedBy: _staffName,
        );
      } else if (sessions.length == 1) {
        chosen = sessions.first;
      } else {
        chosen = await showDialog(
          context: context,
          // ignore: avoid_types_as_parameter_names
          builder: (dialogCtx) => AlertDialog(
            backgroundColor: Colors.white,
            title: Text(
              '$tableName - Select Bill',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
            content: SizedBox(
              width: 320,
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: sessions.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (_, idx) {
                  final s = sessions[idx];
                  return ListTile(
                    leading: const Icon(
                      Icons.table_restaurant,
                      color: Color(0xFF4318FF),
                    ),
                    title: Text(
                      s['session_label'].toString(),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    onTap: () => Navigator.pop(dialogCtx, s),
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Cancel'),
              ),
            ],
          ),
        );
      }

      if (!mounted || chosen == null) return;

      setState(() {
        _selectedSessionId = chosen!['id'].toString();
        _selectedTable = chosen['session_label'].toString();
        _cartList.clear();
        _activeTabIndex = 1; // Directly open Menu
      });
    } catch (e) {
      _showToast('Table open nahi hua: $e', color: Colors.red);
    }
  }

  Future<void> _splitSession(String sessionId, String currentLabel) async {
    try {
      final sessionData = await _cds.client
          .from('table_sessions')
          .select('physical_table_id')
          .eq('id', sessionId)
          .maybeSingle();

      final int? physicalTableId = sessionData?['physical_table_id'] as int?;
      if (physicalTableId == null) {
        _showToast('Is table ko split nahi kar sakte', color: Colors.orange);
        return;
      }

      final tableData = await _cds.client
          .from('tables')
          .select('table_name')
          .eq('id', physicalTableId)
          .maybeSingle();

      final String baseTableName =
          tableData?['table_name']?.toString() ?? currentLabel;

      final openSessions = await _cds.client
          .from('table_sessions')
          .select('session_label')
          .eq('physical_table_id', physicalTableId)
          .eq('status', 'OPEN');

      final existingLabels =
          (openSessions as List).map((e) => e['session_label'].toString()).toSet();

      int suffixIdx = 0;
      String newLabel = '$baseTableName${_getSplitSuffix(suffixIdx)}';
      while (existingLabels.contains(newLabel)) {
        suffixIdx++;
        newLabel = '$baseTableName${_getSplitSuffix(suffixIdx)}';
      }

      final newSession = await _cds.createTableSession(
        physicalTableId: physicalTableId,
        openedBy: _staffName,
        createNew: true,
      );

      final String newSessionId = newSession['id'].toString();
      await _cds.client
          .from('table_sessions')
          .update({'session_label': newLabel})
          .eq('id', newSessionId);

      if (!mounted) return;

      setState(() {
        _selectedSessionId = newSessionId;
        _selectedTable = newLabel;
        _cartList.clear();
        _activeTabIndex = 1; // Open Menu for new split
      });

      _showToast('Split created: $newLabel', color: Colors.orange.shade800);
    } catch (e) {
      _showToast('Split error: $e', color: Colors.red);
    }
  }

  void _addQuickCartItem({
    required String itemName,
    required int price,
    bool isParcel = false,
    String note = '',
    String kitchenName = 'Counter',
  }) {
    setState(() {
      final existingIdx = _cartList.indexWhere(
        (e) =>
            e['item']['item_name'] == itemName &&
            e['item']['price'] == price &&
            (e['is_parcel'] == true) == isParcel &&
            (e['note'] ?? '') == note,
      );
      if (existingIdx != -1) {
        _cartList[existingIdx]['quantity']++;
      } else {
        _cartList.add({
          'item': {
            'id': DateTime.now().millisecondsSinceEpoch,
            'item_name': itemName,
            'price': price,
            'kitchen_name': kitchenName,
          },
          'quantity': 1,
          'is_parcel': isParcel,
          'note': note,
        });
      }
    });
  }

  Future<void> _showTransferTableDialog(String currentTable) async {
    try {
      final tablesData = await _cds.client
          .from('tables')
          .select('id, table_name, zone_name')
          .order('id', ascending: true);

      final activeOrdersData = await _cds.client
          .from('orders')
          .select('order_type, status, items_detail')
          .neq('status', 'COMPLETED')
          .neq('status', 'CANCELLED')
          .neq('status', 'PAID');

      if (!mounted) return;

      final List<Map<String, dynamic>> allTables = (tablesData as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .where(
            (t) =>
                (t['table_name'] ?? '').toString().trim().toLowerCase() !=
                currentTable.trim().toLowerCase(),
          )
          .toList();

      final Set<String> runningTables = {};
      for (final o in (activeOrdersData as List)) {
        final items = List.from((o['items_detail'] as List?) ?? []);
        final hasActive = items.any(
          (it) =>
              it is Map &&
              (it['status'] ?? '').toString().toUpperCase() != 'CANCELLED',
        );
        if (!hasActive) continue;
        final oType = (o['order_type'] ?? '').toString().trim().toLowerCase();
        if (oType.isNotEmpty) runningTables.add(oType);
      }

      Future<void> executeTransfer(String targetLabel) async {
        try {
          final dynamic res = await _cds.transferTable(
            currentTable,
            targetLabel,
          );
          final String? newSid = res?.toString();
          if (!mounted) return;
          if (_selectedTable?.trim().toLowerCase() ==
              currentTable.trim().toLowerCase()) {
            setState(() {
              _selectedTable = targetLabel;
              if (newSid != null && newSid.isNotEmpty) {
                _selectedSessionId = newSid;
              }
            });
          }
          _showToast(
            '$currentTable shifted to $targetLabel',
            color: Colors.green,
          );
        } catch (e) {
          if (mounted) {
            _showToast('Table shift error: $e', color: Colors.red);
          }
        }
      }

      await showDialog(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'Shift $currentTable',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
          ),
          content: SizedBox(
            width: double.maxFinite,
            height: 360,
            child: allTables.isEmpty
                ? const Center(child: Text('Koi aur table available nahi hai'))
                : ListView.separated(
                    itemCount: allTables.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (ctx, i) {
                      final t = allTables[i];
                      final String tName = (t['table_name'] ?? '').toString();
                      final String zName = (t['zone_name'] ?? '').toString();
                      final bool isRunning = runningTables.contains(
                        tName.trim().toLowerCase(),
                      );
                      return ListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        leading: Icon(
                          Icons.table_restaurant_rounded,
                          color: isRunning
                              ? Colors.orange.shade700
                              : const Color(0xFF05CD99),
                          size: 20,
                        ),
                        title: Text(
                          tName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: zName.isNotEmpty
                            ? Text(
                                zName,
                                style: const TextStyle(fontSize: 11),
                              )
                            : null,
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: isRunning
                                ? Colors.orange.shade50
                                : const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            isRunning ? 'Running' : 'Available',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: isRunning
                                  ? Colors.orange.shade800
                                  : const Color(0xFF059669),
                            ),
                          ),
                        ),
                        onTap: () async {
                          Navigator.pop(dialogCtx);
                          if (!isRunning) {
                            await executeTransfer(tName);
                            return;
                          }
                          if (!mounted) return;
                          showDialog(
                            context: context,
                            builder: (mCtx) => AlertDialog(
                              backgroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              title: Text(
                                '$tName Already Running',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              content: Text(
                                '$tName par pehle se order chal raha hai. Kya aap $currentTable ko Merge karna chahte hain ya Split banana chahte hain?',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(mCtx),
                                  child: const Text(
                                    'Cancel',
                                    style: TextStyle(color: Colors.grey),
                                  ),
                                ),
                                OutlinedButton(
                                  onPressed: () async {
                                    Navigator.pop(mCtx);
                                    int splitIdx = 0;
                                    String splitName =
                                        '$tName (${_getSplitSuffix(splitIdx)})';
                                    while (runningTables.contains(
                                      splitName.trim().toLowerCase(),
                                    )) {
                                      splitIdx++;
                                      splitName =
                                          '$tName (${_getSplitSuffix(splitIdx)})';
                                    }
                                    await executeTransfer(splitName);
                                  },
                                  child: const Text('Split Table'),
                                ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF4318FF),
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: () async {
                                    Navigator.pop(mCtx);
                                    await executeTransfer(tName);
                                  },
                                  child: const Text('Merge Tables'),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        _showToast('Tables load nahi hui: $e', color: Colors.red);
      }
    }
  }

  Future<void> _createWaiterTakeaway() async {
    try {
      final session = await _cds.createTakeawaySession(openedBy: _staffName);
      if (!mounted) return;
      final sid = session['id'].toString();
      final label = session['session_label'].toString();
      setState(() {
        _selectedSessionId = sid;
        _selectedTable = label;
        _cartList.clear();
        _activeTabIndex = 1;
      });
      _showToast('Started $label');
    } catch (e) {
      if (mounted) _showToast('Takeaway error: $e', color: Colors.red);
    }
  }

  Future<void> _submitWaiterDirectServed({
    required String itemName,
    required int price,
    required bool isParcel,
    required String note,
  }) async {
    if (_selectedSessionId == null || _selectedTable == null) {
      _showToast('Pehle table ya takeaway select karein', color: Colors.orange.shade800);
      return;
    }
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final uid = (10000 + Random().nextInt(90000)).toString();
    try {
      await _cds.createKOT(
        sessionId: _selectedSessionId!,
        orderType: _selectedTable!,
        items: [
          {
            'uid': uid,
            'added_at': nowIso,
            'item_name': itemName,
            'price': price,
            'qty': 1,
            'kitchen_name': 'Counter',
            'status': 'SERVED',
            'is_parcel': isParcel,
            'note': note,
          },
        ],
        totalAmount: price,
        staffName: _staffName,
        createdBy: _staffName,
      );
      if (!mounted) return;
      _showToast('$itemName added to bill (SERVED)');
    } catch (e) {
      if (mounted) _showToast('Error: $e', color: Colors.red);
    }
  }

  void _showWaterBottleDialog() {
    final bool isParcel = _selectedTable?.startsWith('Takeaway') ?? false;
    Widget buildBottleRow(String label, String itemName, int price) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.water_drop, color: Colors.blue, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      _submitWaiterDirectServed(
                        itemName: itemName,
                        price: price,
                        isParcel: isParcel,
                        note: '',
                      );
                    },
                    icon: const Icon(Icons.check_circle_outline, size: 16),
                    label: const Text('SERVE', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade600,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      _addQuickCartItem(
                        itemName: itemName,
                        price: price,
                        isParcel: isParcel,
                      );
                      Navigator.pop(context);
                      _showToast('$itemName added to KOT cart');
                    },
                    icon: const Icon(Icons.send, size: 15),
                    label: const Text('SEND KOT', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1E293B),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.all(16),
        title: const Text(
          'Select Water Bottle',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            buildBottleRow('Water Bottle (Half Ltr) - ₹10', 'Water (Half Ltr)', 10),
            const Divider(height: 20),
            buildBottleRow('Water Bottle (1 Ltr) - ₹20', 'Water (1 Ltr)', 20),
          ],
        ),
      ),
    );
  }

  void _addLeftoverPacking() {
    _addQuickCartItem(
      itemName: 'Leftover Packing',
      price: 10,
      isParcel: true,
    );
    _showToast('Leftover Packing (₹10) added', color: Colors.orange.shade800);
  }

  void _showCustomItemDialog() {
    String name = '';
    String priceStr = '';
    final bool isParcel = _selectedTable?.startsWith('Takeaway') ?? false;
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.all(16),
        title: const Text(
          'Add Custom Item',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Color(0xFF2B3674),
          ),
        ),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  autofocus: true,
                  onChanged: (v) => name = v,
                  decoration: InputDecoration(
                    labelText: 'Item Name',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor: const Color(0xFFF1F5F9),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  onChanged: (v) => priceStr = v,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Price (₹)',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor: const Color(0xFFF1F5F9),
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
              style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4318FF),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              if (name.trim().isNotEmpty) {
                _addQuickCartItem(
                  itemName: name.trim(),
                  price: int.tryParse(priceStr) ?? 0,
                  isParcel: isParcel,
                  note: 'Custom Item',
                );
                Navigator.pop(c);
                _showToast('${name.trim()} added');
              }
            },
            child: const Text('Send KOT'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green.shade700, foregroundColor: Colors.white),
            onPressed: () {
              if (name.trim().isNotEmpty) {
                final n = name.trim();
                final p = int.tryParse(priceStr) ?? 0;
                Navigator.pop(c);
                _submitWaiterDirectServed(itemName: n, price: p, isParcel: isParcel, note: 'Custom Item');
              }
            },
            child: const Text('Served'),
          ),
        ],
      ),
    );
  }

  void _addToCart(Map<String, dynamic> item) {
    final String tbl = (_selectedTable ?? '').trim().toLowerCase();
    final bool defaultParcel =
        tbl.startsWith('takeaway') || tbl.startsWith('parcel');
    setState(() {
      final idx = _cartList.indexWhere(
        (e) =>
            e['item']['id'] == item['id'] &&
            e['is_parcel'] == defaultParcel &&
            (e['note'] == null || e['note'] == ''),
      );
      if (idx >= 0) {
        _cartList[idx]['quantity']++;
      } else {
        _cartList.add({
          'item': Map<String, dynamic>.from(item),
          'quantity': 1,
          'is_parcel': defaultParcel,
          'note': '',
        });
      }
    });
  }

  void _decrementFromCart(int itemId) {
    setState(() {
      final idx = _cartList.lastIndexWhere((e) => e['item']['id'] == itemId);
      if (idx >= 0) {
        if (_cartList[idx]['quantity'] > 1) {
          _cartList[idx]['quantity']--;
        } else {
          _cartList.removeAt(idx);
        }
      }
    });
  }

  void _editCartNote(int idx, StateSetter? sheetSetState) {
    String note = (_cartList[idx]['note'] ?? '').toString();
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text(
          'Item Note',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: TextField(
          autofocus: true,
          controller: TextEditingController(text: note),
          onChanged: (v) => note = v,
          decoration: InputDecoration(
            hintText: 'e.g. Jain, Less Spicy...',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            filled: true,
            fillColor: const Color(0xFFF1F5F9),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4318FF),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              setState(() => _cartList[idx]['note'] = note.trim());
              sheetSetState?.call(() {});
              Navigator.pop(c);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _sendKOT(int cartTotal, {bool closeSheet = false}) async {
    if (_isSending || _cartList.isEmpty) return;

    if (_selectedSessionId == null || _selectedTable == null) {
      _showToast('Pehle table select karein', color: Colors.orange);
      return;
    }

    // Instant synchronous lock so double taps can never duplicate KOT
    _isSending = true;
    final cartSnapshot = List<Map<String, dynamic>>.from(_cartList);
    setState(() {
      _cartList.clear();
    });

    if (closeSheet && mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }

    try {
      final String currentTime = DateTime.now().toUtc().toIso8601String();
      final String tblLower = (_selectedTable ?? '').trim().toLowerCase();
      final bool isTakeawayOrder =
          tblLower.startsWith('takeaway') || tblLower.startsWith('parcel');
      final List<Map<String, dynamic>> itemsFormatted = cartSnapshot.map((v) {
        final bool isCounter = v['item']['kitchen_name'] == 'Counter';
        final String uniqueId = (10000 + Random().nextInt(90000)).toString();
        return {
          'uid': uniqueId,
          'added_at': currentTime,
          'item_name': v['item']['item_name'],
          'price': calculateItemPrice(v['item'], v['note'] ?? ''),
          'qty': v['quantity'],
          'kitchen_name': v['item']['kitchen_name'] ?? 'General',
          'status': isCounter ? 'READY' : 'PENDING',
          'is_parcel': isTakeawayOrder ? true : (v['is_parcel'] == true),
          'note': v['note'] ?? '',
        };
      }).toList();

      final int orderId = await _cds.createKOT(
        sessionId: _selectedSessionId!,
        orderType: _selectedTable!,
        items: itemsFormatted,
        totalAmount: cartTotal,
        staffName: _staffName,
        createdBy: _staffName,
      );

      if (!mounted) return;
      setState(() => _activeTabIndex = 2); // Jump to Active tab to track status
      _showToast(
        'KOT #$orderId sent for $_selectedTable 🚀',
        color: const Color(0xFF05CD99),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _cartList.addAll(cartSnapshot));
        _showToast('KOT Error: $e', color: Colors.red);
      }
    } finally {
      _isSending = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _pickCartAddons(int idx, StateSetter sheetSetState) async {
    if (idx < 0 || idx >= _cartList.length) return;
    final entry = _cartList[idx];
    final item = Map<String, dynamic>.from(entry['item'] as Map);
    final updatedNote = await AddonPickerDialog.show(
      context,
      item: item,
      currentNote: (entry['note'] ?? '').toString(),
    );
    if (updatedNote != null && mounted) {
      setState(() {
        _cartList[idx]['note'] = updatedNote;
      });
      sheetSetState(() {});
    }
  }

  void _openCartBottomSheet() {
    if (_selectedTable == null) {
      _showToast('Pehle table select karein', color: Colors.orange);
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(
        builder: (ctx, sheetSetState) {
          return WaiterCartBottomSheet(
            tableName: _selectedTable!,
            cartList: _cartList,
            isSending: _isSending,
            onUpdateQty: (idx, newQty) {
              setState(() {
                if (newQty > 0) {
                  _cartList[idx]['quantity'] = newQty;
                } else {
                  _cartList.removeAt(idx);
                }
              });
              sheetSetState(() {});
            },
            onToggleParcel: (idx) {
              setState(() {
                _cartList[idx]['is_parcel'] = !(_cartList[idx]['is_parcel'] == true);
              });
              sheetSetState(() {});
            },
            onEditNote: (idx) => _editCartNote(idx, sheetSetState),
            onPickAddons: (idx) => _pickCartAddons(idx, sheetSetState),
            onClearCart: () {
              setState(() => _cartList.clear());
              sheetSetState(() {});
            },
            onSendKOT: (total) => _sendKOT(total, closeSheet: true),
          );
        },
      ),
    );
  }

  int get _cartItemCount {
    int count = 0;
    for (final e in _cartList) {
      count += (e['quantity'] as int);
    }
    return count;
  }

  int get _cartTotal {
    int total = 0;
    for (final e in _cartList) {
      total += calculateItemPrice(e['item'], e['note'] ?? '') *
          (e['quantity'] as int);
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Column(
          children: [
            WaiterTopNav(
              staffName: _staffName,
              shopName: _shopName,
              activeTabIndex: _activeTabIndex,
              cartCount: _cartItemCount,
              activeTablesCount: _activeTablesCount,
              onTabChanged: (idx) => setState(() => _activeTabIndex = idx),
              onOpenCart: _openCartBottomSheet,
              onSync: _syncData,
              onLogout: _logout,
            ),
            Expanded(
              child: IndexedStack(
                index: _activeTabIndex,
                children: [
                  WaiterFloorPlan(
                    zonesStream: _zonesStream,
                    tablesStream: _tablesStream,
                    ordersStream: _ordersStream,
                    selectedZone: _selectedZone,
                    activeTableLabel: _selectedTable,
                    onZoneSelected: (z) => setState(() => _selectedZone = z),
                    onTableTap: _onTableTap,
                    onNewTakeaway: _createWaiterTakeaway,
                  ),
                  WaiterMenuView(
                    menuStream: _menuStream,
                    selectedTable: _selectedTable,
                    selectedCategory: _selectedCategory,
                    searchQuery: _menuSearchQuery,
                    searchController: _menuSearchController,
                    cartList: _cartList,
                    onSearchChanged: (val) =>
                        setState(() => _menuSearchQuery = val.toLowerCase()),
                    onClearSearch: () {
                      _menuSearchController.clear();
                      setState(() => _menuSearchQuery = '');
                    },
                    onCategorySelected: (cat) =>
                        setState(() => _selectedCategory = cat),
                    onAddToCart: _addToCart,
                    onDecrementFromCart: _decrementFromCart,
                    onSelectTableTap: () => setState(() => _activeTabIndex = 0),
                    onWaterTap: _showWaterBottleDialog,
                    onLeftoverTap: _addLeftoverPacking,
                    onCustomOrderTap: _showCustomItemDialog,
                  ),
                  WaiterActiveTable(
                    ordersStream: _ordersStream,
                    selectedSessionId: _selectedSessionId,
                    onAddMore: (sessionId, tableName) {
                      setState(() {
                        _selectedSessionId = sessionId.isEmpty ? null : sessionId;
                        _selectedTable = tableName;
                        _cartList.clear();
                        _activeTabIndex = 1;
                      });
                    },
                    onSplitSession: _splitSession,
                    onTransferTable: _showTransferTableDialog,
                    onRequestBill: (tableName) async {
                      await _cds.markTableDone(tableName);
                      _showToast(
                        'Bill requested for $tableName',
                        color: Colors.orange.shade800,
                      );
                    },
                    onUpdateItemStatus:
                        (orderId, items, idx, nextStatus, total, orderStatus) {
                          _cds.updateKitchenItemStatus(
                            orderId,
                            items,
                            idx,
                            nextStatus,
                            total,
                            orderStatus,
                          );
                        },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _cartList.isNotEmpty
          ? SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 12,
                      offset: const Offset(0, -3),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: _openCartBottomSheet,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$_selectedTable • $_cartItemCount items',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF64748B),
                              ),
                            ),
                            Text(
                              '₹$_cartTotal',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: _openCartBottomSheet,
                      icon: const Icon(
                        Icons.shopping_bag_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                      label: const Text(
                        'VIEW CART',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF4318FF),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }
}
