import '../shared/addon_picker_dialog.dart';
import 'qr_orders_panel.dart';
// File: lib/screens/counter/counter_pos_screen.dart
import 'dart:async';
import 'dart:core';
import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/database_service.dart';
import '../../services/notification_service.dart';
import '../../utils/helpers.dart';
import '../kitchen_kds_screen.dart' as kds;
import '../splash_screen.dart';

import 'menu_view.dart';
import 'notepad_view.dart';
import 'right_sidebar.dart';
import 'tables_view.dart';
import 'topnav.dart';



class CounterPosScreen extends StatefulWidget {
  const CounterPosScreen({super.key});
  @override
  State<CounterPosScreen> createState() => _CounterPosScreenState();
}

class _CounterPosScreenState extends State<CounterPosScreen> {
  final CDSEngine _cds = CDSEngine.instance;
  final String _localDeviceId = 'dev_${DateTime.now().microsecondsSinceEpoch}_${Random().nextInt(99999)}';
  bool _isDirectBillMode = false;
  bool _isOwnerGuestOrder = false;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  late Stream<List<Map<String, dynamic>>> _menuStream;
  late Stream<List<Map<String, dynamic>>> _ordersStream;
  late Stream<List<Map<String, dynamic>>> _zonesStream;
  late Stream<List<Map<String, dynamic>>> _tablesStream;
  late Stream<List<Map<String, dynamic>>> _openSessionsStream;
  late Stream<List<Map<String, dynamic>>> _sessionOrdersStream;

  bool _isMenuMode = false;
  bool _isNotepadMode = false;
  bool _returnToNotepad = false;
  bool _isSending = false;
  bool _isSelectingTable = false;
  bool _isSettling = false;
  bool _isPaying = false;
  bool _showMobileSearch = false;

  int _notepadMobileTabIndex = 0;
  String _staffName = '';
  String _shopName = 'THE POS';
  String _shopUpiId = '';

  String? _selectedArea;
  String? _selectedTable;
  String? _selectedSessionId;
  String? _highlightedTable;
  String _selectedMenuCategory = 'All';
  String _globalSearchQuery = '';
  String _menuSearchQuery = '';
  String _notepadSearchQuery = '';

  final TextEditingController _globalSearchController = TextEditingController();
  final TextEditingController _menuSearchController = TextEditingController();
  final TextEditingController _notepadSearchController = TextEditingController();

  final List<Map<String, dynamic>> _cartList = [];
  int _notificationCount = 0;
  final List _notifications = [];

  final Map _orderItemCounts = {};
  bool _isFirstLoad = true;
  final DateTime _screenInitTime = DateTime.now();
  StreamSubscription? _ordersSub;
  List<Map<String, dynamic>> _currentActiveOrders = [];

  @override
  void initState() {
    super.initState();
    notificationRoutingNotifier.addListener(_onNotificationRoute);
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) {
        setState(() {
          _staffName = prefs.getString('saved_username') ?? 'Unknown';
          _shopUpiId = prefs.getString('shop_upi_id') ?? '';
        });
      }
    });
    _syncData();
  }

  void _syncData() {
    _ordersSub?.cancel();

    _cds.getShopSettings().then((settings) async {
      final prefs = await SharedPreferences.getInstance();
      final mapSettings = settings is Map ? settings : {};
      if (mounted) {
        setState(() {
          _shopName = mapSettings['shop_name']?.toString() ?? 'THE POS';
          _shopUpiId = prefs.getString('shop_upi_id') ?? '';
        });
      }
    });

    setState(() {
      _menuStream = _cds.streamMenu();
      _ordersStream = _cds.streamActiveOrders();
      _openSessionsStream = _cds.streamOpenSessions();
      _sessionOrdersStream = _selectedSessionId == null
          ? Stream<List<Map<String, dynamic>>>.value(const [])
          : _cds.streamAllOrdersForSession(_selectedSessionId!);
      _zonesStream = _cds.streamZones();
      _tablesStream = _cds.streamTables();
    });

    _ordersSub?.cancel();
    _ordersSub = _ordersStream.listen((rawOrders) {
      if (!mounted) return;
      final orders = rawOrders;
      setState(() => _currentActiveOrders = orders);

      try {
        final now = DateTime.now();

        // Guard 1: Initial empty cache emit should NOT disarm _isFirstLoad
        if (_isFirstLoad) {
          if (orders.isEmpty) {
            if (now.difference(_screenInitTime).inSeconds >= 4) {
              _isFirstLoad = false;
            }
            return;
          }
          if (now.difference(_screenInitTime).inSeconds < 4) {
            _isFirstLoad = false;
            setState(() {
              for (final o in orders) {
                final int? oid = int.tryParse((o['id'] ?? '').toString());
                if (oid == null) continue;
                final int c = (o['items_detail'] as List?)?.length ?? 0;
                final int prev = _orderItemCounts[oid] ?? 0;
                if (c > prev) _orderItemCounts[oid] = c;
              }
            });
            return;
          }
          _isFirstLoad = false;
        }

        for (final order in orders) {
          final int? id = int.tryParse((order['id'] ?? '').toString());
          if (id == null) continue;
          final List items = (order['items_detail'] as List?) ?? [];
          final int count = items.length;
          final String orderTable = (order['order_type'] ?? 'Table').toString();
          final int prevCount = _orderItemCounts[id] ?? 0;

          if (prevCount < count) {
            // Guard 2: Never fire "New Order" for old/pre-existing orders after reconnect or reload
            if (prevCount == 0) {
              final createdAt = DateTime.tryParse(
                (order['created_at'] ?? '').toString(),
              )?.toLocal();
              final bool createdBeforeBoot = createdAt != null &&
                  createdAt.isBefore(
                    _screenInitTime.subtract(const Duration(seconds: 10)),
                  );
              final bool tooOldToBeNew = createdAt != null &&
                  now.difference(createdAt).inSeconds > 90;
              if (createdBeforeBoot || tooOldToBeNew) {
                _orderItemCounts[id] = count;
                continue;
              }
            }

            final List remoteNewItems = [];
            for (int i = prevCount; i < count; i++) {
              final raw = items[i];
              if (raw is! Map) continue;
              final mapItem = Map<String, dynamic>.from(raw);
              if ((mapItem['src_device'] ?? '').toString() == _localDeviceId) {
                continue; // Skip items sent from this exact device
              }
              remoteNewItems.add(mapItem);
            }

            if (remoteNewItems.isEmpty) continue;

            final List<String> urgentNames = [];
            final List<String> serviceNames = [];
            final List<String> normalNames = [];

            for (final it in remoteNewItems) {
              final String itemName = it['item_name']?.toString() ?? 'Item';
              if (itemName.startsWith('URGENT:')) {
                urgentNames.add(itemName.replaceAll('URGENT:', '').trim());
              } else if (itemName.startsWith('SERVICE:')) {
                serviceNames.add(itemName.replaceAll('SERVICE:', '').trim());
              } else {
                normalNames.add(itemName);
              }
            }

            if (urgentNames.isNotEmpty) {
              final summary = urgentNames.join(', ');
              _playAlert('delay.mp3');
              _showSafeNotification(
                '🚨 URGENT',
                'Table: $orderTable - $summary',
                Icons.warning,
                Colors.red,
                orderTable,
              );
              _addNotification('Urgent: $summary', orderTable, 'delay');
            }

            if (serviceNames.isNotEmpty) {
              final summary = serviceNames.join(', ');
              _playAlert('service.mp3');
              _showSafeNotification(
                '🛎️ $summary',
                'Table: $orderTable',
                Icons.room_service,
                Colors.orange,
                orderTable,
              );
              _addNotification('Service: $summary', orderTable, 'service');
            }

            if (normalNames.isNotEmpty) {
              final String label = normalNames.length == 1
                  ? normalNames.first
                  : '${normalNames.first} +${normalNames.length - 1} more (${normalNames.length} items)';
              if (prevCount == 0) {
                _playAlert('new_order.mp3');
                _showSafeNotification(
                  '🔔 New Order',
                  '$label on $orderTable',
                  Icons.add_circle,
                  const Color(0xFF05CD99),
                  orderTable,
                );
                _addNotification('New Order: $label', orderTable, 'new');
              } else {
                _playAlert('addon.mp3');
                _showSafeNotification(
                  '➕ Add-On',
                  '$label on $orderTable',
                  Icons.library_add,
                  const Color(0xFF4318FF),
                  orderTable,
                );
                _addNotification('Add-On: $label', orderTable, 'addon');
              }
            }
          }
        }

        // Guard 3: Merge counts monotonically (never wipe previously seen order IDs)
        if (mounted) {
          setState(() {
            for (final o in orders) {
              final int? oid = int.tryParse((o['id'] ?? '').toString());
              if (oid == null) continue;
              final int c = (o['items_detail'] as List?)?.length ?? 0;
              final int prev = _orderItemCounts[oid] ?? 0;
              if (c > prev) _orderItemCounts[oid] = c;
            }
          });
        }
      } catch (e) {
        debugPrint("Stream Error: $e");
      }
    });
  }

  String _formatSessionTime(dynamic raw) {
    final dt = DateTime.tryParse((raw ?? '').toString())?.toLocal();
    if (dt == null) return 'Unknown';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final int h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final String ampm = dt.hour >= 12 ? 'PM' : 'AM';
    final String mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]}, $h12:$mm $ampm';
  }

  void _showSafeNotification(
    String title,
    String message,
    IconData icon,
    Color color,
    String orderTable,
  ) {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scaffoldKey.currentContext != null) {
        showProfessionalTopNotification(
          _scaffoldKey.currentContext!,
          title,
          message,
          icon,
          color,
          onTap: () => _routeToTable(orderTable),
        );
      }
    });
  }

  void _refreshMenuStream() {
    _menuStream = _cds.streamMenu();
  }

  Future<void> _selectPhysicalTable(
    int physicalTableId,
    String tableName,
  ) async {
    if (_isSelectingTable) return;
    _isSelectingTable = true;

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
            .select('id, session_label, physical_table_id, session_type, opened_at')
            .eq('physical_table_id', physicalTableId)
            .eq('status', 'OPEN')
            .order('opened_at', ascending: true);

        if (!mounted) return;
        sessions = (result as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
Map? selectedSession;

      if (sessions.isEmpty) {
        selectedSession = await _cds.createTableSession(
          physicalTableId: physicalTableId,
          openedBy: _staffName,
        );
      } else if (sessions.length == 1) {
        selectedSession = sessions.first;
      } else {
        selectedSession = await showDialog(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text('$tableName - Select Customer'),
            content: SizedBox(
              width: 360,
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: sessions.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (context, index) {
                  final session = sessions[index];
                  final label = session['session_label'].toString();
                  return ListTile(
                    leading: const Icon(
                      Icons.table_restaurant,
                      color: Color(0xFF4318FF),
                    ),
                    title: Text(
                      label,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text('Opened: ${_formatSessionTime(session['opened_at'])}'),
                    onTap: () => Navigator.pop(dialogContext, session),
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
            ],
          ),
        );
      }

      if (!mounted || selectedSession == null) return;

      setState(() {
        _selectedSessionId = selectedSession!['id'].toString();
        _sessionOrdersStream = _cds.streamAllOrdersForSession(_selectedSessionId!);
        _selectedTable = selectedSession['session_label'].toString();
        _cartList.clear();
        _isMenuMode = false;
        _isNotepadMode = false;
        _returnToNotepad = false;
        _highlightedTable = _selectedTable;
      });

      Future.delayed(const Duration(seconds: 4), () {
        if (mounted) setState(() => _highlightedTable = null);
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Table session select nahi hua: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      _isSelectingTable = false;
    }
  }

  void _routeToTable(String tableName) {
    if (!mounted) return;
    setState(() {
      _selectedTable = tableName;
      _isMenuMode = false;
      _isNotepadMode = true;
      _returnToNotepad = true;
      _highlightedTable = tableName;
    });

    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) setState(() => _highlightedTable = null);
    });

    if (MediaQuery.of(context).size.width < 1000) {
      _scaffoldKey.currentState?.openEndDrawer();
    }
  }

  void _onNotificationRoute() {
    final tbl = notificationRoutingNotifier.value;
    if (tbl != null && mounted) {
      _routeToTable(tbl);
      notificationRoutingNotifier.value = null;
    }
  }



  void _openGuestOrderChoiceDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Guest Order — Select Mode',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
        ),
        content: const Text(
          'Table layout open karna hai ya Counter panel se order lena hai?',
          style: TextStyle(fontSize: 13, color: Color(0xFF475569)),
        ),
        actions: [
          OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              setState(() {
                _isDirectBillMode = false;
                _isMenuMode = false;
                _isNotepadMode = false;
                _returnToNotepad = false;
                _selectedTable = null;
                _selectedSessionId = null;
                _sessionOrdersStream =
                    const Stream<List<Map<String, dynamic>>>.empty();
              });
            },
            icon: const Icon(Icons.table_restaurant_rounded, size: 18),
            label: const Text('Table'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF7E22CE),
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                final session = await _cds.createTakeawaySession(
                  openedBy: _staffName,
                  customerInfo: 'Counter',
                );
                if (!mounted || session == null) return;
                final sid = session['id'].toString();
                setState(() {
                  _selectedSessionId = sid;
                  _sessionOrdersStream = _cds.streamAllOrdersForSession(sid);
                  _selectedTable = 'Counter';
                  _isDirectBillMode = false;
                  _isMenuMode = false;
                  _isNotepadMode = true;
                  _returnToNotepad = false;
                });
                if (MediaQuery.of(context).size.width < 1000) {
                  _scaffoldKey.currentState?.openEndDrawer();
                }
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Counter session open nahi hua: $e'),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
            icon: const Icon(Icons.point_of_sale_rounded, size: 18),
            label: const Text('Counter'),
          ),
        ],
      ),
    );
  }


  @override
  void dispose() {
    notificationRoutingNotifier.removeListener(_onNotificationRoute);
    _ordersSub?.cancel();
    _globalSearchController.dispose();
    _menuSearchController.dispose();
    _notepadSearchController.dispose();
    super.dispose();
  }

  void _addNotification(String msg, String table, String type) {
    if (mounted) {
      setState(() {
        _notifications.insert(0, {
          'time': formatToAMPM(DateTime.now().toIso8601String()),
          'msg': msg,
          'table': table,
          'type': type,
        });
        _notificationCount++;
        if (_notifications.length > 20) _notifications.removeLast();
      });
    }
  }

  final AudioPlayer _sfxPlayer = AudioPlayer();

  void _playAlert(String soundFileName) {
    unawaited(
      _sfxPlayer
          .stop()
          .then((_) => _sfxPlayer.play(AssetSource(soundFileName)))
          .catchError((Object e) {
            debugPrint("Audio Play Error: $e");
          }),
    );
  }

  void _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('saved_role');
    await prefs.remove('saved_username');
    await prefs.remove('saved_section');
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const StaffLoginScreen()),
    );
  }

  void _showNotificationPanel() {
    setState(() => _notificationCount = 0);
    showDialog(
      context: context,
      builder: (c) => Dialog(
        alignment: Alignment.topRight,
        insetPadding: const EdgeInsets.only(top: 75, right: 24, left: 24, bottom: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: Colors.transparent,
        child: Container(
          width: 350,
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.8,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                  border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.notifications_active, color: Color(0xFF4318FF), size: 20),
                        SizedBox(width: 8),
                        Text(
                          'Notifications',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF1E293B)),
                        ),
                      ],
                    ),
                    if (_notifications.isNotEmpty)
                      InkWell(
                        onTap: () {
                          setState(() => _notifications.clear());
                          Navigator.pop(c);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Clear All',
                            style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 11),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Flexible(
                child: _notifications.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(40),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.notifications_off_outlined, size: 48, color: Colors.grey),
                            SizedBox(height: 16),
                            Text('All caught up!', style: TextStyle(color: Colors.grey, fontSize: 16, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: _notifications.length,
                        separatorBuilder: (c, i) => Divider(height: 1, color: Colors.grey.shade100),
                        itemBuilder: (c, i) {
                          var notif = _notifications[i];
                          IconData nIcon = Icons.info_outline;
                          Color nColor = Colors.blue;
                          if (notif['type'] == 'service') {
                            nIcon = Icons.room_service;
                            nColor = Colors.orange;
                          } else if (notif['type'] == 'new' || notif['type'] == 'addon') {
                            nIcon = Icons.add_shopping_cart;
                            nColor = const Color(0xFF05CD99);
                          } else if (notif['type'] == 'delay') {
                            nIcon = Icons.warning_amber_rounded;
                            nColor = Colors.redAccent;
                          }
                          return Material(
                            color: Colors.transparent,
                            child: ListTile(
                              onTap: () {
                                Navigator.pop(c);
                                _routeToTable(notif['table']);
                              },
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              leading: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(color: nColor.withValues(alpha: 0.1), shape: BoxShape.circle),
                                child: Icon(nIcon, color: nColor, size: 20),
                              ),
                              title: Text(
                                notif['msg'],
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF334155)),
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 4.0),
                                child: Text(
                                  '${notif['table']} • ${notif['time']}',
                                  style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submitCounterDirectOrKOT({
    required String itemName,
    required int price,
    required bool isParcel,
    required String note,
    required bool markServedDirectly,
  }) async {
    if (!markServedDirectly) {
      setState(() {
        _cartList.add({
          'item': {
            'id': DateTime.now().millisecondsSinceEpoch,
            'item_name': itemName,
            'price': price,
            'kitchen_name': 'General',
          },
          'quantity': 1,
          'is_parcel': isParcel,
          'note': note,
        });
      });
      return;
    }

    if (_selectedSessionId == null || _selectedTable == null) {
      _showSafeNotification(
        'Session Not Selected',
        'Pehle customer table/session select karein.',
        Icons.warning,
        Colors.orange,
        '',
      );
      return;
    }

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final uniqueId = (10000 + Random().nextInt(90000)).toString();
    try {
      await _cds.createKOT(
        sessionId: _selectedSessionId!,
        orderType: _selectedTable!,
        items: [
          {
            'uid': uniqueId,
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
        totalAmount: _isOwnerGuestOrder ? 0 : price,
        staffName: _staffName,
        createdBy: _staffName,
      );
      if (!mounted) return;
      _showSafeNotification(
        'Added to Bill (SERVED)',
        '$itemName added directly to bill.',
        Icons.check_circle,
        Colors.green,
        _selectedTable!,
      );
    } catch (e) {
      if (mounted) {
        _showSafeNotification('Error', e.toString(), Icons.error, Colors.red, '');
      }
    }
  }

  Future<void> _showDirectBillDialog() async {
    String mode = 'Table';
    final labelCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          title: const Text(
            'Direct Bill (No Kitchen)',
            style: TextStyle(fontWeight: FontWeight.w900),
          ),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: mode,
                  items: const [
                    DropdownMenuItem(value: 'Table', child: Text('Table')),
                    DropdownMenuItem(value: 'Takeaway', child: Text('Takeaway')),
                    DropdownMenuItem(value: 'Custom', child: Text('Custom Table / Customer')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => mode = v);
                  },
                  decoration: const InputDecoration(labelText: 'Select Type'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: labelCtrl,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: mode == 'Table'
                        ? 'Table Name (e.g. Table 5)'
                        : (mode == 'Takeaway'
                              ? 'Takeaway / Customer Name (Optional)'
                              : 'Custom Table / Customer Name'),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final raw = labelCtrl.text.trim();
                final label = raw.isEmpty
                    ? (mode == 'Takeaway'
                          ? 'Takeaway Bill'
                          : (mode == 'Table' ? 'Table Bill' : 'Walk-in Customer'))
                    : (mode == 'Takeaway' && !raw.toLowerCase().startsWith('takeaway')
                          ? 'Takeaway - $raw'
                          : raw);
                Navigator.pop(c);
                try {
                  final session = await _cds.createTakeawaySession(
                    openedBy: _staffName,
                    customerInfo: label,
                  );
                  if (!mounted) return;
                  final sid = session['id'].toString();
                  setState(() {
                    _selectedSessionId = sid;
                    _sessionOrdersStream = _cds.streamAllOrdersForSession(sid);
                    _selectedTable = label;
                    _cartList.clear();
                    _refreshMenuStream();
                    _returnToNotepad = true;
                    _isDirectBillMode = true;
                    _isMenuMode = true;
                    _isNotepadMode = false;
                  });
                  _showSafeNotification(
                    'Direct Bill Mode ON',
                    '$label • Select items from menu (No Kitchen).',
                    Icons.receipt_long,
                    Colors.green,
                    label,
                  );
                } catch (e) {
                  if (mounted) {
                    _showSafeNotification(
                      'Direct Bill Failed',
                      e.toString(),
                      Icons.error,
                      Colors.red,
                      '',
                    );
                  }
                }
              },
              child: const Text('Open Menu'),
            ),
          ],
        ),
      ),
    );
    labelCtrl.dispose();
  }

  Future<void> _showDirectBillItemPicker() async {
    if (_selectedSessionId == null || _selectedTable == null) {
      _showSafeNotification(
        'Session Not Selected',
        'Pehle table select karein.',
        Icons.warning,
        Colors.orange,
        '',
      );
      return;
    }
    final nav = Navigator.of(context);
    if (MediaQuery.of(context).size.width < 1000 && nav.canPop()) {
      nav.pop();
    }
    setState(() {
      _refreshMenuStream();
      _returnToNotepad = _isMenuMode ? _returnToNotepad : _isNotepadMode;
      _isDirectBillMode = true;
      _isMenuMode = true;
      _isNotepadMode = false;
    });
    _showSafeNotification(
      'Direct Bill Mode ON',
      'Menu se items add karein — Kitchen mein nahi jayenge (SERVED).',
      Icons.receipt_long,
      Colors.green,
      _selectedTable!,
    );
  }

  void _showWaterOptionsDialog() {
    bool isParcel = _selectedTable?.startsWith('Takeaway') ?? false;
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.all(16),
        title: const Text('Select Water Bottle', style: TextStyle(fontWeight: FontWeight.w900)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.water_drop, color: Colors.blue),
              title: const Text('Water Bottle (Half Ltr) - ₹10', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Row(
                children: [
                  TextButton(
                    onPressed: () {
                      Navigator.pop(c);
                      _submitCounterDirectOrKOT(
                        itemName: 'Water (Half Ltr)',
                        price: 10,
                        isParcel: isParcel,
                        note: '',
                        markServedDirectly: true,
                      );
                    },
                    child: const Text('Served', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.green)),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(c);
                      _submitCounterDirectOrKOT(
                        itemName: 'Water (Half Ltr)',
                        price: 10,
                        isParcel: isParcel,
                        note: '',
                        markServedDirectly: false,
                      );
                    },
                    child: const Text('Send KOT', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF4318FF))),
                  ),
                ],
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.water_drop, color: Colors.blue),
              title: const Text('Water Bottle (1 Ltr) - ₹20', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Row(
                children: [
                  TextButton(
                    onPressed: () {
                      Navigator.pop(c);
                      _submitCounterDirectOrKOT(
                        itemName: 'Water (1 Ltr)',
                        price: 20,
                        isParcel: isParcel,
                        note: '',
                        markServedDirectly: true,
                      );
                    },
                    child: const Text('Served', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.green)),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(c);
                      _submitCounterDirectOrKOT(
                        itemName: 'Water (1 Ltr)',
                        price: 20,
                        isParcel: isParcel,
                        note: '',
                        markServedDirectly: false,
                      );
                    },
                    child: const Text('Send KOT', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF4318FF))),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCustomItemDialog() {
    String name = '';
    String priceStr = '';
    bool isParcel = _selectedTable?.startsWith('Takeaway') ?? false;
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.all(16),
        title: const Text('Add Custom Item', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF2B3674))),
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
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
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
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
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
            child: const Text('Cancel', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green.shade700, foregroundColor: Colors.white),
            onPressed: () {
              if (name.trim().isNotEmpty) {
                final trimmed = name.trim();
                final parsedPrice = int.tryParse(priceStr) ?? 0;
                Navigator.pop(c);
                _submitCounterDirectOrKOT(
                  itemName: trimmed,
                  price: parsedPrice,
                  isParcel: isParcel,
                  note: 'Custom Item',
                  markServedDirectly: true,
                );
              }
            },
            child: const Text('Served'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4318FF), foregroundColor: Colors.white),
            onPressed: () {
              if (name.trim().isNotEmpty) {
                final trimmed = name.trim();
                final parsedPrice = int.tryParse(priceStr) ?? 0;
                Navigator.pop(c);
                _submitCounterDirectOrKOT(
                  itemName: trimmed,
                  price: parsedPrice,
                  isParcel: isParcel,
                  note: 'Custom Item',
                  markServedDirectly: false,
                );
              }
            },
            child: const Text('Send KOT'),
          ),
        ],
      ),
    );
  }

  void _showNoteOnlyDialog(int index) {
    String currentNote = _cartList[index]['note'] ?? '';
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.all(16),
        title: const Text('Add/Edit Note', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF2B3674))),
        content: SizedBox(
          width: 400,
          child: TextField(
            autofocus: true,
            controller: TextEditingController(text: currentNote),
            onChanged: (val) => currentNote = val,
            decoration: InputDecoration(
              hintText: 'e.g. Jain (+₹10), Less Spicy...',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              filled: true,
              fillColor: const Color(0xFFF1F5F9),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4318FF), foregroundColor: Colors.white),
            onPressed: () {
              setState(() => _cartList[index]['note'] = currentNote);
              Navigator.pop(c);
            },
            child: const Text('Save Note'),
          ),
        ],
      ),
    );
  }

  void _showPriceOnlyDialog(int index) {
    String currentPrice = _cartList[index]['item']['price'].toString();
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.all(16),
        title: const Text('Edit Item Price', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
        content: SizedBox(
          width: 400,
          child: TextField(
            autofocus: true,
            keyboardType: TextInputType.number,
            controller: TextEditingController(text: currentPrice),
            onChanged: (val) => currentPrice = val,
            decoration: InputDecoration(
              labelText: 'New Price (₹)',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              filled: true,
              fillColor: const Color(0xFFF1F5F9),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
            onPressed: () {
              setState(() {
                Map updatedItem = Map<String, dynamic>.from(_cartList[index]['item'] as Map);
                updatedItem['price'] = int.tryParse(currentPrice) ?? 0;
                _cartList[index]['item'] = updatedItem;
              });
              Navigator.pop(c);
            },
            child: const Text('Save Price'),
          ),
        ],
      ),
    );
  }

  void _showTransferTableDialog(String currentTable) {
    String? selectedZone;
    String? selectedNewTable;
    final Set runningTables = _currentActiveOrders
        .map((o) => o['order_type']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toSet();

    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.all(16),
        title: const Text('Change Table', style: TextStyle(fontWeight: FontWeight.bold)),
        content: SizedBox(
          width: 400,
          child: StreamBuilder(
            stream: _cds.streamZones(),
            builder: (zCtx, zSnap) {
              if (!zSnap.hasData) return const Center(child: CircularProgressIndicator());
              final zones = (zSnap.data as List?) ?? [];
              return StreamBuilder(
                stream: _cds.streamTables(),
                builder: (tCtx, tSnap) {
                  if (!tSnap.hasData) return const Center(child: CircularProgressIndicator());
                  final allTables = (tSnap.data as List?) ?? [];
                  return StatefulBuilder(
                    builder: (context, setStateSB) {
                      final List zoneNames = zones
                          .map((z) => z['zone_name']?.toString() ?? '')
                          .where((z) => z.isNotEmpty)
                          .toList();
                      if (selectedZone == null && zoneNames.isNotEmpty) {
                        selectedZone = zoneNames.first.toString();
                      }
                      final List filteredTables = allTables
                          .where((t) => selectedZone == null || t['zone_name']?.toString() == selectedZone)
                          .toList();
                      if (selectedNewTable != null &&
                          !filteredTables.any((t) => t['table_name'].toString() == selectedNewTable)) {
                        selectedNewTable = null;
                      }
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          DropdownButtonFormField(
                            isExpanded: true,
                            initialValue: selectedZone,
                            decoration: InputDecoration(
                              labelText: 'Select Zone',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              filled: true,
                              fillColor: const Color(0xFFF1F5F9),
                            ),
                            items: zoneNames
                                .map((z) => DropdownMenuItem(
                                      value: z.toString(),
                                      child: Text(z.toString(), overflow: TextOverflow.ellipsis),
                                    ))
                                .toList(),
                            onChanged: (val) => setStateSB(() {
                              selectedZone = val?.toString();
                              selectedNewTable = null;
                            }),
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField(
                            isExpanded: true,
                            key: ValueKey(selectedZone),
                            initialValue: selectedNewTable,
                            decoration: InputDecoration(
                              labelText: 'Select Target Table',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              filled: true,
                              fillColor: const Color(0xFFF1F5F9),
                            ),
                            hint: const Text('Select Target Table'),
                            items: filteredTables
                                .map((t) {
                                  final tName = t['table_name'].toString();
                                  final isRunning = runningTables.contains(tName);
                                  return DropdownMenuItem(
                                    value: tName,
                                    child: Text(
                                      isRunning ? '$tName  •  Running' : tName,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: isRunning ? Colors.orange.shade800 : Colors.black87,
                                        fontWeight: isRunning ? FontWeight.w700 : FontWeight.w500,
                                      ),
                                    ),
                                  );
                                })
                                .toList(),
                            onChanged: (val) => setStateSB(() => selectedNewTable = val?.toString()),
                          ),
                        ],
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4318FF), foregroundColor: Colors.white),
            onPressed: () async {
              if (selectedNewTable == null || selectedNewTable == currentTable) return;
              final targetTable = selectedNewTable!;
              Navigator.pop(c);

              if (!runningTables.contains(targetTable)) {
                final newSid = await _cds.transferTable(currentTable, targetTable);
                if (!mounted) return;
                setState(() {
                  _selectedTable = targetTable;
                  if (newSid != null && newSid.isNotEmpty) {
                    _selectedSessionId = newSid;
                    _sessionOrdersStream = _cds.streamAllOrdersForSession(newSid);
                  }
                });
                return;
              }

              if (!mounted) return;
              showDialog(
                context: context,
                builder: (mCtx) => AlertDialog(
                  backgroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  title: Text('$targetTable Already Running', style: const TextStyle(fontWeight: FontWeight.bold)),
                  content: Text(
                    '$targetTable par pehle se order chal raha hai. Kya aap $currentTable ko iske saath Merge karna chahte hain ya Split table banana chahte hain?',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(mCtx),
                      child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.pop(mCtx);
                        int splitIdx = 1;
                        String splitName = '$targetTable (${_getSplitSuffix(splitIdx)})';
                        while (runningTables.contains(splitName)) {
                          splitIdx++;
                          splitName = '$targetTable (${_getSplitSuffix(splitIdx)})';
                        }
                        final newSid = await _cds.transferTable(currentTable, splitName);
                        if (!mounted) return;
                        setState(() {
                          _selectedTable = splitName;
                          if (newSid != null && newSid.isNotEmpty) {
                            _selectedSessionId = newSid;
                            _sessionOrdersStream = _cds.streamAllOrdersForSession(newSid);
                          }
                        });
                      },
                      icon: const Icon(Icons.call_split, size: 18),
                      label: const Text('Split Table'),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF4318FF),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () async {
                        Navigator.pop(mCtx);
                        final newSid = await _cds.transferTable(currentTable, targetTable);
                        if (!mounted) return;
                        setState(() {
                          _selectedTable = targetTable;
                          if (newSid != null && newSid.isNotEmpty) {
                            _selectedSessionId = newSid;
                            _sessionOrdersStream = _cds.streamAllOrdersForSession(newSid);
                          }
                        });
                      },
                      icon: const Icon(Icons.merge_type, size: 18),
                      label: const Text('Merge Tables'),
                    ),
                  ],
                ),
              );
            },
            child: const Text('Proceed', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  String _getSplitSuffix(int index) {
    String suffix = '';
    int n = index;
    while (n >= 0) {
      suffix = String.fromCharCode(65 + (n % 26)) + suffix;
      n = (n ~/ 26) - 1;
    }
    return suffix;
  }
Future<void> _openQuickNewOrderDialog() async {
    final tablesData = await _cds.client
        .from('tables')
        .select('id, table_name')
        .order('id', ascending: true);

    if (!mounted) return;
    final List tables = List.from(tablesData as List);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'New Order',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
        ),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ElevatedButton.icon(
                onPressed: () async {
                  Navigator.pop(ctx);
                  final session = await _cds.createTakeawaySession(
                    openedBy: _staffName,
                  );
                  if (!mounted) return;
                  final newId = session['id'].toString();
                  setState(() {
                    _refreshMenuStream();
                    _selectedSessionId = newId;
                    _sessionOrdersStream = _cds.streamAllOrdersForSession(newId);
                    _selectedTable = session['session_label'].toString();
                    _cartList.clear();
                    _returnToNotepad = _isMenuMode ? _returnToNotepad : _isNotepadMode;
                    _isMenuMode = true;
                    _isNotepadMode = false;
                  });
                },
                icon: const Icon(Icons.takeout_dining_rounded, size: 18),
                label: const Text(
                  'New Takeaway / Parcel',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEA580C),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Ya Table Select Karein:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: {for (final t in tables) t['table_name'].toString().trim(): t}.values.map((t) {
                      return InkWell(
                        onTap: () async {
                          Navigator.pop(ctx);
                          final session = await _cds.createTableSession(
                            physicalTableId: t['id'] as int,
                            openedBy: _staffName,
                          );
                          if (!mounted) return;
                          final newId = session['id'].toString();
                          setState(() {
                            _refreshMenuStream();
                            _selectedSessionId = newId;
                            _sessionOrdersStream =
                                _cds.streamAllOrdersForSession(newId);
                            _selectedTable = session['session_label'].toString();
                            _cartList.clear();
                            _returnToNotepad = _isMenuMode ? _returnToNotepad : _isNotepadMode;
                            _isMenuMode = true;
                            _isNotepadMode = false;
                          });
                        },
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            t['table_name'].toString(),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }
  Future<void> _splitCurrentTable() async {
    if (_selectedSessionId == null) return;

    try {
      final sessionData = await _cds.client
          .from('table_sessions')
          .select('physical_table_id')
          .eq('id', _selectedSessionId!)
          .maybeSingle();

      final int? physicalTableId = sessionData?['physical_table_id'] as int?;

      if (physicalTableId == null) {
        _showSafeNotification('Cannot Split', 'Sirf dine-in table ko hi split kar sakte hain.', Icons.warning, Colors.orange, '');
        return;
      }

      final tableData = await _cds.client
          .from('tables')
          .select('table_name')
          .eq('id', physicalTableId)
          .maybeSingle();

      final String baseTableName = tableData?['table_name']?.toString() ?? _selectedTable ?? 'Table';

      final openSessions = await _cds.client
          .from('table_sessions')
          .select('session_label')
          .eq('physical_table_id', physicalTableId)
          .eq('status', 'OPEN');

      final existingLabels = (openSessions as List).map((e) => e['session_label'].toString()).toSet();

      int suffixIndex = 0;
      String newLabel = '$baseTableName${_getSplitSuffix(suffixIndex)}';
      while (existingLabels.contains(newLabel)) {
        suffixIndex++;
        newLabel = '$baseTableName${_getSplitSuffix(suffixIndex)}';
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
        _sessionOrdersStream = _cds.streamAllOrdersForSession(newSessionId);
        _cartList.clear();
        _returnToNotepad = _isMenuMode ? _returnToNotepad : _isNotepadMode;
        _isMenuMode = true;
        _isNotepadMode = false;
      });

      _showSafeNotification('Table Split Done ✅', 'New bill started: $newLabel', Icons.call_split, Colors.orange, newLabel);
    } catch (e) {
      if (mounted) _showSafeNotification('Split Failed', e.toString(), Icons.error, Colors.red, '');
    }
  }

  Future<void> _cancelEntireTable() async {
    if (_selectedSessionId == null && _selectedTable == null) return;

    bool confirm = await showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text('Cancel Entire Table?', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
        content: const Text('Are you sure? This will delete all items for this table. This action cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('No, Keep It', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Yes, Cancel Table'),
          ),
        ],
      ),
    ) ?? false;

    if (!confirm) return;

    setState(() => _isSettling = true);
    try {
      final String? sid = _selectedSessionId;
      final String? tbl = _selectedTable;
      final String nowIso = DateTime.now().toUtc().toIso8601String();

      if (sid != null && sid.isNotEmpty) {
        await _cds.client.from('orders').delete().eq('session_id', sid);
        await _cds.client
            .from('qr_orders')
            .update({'status': 'CANCELLED', 'reject_reason': 'Cancelled by Counter'})
            .eq('pos_session_id', sid);
        final updated = await _cds.client
            .from('table_sessions')
            .update({'status': 'CLOSED', 'closed_at': nowIso})
            .eq('id', sid)
            .select('id');
        if (updated.isEmpty) {
          throw Exception(
            'Table session DB mein close nahi hui (0 rows updated). Supabase table_sessions RLS UPDATE policy check karein.',
          );
        }
        await _cds.closeTableSession(sid);
      } else if (tbl != null && tbl.isNotEmpty) {
        await _cds.client
            .from('orders')
            .update({'status': 'CANCELLED'})
            .eq('order_type', tbl)
            .neq('status', 'COMPLETED');
        final updated = await _cds.client
            .from('table_sessions')
            .update({'status': 'CLOSED', 'closed_at': nowIso})
            .eq('session_label', tbl)
            .eq('status', 'OPEN')
            .select('id');
        if (updated.isEmpty) {
          await _cds.refreshActiveCaches();
        } else {
          for (final row in updated) {
            final rowId = row['id']?.toString();
            if (rowId != null && rowId.isNotEmpty) {
              await _cds.closeTableSession(rowId);
            }
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _currentActiveOrders.removeWhere(
          (o) =>
              (_selectedSessionId != null && o['session_id']?.toString() == _selectedSessionId) ||
              (_selectedTable != null && o['order_type']?.toString() == _selectedTable),
        );
        _selectedTable = null;
        _selectedSessionId = null;
        _isNotepadMode = false;
      });

      if (MediaQuery.of(context).size.width < 1000 && _scaffoldKey.currentState != null) {
        _scaffoldKey.currentState!.closeEndDrawer();
      }

      _showSafeNotification('Table Cancelled', 'All items deleted successfully', Icons.delete, Colors.red, '');
    } catch (e) {
      _showSafeNotification('Error', e.toString(), Icons.error, Colors.red, '');
    } finally {
      if (mounted) setState(() => _isSettling = false);
    }
  }

  void _showSplitPaymentDialog(
    int orderId,
    int dueAmount,
    int currentPaidAmount,
    int totalAmount, {
    bool isSettling = false,
  }) {
    final cashCtrl = TextEditingController();
    int cashAmt = 0;
    int onlineAmt = dueAmount;
    String? errorMsg;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final bool validSplit =
              cashAmt > 0 && onlineAmt > 0 && (cashAmt + onlineAmt == dueAmount);
          final String onlineUpiUri =
              'upi://pay?pa=$_shopUpiId&pn=${Uri.encodeComponent(_shopName)}&am=$onlineAmt&cu=INR';
          final String encodedOnlineUpi = Uri.encodeComponent(onlineUpiUri);

          return AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Column(
              children: [
                const Text(
                  'Split Payment (Cash + Online)',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Total Due: ₹$dueAmount',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF4318FF),
                    fontSize: 20,
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 340,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: cashCtrl,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      onChanged: (val) {
                        final parsed = int.tryParse(val.trim()) ?? 0;
                        setDlgState(() {
                          cashAmt = parsed;
                          onlineAmt = dueAmount - parsed;
                          errorMsg = null;
                        });
                      },
                      decoration: InputDecoration(
                        labelText: 'Cash Received (₹)',
                        hintText: 'e.g. ${(dueAmount / 2).round()}',
                        prefixIcon: const Icon(
                          Icons.payments,
                          color: Colors.green,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'CASH',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.grey,
                                ),
                              ),
                              Text(
                                '₹$cashAmt',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.green.shade700,
                                ),
                              ),
                            ],
                          ),
                          const Icon(Icons.add, color: Colors.grey),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text(
                                'ONLINE (UPI)',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.grey,
                                ),
                              ),
                              Text(
                                '₹${onlineAmt < 0 ? 0 : onlineAmt}',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  color: onlineAmt > 0
                                      ? Colors.blue.shade700
                                      : Colors.red,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (errorMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        errorMsg!,
                        style: const TextStyle(
                          color: Colors.red,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                    if (_shopUpiId.isNotEmpty && validSplit) ...[
                      const SizedBox(height: 16),
                      Text(
                        'Scan ₹$onlineAmt via UPI',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF475569),
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Image.network(
                        'https://api.qrserver.com/v1/create-qr-code/?size=160x160&data=$encodedOnlineUpi',
                        width: 140,
                        height: 140,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4318FF),
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  if (!validSplit) {
                    setDlgState(() {
                      errorMsg =
                          'Cash ₹1 se ₹${dueAmount - 1} ke beech dalein';
                    });
                    return;
                  }
                  Navigator.pop(ctx);
                  final splitLabel =
                      'Split (Cash: ₹$cashAmt, Online: ₹$onlineAmt)';
                  _processPayment(
                    orderId,
                    splitLabel,
                    dueAmount,
                    currentPaidAmount,
                    totalAmount,
                    isSettling: isSettling,
                  );
                },
                icon: const Icon(Icons.check_circle, size: 18),
                label: const Text('Confirm Split'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showPaymentMethodDialog(
    int orderId,
    int dueAmount,
    int currentPaidAmount,
    int totalAmount, {
    bool isSettling = false,
  }) {
    String upiUri = 'upi://pay?pa=$_shopUpiId&pn=${Uri.encodeComponent(_shopName)}&am=$dueAmount&cu=INR';
    String encodedUpiUri = Uri.encodeComponent(upiUri);

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Column(
          children: [
            Text(
              isSettling ? 'Pay to Settle Table' : 'Payment Checkout',
              style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1E293B)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              'Amount Due: ₹$dueAmount',
              style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFEF4444), fontSize: 24),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () {
                      Navigator.pop(dialogCtx);
                      _processPayment(orderId, 'Cash', dueAmount, currentPaidAmount, totalAmount, isSettling: isSettling);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.green.shade400, width: 2),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.payments, color: Colors.green.shade600, size: 40),
                          const SizedBox(height: 8),
                          Text('CASH', style: TextStyle(fontWeight: FontWeight.w900, color: Colors.green.shade700, fontSize: 16)),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: InkWell(
                    onTap: () {
                      Navigator.pop(dialogCtx);
                      _processPayment(orderId, 'Online', dueAmount, currentPaidAmount, totalAmount, isSettling: isSettling);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.blue.shade400, width: 2),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.qr_code_scanner, color: Colors.blue.shade600, size: 40),
                          const SizedBox(height: 8),
                          Text('ONLINE', style: TextStyle(fontWeight: FontWeight.w900, color: Colors.blue.shade700, fontSize: 16)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
                        if (dueAmount > 1) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(dialogCtx);
                    _showSplitPaymentDialog(
                      orderId,
                      dueAmount,
                      currentPaidAmount,
                      totalAmount,
                      isSettling: isSettling,
                    );
                  },
                  icon: const Icon(Icons.call_split_rounded, size: 18),
                  label: const Text(
                    'SPLIT (CASH + ONLINE)',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF4318FF),
                    side: const BorderSide(color: Color(0xFF4318FF), width: 1.5),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
            if (_shopUpiId.isNotEmpty && dueAmount > 0) ...[
              const SizedBox(height: 24),
              const Text('Scan & Pay via UPI', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF64748B))),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Image.network(
                  'https://api.qrserver.com/v1/create-qr-code/?size=200x200&data=$encodedUpiUri',
                  width: 150,
                  height: 150,
                  errorBuilder: (c, e, s) => const SizedBox(width: 150, height: 150, child: Center(child: Icon(Icons.qr_code, size: 50, color: Colors.grey))),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool _isOnlinePaymentText(String mode) {
    final m = mode.toLowerCase();
    return m.contains('online') ||
        m.contains('upi') ||
        m.contains('gpay') ||
        m.contains('phonepe') ||
        m.contains('paytm') ||
        m.contains('card');
  }

  (int, int) _parsePaymentBreakdown(String mode, int amount) {
    final clean = mode.trim();
    if (amount <= 0) return (0, 0);
    final cashMatch =
        RegExp(r'cash\s*:\s*₹?\s*(\d+)', caseSensitive: false).firstMatch(clean);
    final onlineMatch =
        RegExp(r'online\s*:\s*₹?\s*(\d+)', caseSensitive: false)
            .firstMatch(clean);
    if (clean.toLowerCase().contains('split') &&
        (cashMatch != null || onlineMatch != null)) {
      final c = int.tryParse(cashMatch?.group(1) ?? '0') ?? 0;
      final o = int.tryParse(onlineMatch?.group(1) ?? '0') ?? 0;
      return (c, o);
    }
    if (_isOnlinePaymentText(clean)) {
      return (0, amount);
    }
    return (amount, 0);
  }

  void _processPayment(
    int orderId,
    String method,
    int amountBeingPaid,
    int currentPaidAmount,
    int grandTotal, {
    bool isSettling = false,
  }) async {
    if (!mounted) return;
    setState(() => _isPaying = true);
    try {
      final String? activeSid = _selectedSessionId;
      List sessionOrderRows = [];
      if (activeSid != null && activeSid.isNotEmpty) {
        final fetched = await _cds.client
            .from('orders')
            .select('id, payment_mode, paid_amount, is_paid')
            .eq('session_id', activeSid)
            .neq('status', 'COMPLETED')
            .neq('status', 'CANCELLED');
        sessionOrderRows = List.from(fetched as List);
      }

      // Previous payment mode (agar pehle partial payment hua ho)
      String prevMode = '';
      for (final row in sessionOrderRows) {
        final m = (row['payment_mode'] ?? '').toString().trim();
        final ml = m.toLowerCase();
        if (m.isNotEmpty && ml != 'none' && ml != 'null' && ml != 'unpaid') {
          prevMode = m;
        }
      }

      final (prevCash, prevOnline) = currentPaidAmount > 0
          ? _parsePaymentBreakdown(prevMode, currentPaidAmount)
          : (0, 0);
      final (addCash, addOnline) =
          _parsePaymentBreakdown(method, amountBeingPaid);

      final int totalCash = prevCash + addCash;
      final int totalOnline = prevOnline + addOnline;

      final String finalMethod = (totalCash > 0 && totalOnline > 0)
          ? 'Split (Cash: ₹$totalCash, Online: ₹$totalOnline)'
          : (totalOnline > 0 ? 'Online' : 'Cash');

      final int newTotalPaid = currentPaidAmount + amountBeingPaid;
      final bool isFullyPaid = newTotalPaid >= grandTotal;

      // Primary order par exact paid_amount aur merged payment_mode save karein
      await _cds.client.from('orders').update({
        'is_paid': isFullyPaid,
        'paid_amount': newTotalPaid,
        'payment_mode': finalMethod,
      }).eq('id', orderId);

      // Session ke baaki sabhi KOTs par bhi payment_mode aur is_paid sync karein
      if (activeSid != null && activeSid.isNotEmpty) {
        final otherIds = sessionOrderRows
            .map((r) => int.tryParse((r['id'] ?? '').toString()))
            .where((id) => id != null && id != orderId)
            .toList();
        if (otherIds.isNotEmpty) {
          await _cds.client
              .from('orders')
              .update({
                'is_paid': isFullyPaid,
                'paid_amount': 0,
                'payment_mode': finalMethod,
              })
              .inFilter('id', otherIds);
        }
      }

      _playAlert('paid.mp3');
      _showSafeNotification(
        isFullyPaid ? 'Payment Complete ✅' : 'Partial Payment Done ⚠️',
        'Received ₹$amountBeingPaid via $finalMethod',
        Icons.check_circle,
        isFullyPaid ? const Color(0xFF05CD99) : Colors.orange,
        _selectedTable ?? '',
      );

      if (isSettling) {
        if (!mounted) return;
        setState(() => _isSettling = true);
        if (activeSid == null || activeSid.isEmpty) {
          throw Exception('Session not found.');
        }
        await _cds.finalizeAndSaveOrder(
          sessionId: activeSid,
          overridePaymentMode: finalMethod,
        );

        _playAlert('settle.mp3');
        _showSafeNotification(
          'Table Settled',
          'Bill finalized ($finalMethod) and table cleared',
          Icons.task_alt,
          const Color(0xFF4318FF),
          '',
        );

        if (!mounted) return;
        setState(() {
          _currentActiveOrders.removeWhere(
            (order) => order['session_id']?.toString() == activeSid,
          );
          _selectedTable = null;
          _selectedSessionId = null;
          _isSettling = false;
        });
        if (MediaQuery.of(context).size.width < 1000 &&
            _scaffoldKey.currentState != null) {
          _scaffoldKey.currentState!.closeEndDrawer();
        }
      }
    } catch (e) {
      _showSafeNotification('Error', e.toString(), Icons.error, Colors.red, '');
    } finally {
      if (mounted) {
        setState(() {
          _isPaying = false;
          _isSettling = false;
        });
      }
    }
  }

  void _showAddExpenseDialog() {
    String title = '';
    String category = 'Inventory / Raw Material';
    String amountStr = '';
    String merchantName = '';
    bool addToInventory = false;
    String invQty = '1';
    String invUnit = 'Kg';

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setStateSB) {
          return AlertDialog(
            backgroundColor: Colors.white,
            insetPadding: const EdgeInsets.all(16),
            title: const Text('Add Business Expense', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1E293B))),
            content: SizedBox(
              width: 400,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      autofocus: true,
                      decoration: InputDecoration(labelText: 'Expense Detail (e.g. Milk)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)),
                      onChanged: (val) => title = val,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      decoration: InputDecoration(labelText: 'Merchant / Vendor Name', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)),
                      onChanged: (val) => merchantName = val,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField(
                      initialValue: category,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: 'Category', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)),
                      items: ['Inventory / Raw Material', 'Staff Salary', 'Electricity / Rent', 'Maintenance', 'Other']
                          .map((c) => DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: (val) => setStateSB(() => category = val?.toString() ?? category),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: 'Amount (₹)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)),
                      onChanged: (val) => amountStr = val,
                    ),
                    const SizedBox(height: 12),
                    Container(
                      decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(12)),
                      child: Column(
                        children: [
                          CheckboxListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                            title: const Text('Add to Inventory Stock', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            value: addToInventory,
                            activeColor: const Color(0xFF4318FF),
                            onChanged: (val) => setStateSB(() => addToInventory = val ?? false),
                          ),
                          if (addToInventory)
                            Padding(
                              padding: const EdgeInsets.only(left: 16, right: 16, bottom: 16),
                              child: Row(
                                children: [
                                  Expanded(
                                    flex: 2,
                                    child: TextField(
                                      decoration: InputDecoration(labelText: 'Quantity', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)),
                                      keyboardType: TextInputType.number,
                                      onChanged: (v) => invQty = v,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    flex: 1,
                                    child: DropdownButtonFormField(
                                      isExpanded: true,
                                      initialValue: invUnit,
                                      decoration: InputDecoration(border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)),
                                      items: ['Kg', 'Ltr', 'Pkt', 'Pcs', 'Gm'].map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                                      onChanged: (v) => setStateSB(() => invUnit = v?.toString() ?? invUnit),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444), foregroundColor: Colors.white),
                onPressed: () async {
                  final cleanTitle = title.trim();
                  final parsedAmount = double.tryParse(amountStr.trim())?.round() ?? 0;
                  final cleanMerchant = merchantName.trim().isEmpty ? 'General' : merchantName.trim();
                  if (cleanTitle.isEmpty || parsedAmount <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Expense title aur valid amount daalein'),
                        backgroundColor: Colors.orange,
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                    return;
                  }
                  if (cleanTitle.isNotEmpty && parsedAmount > 0) {
                    Navigator.pop(dialogContext);
                    try {
                      await _cds.addExpense(
                        title: cleanTitle,
                        amount: parsedAmount,
                        category: category,
                        merchantName: cleanMerchant,
                        addedBy: _staffName,
                      );

                      if (addToInventory) {
                        await _cds.addInventoryItem(title, double.tryParse(invQty) ?? 1.0, invUnit);
                      }
                      _showSafeNotification('Success', 'Expense Added Successfully!', Icons.check_circle, Colors.green, '');
                    } catch (e) {
                      _showSafeNotification('Error', e.toString(), Icons.error, Colors.red, '');
                    }
                  } else {
                    _showSafeNotification('Incomplete', 'Please fill all fields!', Icons.warning, Colors.orange, '');
                  }
                },
                child: const Text('Add Expense'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showTakeawayDialog() async {
    String customerName = '';
    String customerPhone = '';

    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.all(16),
        title: const Text('New Takeaway', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF2B3674))),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Customer Name (Optional)',
                    prefixIcon: const Icon(Icons.person, color: Color(0xFF4318FF)),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    filled: true,
                    fillColor: const Color(0xFFF4F7FE),
                  ),
                  onChanged: (val) => customerName = val,
                ),
                const SizedBox(height: 12),
                TextField(
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'Mobile Number (Optional)',
                    prefixIcon: const Icon(Icons.phone, color: Color(0xFF4318FF)),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    filled: true,
                    fillColor: const Color(0xFFF4F7FE),
                  ),
                  onChanged: (val) => customerPhone = val,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF05CD99), foregroundColor: Colors.white),
            onPressed: () async {
              final dialogNavigator = Navigator.of(c);
              final custInfo = [customerName.trim(), customerPhone.trim()].where((v) => v.isNotEmpty).join(' • ');

              try {
                final session = await _cds.createTakeawaySession(openedBy: _staffName, customerInfo: custInfo);
                if (!mounted) return;
                if (customerPhone.trim().isNotEmpty) {
                  await _cds.addCustomer(customerName.trim(), customerPhone.trim());
                }
                if (!mounted) return;

                final newSessionId = session['id'].toString();
                setState(() {
                  _refreshMenuStream();
                  _selectedSessionId = newSessionId;
                  _sessionOrdersStream = _cds.streamAllOrdersForSession(newSessionId);
                  _selectedTable = session['session_label'].toString();
                  _returnToNotepad = _isMenuMode ? _returnToNotepad : _isNotepadMode;
                  _isMenuMode = true;
                  _isNotepadMode = false;
                  _cartList.clear();
                });

                dialogNavigator.pop();
                if (MediaQuery.of(context).size.width < 1000) {
                  _scaffoldKey.currentState?.openEndDrawer();
                }
              } catch (e) {
                _showSafeNotification('Takeaway Error', e.toString(), Icons.error, Colors.red, '');
              }
            },
            child: const Text('Start Order', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<Map<String, dynamic>> _loadThermalBillData(Map orderObj) async {
    final settingsRaw = await _cds.getShopSettings();
    final Map settings = settingsRaw is Map
        ? settingsRaw
        : {'shop_name': 'MY RESTAURANT', 'address': '', 'phone': ''};

    final String sid =
        (orderObj['session_id'] ?? _selectedSessionId ?? '').toString().trim();
    final String tableLabel =
        (orderObj['order_type'] ?? _selectedTable ?? 'Table').toString();

    List<Map<String, dynamic>> sourceOrders = [];
    try {
      if (sid.isNotEmpty) {
        final rows = await _cds.client
            .from('orders')
            .select('items_detail, status, order_type')
            .eq('session_id', sid)
            .neq('status', 'CANCELLED')
            .order('created_at', ascending: true);
        sourceOrders = (rows as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .where((o) {
              final st = (o['status'] ?? '').toString().toUpperCase();
              return st != 'PAID' && st != 'COMPLETED' && st != 'CANCELLED';
            })
            .toList();
      }
    } catch (_) {}

    if (sourceOrders.isEmpty) {
      sourceOrders = _currentActiveOrders.where((o) {
        final st = (o['status'] ?? '').toString().toUpperCase();
        if (st == 'CANCELLED' || st == 'PAID' || st == 'COMPLETED') {
          return false;
        }
        if (sid.isNotEmpty) {
          return (o['session_id'] ?? '').toString().trim() == sid;
        }
        return (o['order_type'] ?? '').toString().trim() == tableLabel.trim();
      }).toList();
    }

    if (sourceOrders.isEmpty) {
      sourceOrders = [Map<String, dynamic>.from(orderObj)];
    }

    final List<Map<String, dynamic>> mergedItems = [];
    final Map<String, int> itemIndexByKey = {};

    void addLineItem({
      required String name,
      required int price,
      required int qty,
      required bool isParcel,
      required bool isCounter,
    }) {
      if (qty <= 0) return;
      final key = '${name.trim().toLowerCase()}|$price|$isParcel|$isCounter';
      if (itemIndexByKey.containsKey(key)) {
        final idx = itemIndexByKey[key]!;
        mergedItems[idx]['qty'] = (mergedItems[idx]['qty'] as int) + qty;
      } else {
        itemIndexByKey[key] = mergedItems.length;
        mergedItems.add({
          'item_name': name,
          'price': price,
          'qty': qty,
          'is_parcel': isParcel,
          'kitchen_name': isCounter ? 'Counter' : '',
        });
      }
    }

    for (final ord in sourceOrders) {
      final rawItems = (ord['items_detail'] as List?) ?? [];
      for (final raw in rawItems) {
        if (raw is! Map) continue;
        final String name =
            (raw['item_name'] ?? raw['name'] ?? '').toString().trim();
        if (name.isEmpty) continue;
        final String st = (raw['status'] ?? '').toString().toUpperCase();
        final bool isCancelled = st == 'CANCELLED';
        final bool isService =
            name.startsWith('SERVICE:') || name.startsWith('URGENT:');
        if (isCancelled || isService) continue;

        final int price =
            (num.tryParse((raw['price'] ?? 0).toString()) ?? 0).round();
        final int qty =
            (num.tryParse((raw['qty'] ?? raw['quantity'] ?? 1).toString()) ?? 1)
                .round();
        final bool isParcel = raw['is_parcel'] == true;
        final bool isCounter =
            (raw['kitchen_name'] ?? '').toString() == 'Counter';
        addLineItem(
          name: name,
          price: price,
          qty: qty,
          isParcel: isParcel,
          isCounter: isCounter,
        );
      }
    }

    for (final c in _cartList) {
      final itemMap = c['item'] is Map ? (c['item'] as Map) : const {};
      final String name =
          (itemMap['item_name'] ?? itemMap['name'] ?? '').toString().trim();
      if (name.isEmpty) continue;
      final int price =
          (num.tryParse((itemMap['price'] ?? 0).toString()) ?? 0).round();
      final int qty =
          (num.tryParse((c['quantity'] ?? c['qty'] ?? 1).toString()) ?? 1)
              .round();
      final bool isParcel = c['is_parcel'] == true;
      final bool isCounter =
          (itemMap['kitchen_name'] ?? '').toString() == 'Counter';
      addLineItem(
        name: name,
        price: price,
        qty: qty,
        isParcel: isParcel,
        isCounter: isCounter,
      );
    }

    int grandTotal = 0;
    for (final item in mergedItems) {
      grandTotal += (item['price'] as int) * (item['qty'] as int);
    }

    return {
      'settings': settings,
      'items': mergedItems,
      'grandTotal': grandTotal,
      'tableLabel': tableLabel,
    };
  }

  Future<void> _printThermalPdf({
    required String shopName,
    required String shopAddress,
    required String shopPhone,
    required String tableLabel,
    required List<Map<String, dynamic>> printableItems,
    required int grandTotal,
    required String upiUri,
  }) async {
    try {
      final doc = pw.Document();
      final regularFont = pw.Font.courier();
      final boldFont = pw.Font.courierBold();
      final timeStr = formatToAMPM(DateTime.now().toIso8601String());

      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat(80 * PdfPageFormat.mm, 297 * PdfPageFormat.mm, marginAll: 5 * PdfPageFormat.mm).copyWith(
            marginLeft: 10,
            marginRight: 10,
            marginTop: 10,
            marginBottom: 10,
          ),
          build: (pw.Context ctx) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                pw.Text(
                  shopName,
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(font: boldFont, fontSize: 13),
                ),
                if (shopAddress.isNotEmpty)
                  pw.Text(
                    shopAddress,
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(font: regularFont, fontSize: 8),
                  ),
                if (shopPhone.isNotEmpty)
                  pw.Text(
                    'Phone: $shopPhone',
                    style: pw.TextStyle(font: regularFont, fontSize: 8),
                  ),
                pw.Divider(thickness: 0.8),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Expanded(
                      child: pw.Text(
                        'Table: $tableLabel',
                        style: pw.TextStyle(font: boldFont, fontSize: 9),
                      ),
                    ),
                    pw.Text(
                      timeStr,
                      style: pw.TextStyle(font: regularFont, fontSize: 8),
                    ),
                  ],
                ),
                pw.Divider(thickness: 0.8),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Item',
                        style: pw.TextStyle(font: boldFont, fontSize: 9)),
                    pw.Text('Amt',
                        style: pw.TextStyle(font: boldFont, fontSize: 9)),
                  ],
                ),
                pw.SizedBox(height: 4),
                ...printableItems.map((item) {
                  final int p = item['price'] as int;
                  final int q = item['qty'] as int;
                  final bool isCounter = item['kitchen_name'] == 'Counter';
                  final String packTag =
                      (item['is_parcel'] == true && !isCounter) ? ' (Pack)' : '';
                  return pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 3),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Expanded(
                          child: pw.Text(
                            '${q}x ${item['item_name']}$packTag',
                            style: pw.TextStyle(font: regularFont, fontSize: 9),
                          ),
                        ),
                        pw.SizedBox(width: 6),
                        pw.Text(
                          'Rs.${p * q}',
                          style: pw.TextStyle(font: regularFont, fontSize: 9),
                        ),
                      ],
                    ),
                  );
                }),
                pw.Divider(thickness: 0.8),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('GRAND TOTAL:',
                        style: pw.TextStyle(font: boldFont, fontSize: 11)),
                    pw.Text('Rs.$grandTotal',
                        style: pw.TextStyle(font: boldFont, fontSize: 11)),
                  ],
                ),
                if (_shopUpiId.isNotEmpty && grandTotal > 0) ...[
                  pw.SizedBox(height: 8),
                  pw.Text('SCAN TO PAY',
                      style: pw.TextStyle(font: boldFont, fontSize: 9)),
                  pw.SizedBox(height: 4),
                  pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: upiUri,
                    width: 85,
                    height: 85,
                  ),
                ],
                pw.SizedBox(height: 8),
                pw.Text(
                  '*** THANK YOU VISIT AGAIN ***',
                  style: pw.TextStyle(font: regularFont, fontSize: 8),
                ),
              ],
            );
          },
        ),
      );

      final safeName = tableLabel.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      await Printing.layoutPdf(
        name: 'Bill_$safeName',
        usePrinterSettings: true,
        onLayout: (PdfPageFormat format) async => doc.save(),
      );
    } catch (e) {
      if (mounted) {
        _showSafeNotification(
            'Print Error', 'Print open nahi hua: $e', Icons.error, Colors.red, '');
      }
    }
  }

  void _showThermalPrintPreview(Map orderObj) {
    final billFuture = _loadThermalBillData(orderObj);

    showDialog(
      context: context,
      builder: (c) => FutureBuilder<Map<String, dynamic>>(
        future: billFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Dialog(
              backgroundColor: Colors.white,
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('Loading complete bill...'),
                  ],
                ),
              ),
            );
          }

          final data = snapshot.data ?? {};
          final Map settings = (data['settings'] as Map?) ??
              {'shop_name': 'MY RESTAURANT', 'address': '', 'phone': ''};
          final List<Map<String, dynamic>> printableItems =
              List<Map<String, dynamic>>.from((data['items'] as List?) ?? []);
          final int grandTotal = (data['grandTotal'] as int?) ?? 0;
          final String tableLabel =
              (data['tableLabel'] ?? orderObj['order_type'] ?? 'Table')
                  .toString();

          final String shopName =
              (settings['shop_name'] ?? 'MY RESTAURANT').toString().toUpperCase();
          final String shopAddress = (settings['address'] ?? '').toString();
          final String shopPhone = (settings['phone'] ?? '').toString();

          final String upiUri =
              'upi://pay?pa=$_shopUpiId&pn=${Uri.encodeComponent(_shopName)}&am=$grandTotal&cu=INR';
          final String encodedUpiUri = Uri.encodeComponent(upiUri);

          return Dialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(0)),
            child: Container(
              width: 320,
              padding: const EdgeInsets.all(20),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.receipt_long, size: 40, color: Colors.black),
                    const SizedBox(height: 8),
                    Text(shopName,
                        style: const TextStyle(
                            fontFamily: 'Courier',
                            fontSize: 18,
                            fontWeight: FontWeight.bold),
                        textAlign: TextAlign.center),
                    if (shopAddress.isNotEmpty)
                      Text(shopAddress,
                          style: const TextStyle(
                              fontFamily: 'Courier', fontSize: 12),
                          textAlign: TextAlign.center),
                    if (shopPhone.isNotEmpty)
                      Text('Phone: $shopPhone',
                          style: const TextStyle(
                              fontFamily: 'Courier', fontSize: 12)),
                    const Divider(color: Colors.black, thickness: 1, height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text('Table: $tableLabel',
                              style: const TextStyle(
                                  fontFamily: 'Courier',
                                  fontWeight: FontWeight.bold),
                              overflow: TextOverflow.ellipsis),
                        ),
                        Text(formatToAMPM(DateTime.now().toIso8601String()),
                            style: const TextStyle(
                                fontFamily: 'Courier', fontSize: 10)),
                      ],
                    ),
                    const Divider(color: Colors.black, thickness: 1, height: 20),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Item',
                            style: TextStyle(
                                fontFamily: 'Courier',
                                fontWeight: FontWeight.bold)),
                        Text('Amt',
                            style: TextStyle(
                                fontFamily: 'Courier',
                                fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ...printableItems.map((item) {
                      final int p = item['price'] as int;
                      final int q = item['qty'] as int;
                      final bool isCounter = item['kitchen_name'] == 'Counter';
                      final int rowTotal = p * q;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '${q}x ${item['item_name']} ${item['is_parcel'] == true && !isCounter ? "(Pack)" : ""}',
                                style: const TextStyle(
                                    fontFamily: 'Courier', fontSize: 12),
                              ),
                            ),
                            Text('₹$rowTotal',
                                style: const TextStyle(
                                    fontFamily: 'Courier', fontSize: 12)),
                          ],
                        ),
                      );
                    }),
                    const Divider(color: Colors.black, thickness: 1, height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('GRAND TOTAL:',
                            style: TextStyle(
                                fontFamily: 'Courier',
                                fontWeight: FontWeight.bold,
                                fontSize: 16)),
                        Flexible(
                          child: Text(
                            '₹$grandTotal',
                            textAlign: TextAlign.right,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontFamily: 'Courier',
                                fontWeight: FontWeight.bold,
                                fontSize: 16),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (_shopUpiId.isNotEmpty && grandTotal > 0) ...[
                      const Text('SCAN TO PAY',
                          style: TextStyle(
                              fontFamily: 'Courier',
                              fontWeight: FontWeight.bold,
                              fontSize: 12)),
                      const SizedBox(height: 6),
                      Image.network(
                          'https://api.qrserver.com/v1/create-qr-code/?size=150x150&data=$encodedUpiUri',
                          width: 120,
                          height: 120),
                      const SizedBox(height: 12),
                    ],
                    const Text('*** THANK YOU VISIT AGAIN ***',
                        style: TextStyle(fontFamily: 'Courier', fontSize: 10)),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                            child: OutlinedButton(
                                onPressed: () => Navigator.pop(c),
                                child: const Text('Close'))),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () async {
                              Navigator.pop(c);
                              await _printThermalPdf(
                                shopName: shopName,
                                shopAddress: shopAddress,
                                shopPhone: shopPhone,
                                tableLabel: tableLabel,
                                printableItems: printableItems,
                                grandTotal: grandTotal,
                                upiUri: upiUri,
                              );
                            },
                            icon: const Icon(Icons.print, size: 16),
                            label: const Text('PRINT'),
                            style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.black,
                                foregroundColor: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _sendKOT(int newCartTotal) async {
    if (_isSending || _cartList.isEmpty) return;

    if (_selectedSessionId == null || _selectedTable == null) {
      _showSafeNotification('Session Not Selected', 'Pehle customer table/session select karein.', Icons.warning, Colors.orange, '');
      return;
    }

    _isSending = true;
    final cartSnapshot = _cartList.toList();
    final bool keepNotepadOpen = _isMenuMode ? _returnToNotepad : _isNotepadMode;
    final bool isDirectBill = _isDirectBillMode;
    final bool isOwnerGuest = _isOwnerGuestOrder;
    setState(() {
      _cartList.clear();
      _isDirectBillMode = false;
      _isMenuMode = false;
      _isNotepadMode = keepNotepadOpen;
      _isOwnerGuestOrder = false;
    });

    final nav = Navigator.of(context);
    final bool isCompact = MediaQuery.of(context).size.width < 1000;

    try {
      String currentTime = DateTime.now().toUtc().toIso8601String();

      final itemsFormatted = cartSnapshot.map((v) {
        final mapV = v as Map;
        final itemMap = mapV['item'] as Map;
        bool isCounterItem = itemMap['kitchen_name'] == 'Counter';
        String uniqueId = (10000 + Random().nextInt(90000)).toString();

        return {
          'uid': uniqueId,
          'added_at': currentTime,
          'item_name': itemMap['item_name'],
          'price': calculateItemPrice(Map<String, dynamic>.from(itemMap), mapV['note'] ?? ''),
          'qty': mapV['quantity'],
          'kitchen_name': isDirectBill ? 'Counter' : (itemMap['kitchen_name'] ?? 'General'),
          'status': isDirectBill ? 'SERVED' : (isCounterItem ? 'READY' : 'PENDING'),
          'is_parcel': mapV['is_parcel'] == true,
          'src_device': _localDeviceId,
          'note': isOwnerGuest
              ? ((mapV['note'] ?? '').toString().trim().isEmpty
                  ? 'OWNER GUEST - ₹0'
                  : '${(mapV['note'] ?? '').toString().trim()} • OWNER GUEST - ₹0')
              : (mapV['note'] ?? ''),
        };
      }).toList();

      final int orderId = await _cds.createKOT(
        sessionId: _selectedSessionId!,
        orderType: _selectedTable!,
        items: itemsFormatted,
        totalAmount: isOwnerGuest ? 0 : newCartTotal,
        staffName: _staffName,
        createdBy: _staffName,
        isFromCounter: isDirectBill,
      );

      if (!mounted) return;

      if (isCompact && nav.canPop()) {
        nav.pop();
      }

      _showSafeNotification(
        'KOT Sent! 🚀',
        'KOT #$orderId routed to kitchen.',
        Icons.check_circle,
        const Color(0xFF05CD99),
        '',
      );
    } catch (e) {
      if (mounted) {
        setState(() => _cartList.addAll(cartSnapshot));
        _showSafeNotification('Error Sending KOT', e.toString(), Icons.error, Colors.red, '');
      }
    } finally {
      _isSending = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _settleTable(
    int orderId,
    int dueAmount,
    int paidAmount,
    int grandTotal,
    bool isOrderPaid,
  ) async {
    if (!isOrderPaid && dueAmount > 0) {
      _showPaymentMethodDialog(orderId, dueAmount, paidAmount, grandTotal, isSettling: true);
    } else {
      if (_selectedSessionId == null) {
        _showSafeNotification('Cannot Settle', 'Selected customer session nahi mila.', Icons.error, Colors.red, _selectedTable ?? '');
        return;
      }

      final nav = Navigator.of(context);
      final bool isCompact = MediaQuery.of(context).size.width < 1000;

      setState(() => _isSettling = true);
      try {
        final settledSessionId = _selectedSessionId!;
        await _cds.finalizeAndSaveOrder(sessionId: settledSessionId);

        if (!mounted) return;
        _playAlert('settle.mp3');
        setState(() {
          _currentActiveOrders.removeWhere((order) => order['session_id']?.toString() == settledSessionId);
          _selectedTable = null;
          _selectedSessionId = null;
          _isSettling = false;
          _isNotepadMode = false;
        });
        _showSafeNotification('Table Settled', 'Bill finalized and table cleared', Icons.task_alt, const Color(0xFF4318FF), '');

        if (isCompact) nav.pop();
      } catch (e) {
        if (mounted) _showSafeNotification('Settlement Failed', e.toString(), Icons.error, Colors.red, _selectedTable ?? '');
      } finally {
        if (mounted) setState(() => _isSettling = false);
      }
    }
  }

  Widget _buildGlobalSearchResults() {
    return StreamBuilder(
      stream: _ordersStream,
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final orders = (snapshot.data as List?) ?? [];
        List matchingItems = [];
        for (var order in orders) {
          for (var item in ((order['items_detail'] as List?) ?? [])) {
            if (item['status'] != 'CANCELLED') {
              if (item['item_name'].toString().toLowerCase().contains(_globalSearchQuery) ||
                  order['order_type'].toString().toLowerCase().contains(_globalSearchQuery)) {
                matchingItems.add({'table': order['order_type'], 'item': item, 'order_id': order['id']});
              }
            }
          }
        }
        if (matchingItems.isEmpty) {
          return const Center(child: Text('No active orders match your search.', style: TextStyle(fontSize: 16, color: Colors.grey)));
        }

        return ListView.builder(
          padding: const EdgeInsets.all(24),
          itemCount: matchingItems.length,
          itemBuilder: (c, i) {
            final match = matchingItems[i];
            final item = match['item'];
            bool isParcel = item['is_parcel'] == true;
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: isParcel ? Colors.orange.shade50 : const Color(0xFFEEF2FF),
                  child: Icon(isParcel ? Icons.takeout_dining : Icons.table_bar, color: isParcel ? Colors.orange : const Color(0xFF4318FF)),
                ),
                title: Text('${item['qty']}x ${item['item_name']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                subtitle: Text('Table/Token: ${match['table']} • Status: ${item['status']}'),
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: isParcel ? Colors.orange : const Color(0xFF4318FF), borderRadius: BorderRadius.circular(12)),
                  child: Text(isParcel ? 'PARCEL' : 'DINE-IN', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _pickCartAddons(int idx) async {
    if (idx < 0 || idx >= _cartList.length) return;
    final entry = Map<String, dynamic>.from(_cartList[idx] as Map);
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
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final screenWidth = constraints.maxWidth;
        final bool isMobile = screenWidth < 700;
        final bool isTablet = screenWidth >= 700 && screenWidth < 1200;
        final int gridColumns = isMobile ? 2 : (isTablet ? 3 : 5);
        final double dynamicAspectRatio = isMobile ? 0.9 : 1.1;

        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: const Color(0xFFF8FAFC),
          endDrawer: isMobile || isTablet
              ? Drawer(
                  width: isMobile ? screenWidth * 0.9 : 450,
                  child: RightSidebar(
                    selectedTable: _selectedTable,
                    selectedSessionId: _selectedSessionId,
                    ordersStream: _ordersStream,
                    allOrdersStream: _sessionOrdersStream,
                    openSessionsStream: _openSessionsStream,
                    currentActiveOrders: _currentActiveOrders,
                    cartList: _cartList,
                    isSending: _isSending,
                    isSettling: _isSettling,
                    isPaying: _isPaying,
                    onTableChanged: (val) => setState(() => _selectedTable = val.toString()),
                    onSessionSelected: (sessionId, label) {
                      setState(() {
                        _selectedSessionId = sessionId.toString();
                        _selectedTable = label.toString();
                        _sessionOrdersStream = _cds.streamAllOrdersForSession(_selectedSessionId!);
                        _cartList.clear();
                      });
                    },
                    onTransferTable: (val) => _showTransferTableDialog(val.toString()),
                    onSplitTable: _splitCurrentTable,
                    onCancelTable: _cancelEntireTable,
                    onDirectBillItem: _showDirectBillItemPicker,
                    isDirectBillMode: _isDirectBillMode,
                    onAddWater: () => _showWaterOptionsDialog(),
                    onAddPack: () {
                      setState(() {
                        _cartList.add({
                          'item': {'id': DateTime.now().millisecondsSinceEpoch, 'item_name': 'Leftover Packing', 'price': 10, 'kitchen_name': 'Counter'},
                          'quantity': 1,
                          'is_parcel': false,
                          'note': '',
                        });
                      });
                    },
                    onAddCustom: () => _showCustomItemDialog(),
                    onPickAddons: _pickCartAddons,
                    onEditNote: (idx) => _showNoteOnlyDialog(idx),
                    onEditPrice: (idx) => _showPriceOnlyDialog(idx),
                    onToggleParcel: (idx) => setState(() => _cartList[idx]['is_parcel'] = !(_cartList[idx]['is_parcel'] == true)),
                    onRemoveCartItem: (idx) => setState(() => _cartList.removeAt(idx)),
                    onUpdateCartQty: (idx, newQty) => setState(() {
                      final i = idx;
                      final q = newQty;
                      if (q > 0) {
                        _cartList[i]['quantity'] = q;
                      } else {
                        _cartList.removeAt(i);
                      }
                    }),
                    onOpenMenu: () {
                      setState(() {
                        _refreshMenuStream();
                        _returnToNotepad = _isMenuMode ? _returnToNotepad : _isNotepadMode;
                        _isDirectBillMode = false;
                        _isMenuMode = true;
                        _isNotepadMode = false;
                      });
                      if (MediaQuery.of(context).size.width < 1000) Navigator.pop(context);
                    },
                    onSendKOT: (newCartTotal) => _sendKOT(newCartTotal),
                    onPrint: (orderObj) => _showThermalPrintPreview(orderObj as Map),
                    onPay: (orderId, due, paid, total) => _showPaymentMethodDialog(orderId, due, paid, total),
                    onSettle: (orderId, due, paid, total, isPaid) => _settleTable(orderId, due, paid, total, isPaid == true),
                    onUpdateKitchenQty: (orderId, items, idx, qty) async {
                      final itemList = items;
                      final q = qty;
                      if (q <= 0 && itemList.length == 1) setState(() => _selectedTable = null);
                      await _cds.updateOrderItemQuantity(orderId, itemList, idx, q);
                    },
                    onCancelKitchenItem: (orderId, items, idx, subT, grandT) async {
                      List newDbList = List.from(items);
                      await _cds.cancelOrderItem(orderId, newDbList, idx, (grandT) - (subT));
                      bool allGone = true;
                      for (var i in newDbList) {
                        if (i['status'] != 'CANCELLED') allGone = false;
                      }
                      if (allGone) {
                        setState(() => _selectedTable = null);
                      } else {
                        setState(() {});
                      }
                    },
                  ),
                )
              : null,
          body: SafeArea(
            child: Column(
              children: [
                TopNavBar(
                  isMobile: isMobile,
                  staffName: _staffName,
                  shopName: _shopName,
                  isNotepadMode: _isNotepadMode,
                  globalSearchQuery: _globalSearchQuery,
                  searchController: _globalSearchController,
                  showMobileSearch: _showMobileSearch,
                  notificationCount: _notificationCount,
                  cartListLength: _cartList.length,
                  onTakeawayTap: _showTakeawayDialog,
                  onDirectBillTap: _showDirectBillDialog,
                  onGuestOrderTap: _openGuestOrderChoiceDialog,
                  onToggleView: () => setState(() {
                    _isNotepadMode = !_isNotepadMode;
                    _returnToNotepad = _isNotepadMode;
                    _isMenuMode = false;
                    _selectedTable = null;
                  }),
                  onSearchChanged: (val) => setState(() => _globalSearchQuery = val.toString().toLowerCase()),
                  onClearSearch: () {
                    _globalSearchController.clear();
                    setState(() => _globalSearchQuery = '');
                  },
                  onToggleMobileSearch: () => setState(() => _showMobileSearch = !_showMobileSearch),
                  onSyncData: _syncData,
                  onShowNotifications: _showNotificationPanel,
                  onLogout: _logout,
                  onOpenCartDrawer: () => _scaffoldKey.currentState?.openEndDrawer(),
                  onAddExpenseTap: _showAddExpenseDialog,
                  onMasterKitchenTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const kds.KitchenKdsScreen(isFromCounter: true)),
                    );
                  },
                ),
                QrOrdersLiveStrip(
                  staffName: _staffName,
                  shopName: _shopName,
                  onPlayAlert: () => _playAlert('new_order.mp3'),
                ),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        flex: 7,
                        child: _globalSearchQuery.isNotEmpty
                            ? _buildGlobalSearchResults()
                            : (_isNotepadMode
                                ? NotepadView(
                                    isSmallScreen: MediaQuery.of(context).size.width < 750,
                                    searchController: _notepadSearchController,
                                    searchQuery: _notepadSearchQuery,
                                    ordersStream: _ordersStream,
                                    currentActiveOrders: _currentActiveOrders,
                                    highlightedTable: _highlightedTable,
                                    mobileTabIndex: _notepadMobileTabIndex,
                                    onNewOrder: _openQuickNewOrderDialog,
                                    onSearchChanged: (val) => setState(() => _notepadSearchQuery = val.toString().toLowerCase()),
                                    onTableSelected: (sessionId, val) {
                                      final s = sessionId.toString();
                                      setState(() {
                                        _selectedSessionId = s.isEmpty ? null : s;
                                        _sessionOrdersStream = _selectedSessionId == null
                                            ? Stream<List<Map<String, dynamic>>>.value(const [])
                                            : _cds.streamAllOrdersForSession(_selectedSessionId!);
                                        _selectedTable = val.toString();
                                        _cartList.clear();
                                      });
                                      if (MediaQuery.of(context).size.width < 1000) {
                                        _scaffoldKey.currentState?.openEndDrawer();
                                      }
                                    },
                                    onAddFood: (sessionId, val) {
                                      final s = sessionId.toString();
                                      setState(() {
                                        _refreshMenuStream();
                                        _selectedSessionId = s.isEmpty ? null : s;
                                        _sessionOrdersStream = _selectedSessionId == null
                                            ? Stream<List<Map<String, dynamic>>>.value(const [])
                                            : _cds.streamAllOrdersForSession(_selectedSessionId!);
                                        _selectedTable = val.toString();
                                        _returnToNotepad = _isMenuMode ? _returnToNotepad : _isNotepadMode;
                                        _isMenuMode = true;
                                        _isNotepadMode = false;
                                        _cartList.clear();
                                      });
                                      if (MediaQuery.of(context).size.width < 1000) {
                                        _scaffoldKey.currentState?.openEndDrawer();
                                      }
                                    },
                                    onUpdateKitchenStatus: (orderId, items, idx, status, total, currentStatus) {
                                      _cds.updateKitchenItemStatus(
                                        orderId as int,
                                        items as List,
                                        idx as int,
                                        status.toString(),
                                        total as int,
                                        currentStatus.toString(),
                                      );
                                    },
                                    onMobileTabChanged: (val) => setState(() => _notepadMobileTabIndex = val as int),
                                  )
                                : IndexedStack(
                                    index: _isMenuMode ? 1 : 0,
                                    children: [
                                      TablesView(
                                        zonesStream: _zonesStream,
                                        tablesStream: _tablesStream,
                                        ordersStream: _ordersStream,
                                        selectedArea: _selectedArea,
                                        selectedTable: _selectedTable,
                                        gridColumns: gridColumns,
                                        ratio: dynamicAspectRatio,
                                        onZoneSelected: (val) => setState(() => _selectedArea = val.toString()),
                                        onTableSelected: (id, name) {
                                          _selectPhysicalTable(id, name.toString());
                                          if (MediaQuery.of(context).size.width < 1000) {
                                            _scaffoldKey.currentState?.openEndDrawer();
                                          }
                                        },
                                      ),
                                      MenuView(
                                        menuStream: _menuStream,
                                        selectedTable: _selectedTable,
                                        selectedCategory: _selectedMenuCategory,
                                        searchQuery: _menuSearchQuery,
                                        searchController: _menuSearchController,
                                        gridColumns: gridColumns,
                                        ratio: dynamicAspectRatio,
                                        onBack: () => setState(() {
                                          _isMenuMode = false;
                                          _isNotepadMode = _returnToNotepad;
                                          _menuSearchQuery = '';
                                          _menuSearchController.clear();
                                        }),
                                        onSearchChanged: (val) => setState(() => _menuSearchQuery = val.toString().toLowerCase()),
                                        onClearSearch: () {
                                          _menuSearchController.clear();
                                          setState(() => _menuSearchQuery = '');
                                        },
                                        onCategorySelected: (cat) => setState(() => _selectedMenuCategory = cat.toString()),
                                        onAddToCart: (item, autoParcel) {
                                          final itemMap = Map<String, dynamic>.from(item as Map);
                                          final parcel = autoParcel == true;
                                          setState(() {
                                            final existingIdx = _cartList.indexWhere(
                                              (element) => element['item']['id'] == itemMap['id'] &&
                                                  element['is_parcel'] == parcel &&
                                                  (element['note'] == null || element['note'] == ''),
                                            );
                                            if (existingIdx >= 0) {
                                              _cartList[existingIdx]['quantity']++;
                                            } else {
                                              _cartList.add({
                                                'item': itemMap,
                                                'quantity': 1,
                                                'is_parcel': parcel,
                                                'note': '',
                                              });
                                            }
                                          });
                                        },
                                      ),
                                    ],
                                  )),
                      ),
                      if (!isMobile && !isTablet)
                        Container(
                          width: 420,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border(left: BorderSide(color: Colors.grey.shade200)),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.02),
                                blurRadius: 20,
                                offset: const Offset(-5, 0),
                              ),
                            ],
                          ),
                          child: RightSidebar(
                            selectedTable: _selectedTable,
                            selectedSessionId: _selectedSessionId,
                            ordersStream: _ordersStream,
                            allOrdersStream: _sessionOrdersStream,
                            openSessionsStream: _openSessionsStream,
                            currentActiveOrders: _currentActiveOrders,
                            cartList: _cartList,
                            isSending: _isSending,
                            isSettling: _isSettling,
                            isPaying: _isPaying,
                            onTableChanged: (val) => setState(() => _selectedTable = val.toString()),
                            onSessionSelected: (sessionId, label) {
                              setState(() {
                                _selectedSessionId = sessionId.toString();
                                _selectedTable = label.toString();
                                _sessionOrdersStream = _cds.streamAllOrdersForSession(_selectedSessionId!);
                                _cartList.clear();
                              });
                            },
                            onTransferTable: (val) => _showTransferTableDialog(val.toString()),
                            onSplitTable: _splitCurrentTable,
                            onCancelTable: _cancelEntireTable,
                    onDirectBillItem: _showDirectBillItemPicker,
                    isDirectBillMode: _isDirectBillMode,
                            onAddWater: () => _showWaterOptionsDialog(),
                            onAddPack: () {
                              setState(() {
                                _cartList.add({
                                  'item': {'id': DateTime.now().millisecondsSinceEpoch, 'item_name': 'Leftover Packing', 'price': 10, 'kitchen_name': 'Counter'},
                                  'quantity': 1,
                                  'is_parcel': false,
                                  'note': '',
                                });
                              });
                            },
                            onAddCustom: () => _showCustomItemDialog(),
                            onPickAddons: _pickCartAddons,
                            onEditNote: (idx) => _showNoteOnlyDialog(idx),
                            onEditPrice: (idx) => _showPriceOnlyDialog(idx),
                            onToggleParcel: (idx) => setState(() => _cartList[idx]['is_parcel'] = !(_cartList[idx]['is_parcel'] == true)),
                            onRemoveCartItem: (idx) => setState(() => _cartList.removeAt(idx)),
                            onUpdateCartQty: (idx, newQty) => setState(() {
                              final i = idx;
                              final q = newQty;
                              if (q > 0) {
                                _cartList[i]['quantity'] = q;
                              } else {
                                _cartList.removeAt(i);
                              }
                            }),
                            onOpenMenu: () {
                              setState(() {
                                _refreshMenuStream();
                                _returnToNotepad = _isMenuMode ? _returnToNotepad : _isNotepadMode;
                                _isDirectBillMode = false;
                                _isMenuMode = true;
                                _isNotepadMode = false;
                              });
                              if (MediaQuery.of(context).size.width < 1000) Navigator.pop(context);
                            },
                            onSendKOT: (newCartTotal) => _sendKOT(newCartTotal),
                            onPrint: (orderObj) => _showThermalPrintPreview(orderObj as Map),
                            onPay: (orderId, due, paid, total) => _showPaymentMethodDialog(orderId, due, paid, total),
                            onSettle: (orderId, due, paid, total, isPaid) => _settleTable(orderId, due, paid, total, isPaid == true),
                            onUpdateKitchenQty: (orderId, items, idx, qty) async {
                              final itemList = items;
                              final q = qty;
                              if (q <= 0 && itemList.length == 1) setState(() => _selectedTable = null);
                              await _cds.updateOrderItemQuantity(orderId, itemList, idx, q);
                            },
                            onCancelKitchenItem: (orderId, items, idx, subT, grandT) async {
                              List newDbList = List.from(items);
                              await _cds.cancelOrderItem(orderId, newDbList, idx, (grandT) - (subT));
                              bool allGone = true;
                              for (var i in newDbList) {
                                if (i['status'] != 'CANCELLED') allGone = false;
                              }
                              if (allGone) {
                                setState(() => _selectedTable = null);
                              } else {
                                setState(() {});
                              }
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
