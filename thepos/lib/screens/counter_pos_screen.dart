// File: lib/screens/counter_pos_screen.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audioplayers/audioplayers.dart';
import '../services/database_service.dart';
import '../services/notification_service.dart';
import '../utils/helpers.dart';
import 'splash_screen.dart';
import 'counter/topnav.dart';
import 'kitchen_kds_screen.dart' as kds;

class CounterPosScreen extends StatefulWidget {
  const CounterPosScreen({super.key});
  @override
  State<CounterPosScreen> createState() => _CounterPosScreenState();
}

class _CounterPosScreenState extends State<CounterPosScreen> {
  final CDSEngine _cds = CDSEngine.instance;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  late Stream<List<Map<String, dynamic>>> _menuStream;
  late Stream<List<Map<String, dynamic>>> _ordersStream;
  late Stream<List<Map<String, dynamic>>> _zonesStream;
  late Stream<List<Map<String, dynamic>>> _tablesStream;

  bool _isMenuMode = false;
  bool _isNotepadMode = false;
  bool _isSending = false;
  bool _isSettling = false;
  bool _isPaying = false;
  bool _showMobileSearch = false;

  int _notepadMobileTabIndex = 0;
  String _staffName = '';
  String _shopName = 'THE POS';
  String _shopUpiId = '';

  String? _selectedArea;
  String? _selectedTable;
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

  final List<Map<String, dynamic>> _notifications = [];

  Map<int, int> _orderItemCounts = {};
  bool _isFirstLoad = true;

  final Set<int> _delayedNotifiedOrders = {};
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
      if (mounted) {
        setState(() {
          _shopName = settings['shop_name'] ?? 'THE POS';
          _shopUpiId = prefs.getString('shop_upi_id') ?? '';
        });
      }
    });

    setState(() {
      _menuStream = _cds.streamMenu();
      _ordersStream = _cds.streamActiveOrders();
      _zonesStream = _cds.streamZones();
      _tablesStream = _cds.streamTables();
    });

    _ordersSub = _ordersStream.listen((orders) {
      if (!mounted) return;
      setState(() => _currentActiveOrders = orders);

      try {
        if (_isFirstLoad) {
          _isFirstLoad = false;
          setState(() {
            _orderItemCounts = {
              for (var o in orders) o['id']: (o['items_detail'] as List?)?.length ?? 0
            };
          });
          return;
        }

        for (var order in orders) {
          int id = order['id'];
          List<dynamic> items = order['items_detail'] ?? [];
          int count = items.length;
          String orderTable = order['order_type'].toString();
          int prevCount = _orderItemCounts[id] ?? 0;

          if (prevCount < count) {
            for (int i = prevCount; i < count; i++) {
              String itemName = items[i]['item_name']?.toString() ?? 'Item';
              if (itemName.startsWith('SERVICE:')) {
                String serviceName = itemName.replaceAll('SERVICE:', '').trim();
                _playAlert('service.mp3');
                if (mounted && context.mounted) {
                  showProfessionalTopNotification(
                    context, '🛎 $serviceName', 'Table: $orderTable', Icons.room_service, Colors.orange,
                    onTap: () => _routeToTable(orderTable)
                  );
                }
                _addNotification('Service: $serviceName', orderTable, 'service');
              } else if (prevCount == 0) {
                _playAlert('new_order.mp3');
                if (mounted && context.mounted) {
                  showProfessionalTopNotification(
                    context, '🔔 New Order', '$itemName on $orderTable', Icons.add_circle, const Color(0xFF05CD99),
                    onTap: () => _routeToTable(orderTable)
                  );
                }
                _addNotification('New Order: $itemName', orderTable, 'new');
              } else {
                _playAlert('addon.mp3');
                if (mounted && context.mounted) {
                  showProfessionalTopNotification(
                    context, '➕ Add-On', '$itemName on $orderTable', Icons.library_add, const Color(0xFF4318FF),
                    onTap: () => _routeToTable(orderTable)
                  );
                }
                _addNotification('Add-On: $itemName', orderTable, 'addon');
              }
            }
          }

          if (order['created_at'] != null && !_delayedNotifiedOrders.contains(id)) {
            int minsPassed = DateTime.now().difference(DateTime.parse(order['created_at']).toLocal()).inMinutes;
            bool hasPending = items.any((i) => i['status'] == 'PENDING' || i['status'] == 'PREPARING');
            if (minsPassed >= 25 && hasPending) {
              _playAlert('delay.mp3');
              if (mounted && context.mounted) {
                showProfessionalTopNotification(
                  context, '⚠️ Delayed Order', '$orderTable is waiting over 25 mins', Icons.warning_amber_rounded, Colors.redAccent,
                  onTap: () => _routeToTable(orderTable)
                );
              }
              _addNotification('Delay Warning: Over 25 mins', orderTable, 'delay');
              _delayedNotifiedOrders.add(id);
            }
          }
        }

        if (mounted) {
          setState(() {
            _orderItemCounts = {
              for (var o in orders) o['id']: (o['items_detail'] as List?)?.length ?? 0
            };
            if (_selectedTable != null) {
              String baseName = _selectedTable!.split(' (Split')[0];
              bool tableStillActive = orders.any((o) {
                String ot = o['order_type'].toString();
                return ot == baseName || ot.startsWith('$baseName (Split');
              });
              if (!tableStillActive) {
                _selectedTable = null;
              }
            }
          });
        }
      } catch (e) {
        debugPrint("Stream Error: $e");
      }
    });
  }

  void _routeToTable(String tableName) {
    setState(() {
      _selectedTable = tableName;
      _isMenuMode = false;
      _isNotepadMode = true; 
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
          'type': type
        });
        _notificationCount++;
        if (_notifications.length > 20) {
          _notifications.removeLast();
        }
      });
    }
  }

  void _playAlert(String soundFileName) async {
    try {
      final player = AudioPlayer();
      await player.play(AssetSource(soundFileName));
    } catch (e) {
      debugPrint("Audio Play Error: $e");
    }
  }

  void _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('saved_role');
    await prefs.remove('saved_username');
    await prefs.remove('saved_section');
    if (!mounted) return;
    if (!context.mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const StaffLoginScreen()));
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
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 20,
                offset: const Offset(0, 10),
              )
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
                        Text('Notifications', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF1E293B))),
                      ],
                    ),
                    if (_notifications.isNotEmpty)
                      InkWell(
                        onTap: () {
                          setState(() { _notifications.clear(); });
                          Navigator.pop(c);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(6)),
                          child: const Text('Clear All', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 11)),
                        ),
                      )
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

                          return ListTile(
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
                            title: Text(notif['msg'], style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF334155))),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4.0),
                              child: Text('${notif['table']} • ${notif['time']}', style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.bold)),
                            ),
                          );
                        },
                      ),
              )
            ],
          ),
        ),
      ),
    );
  }

  void _showWaterOptionsDialog(StateSetter setLocalState) {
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
              onTap: () {
                setLocalState(() {
                  setState(() {
                    _cartList.add({
                      'item': {
                        'id': DateTime.now().millisecondsSinceEpoch,
                        'item_name': 'Water (Half Ltr)',
                        'price': 10,
                        'kitchen_name': 'Counter'
                      },
                      'quantity': 1,
                      'is_parcel': isParcel,
                      'note': ''
                    });
                  });
                });
                Navigator.pop(c);
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.water_drop, color: Colors.blue),
              title: const Text('Water Bottle (1 Ltr) - ₹20', style: TextStyle(fontWeight: FontWeight.bold)),
              onTap: () {
                setLocalState(() {
                  setState(() {
                    _cartList.add({
                      'item': {
                        'id': DateTime.now().millisecondsSinceEpoch,
                        'item_name': 'Water (1 Ltr)',
                        'price': 20,
                        'kitchen_name': 'Counter'
                      },
                      'quantity': 1,
                      'is_parcel': isParcel,
                      'note': ''
                    });
                  });
                });
                Navigator.pop(c);
              },
            )
          ],
        ),
      ),
    );
  }

  void _showCustomItemDialog(StateSetter setLocalState) {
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
                )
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
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4318FF),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              if (name.trim().isNotEmpty) {
                setLocalState(() {
                  setState(() {
                    _cartList.add({
                      'item': {
                        'id': DateTime.now().millisecondsSinceEpoch,
                        'item_name': name.trim(),
                        'price': int.tryParse(priceStr) ?? 0,
                        'kitchen_name': 'Counter'
                      },
                      'quantity': 1,
                      'is_parcel': isParcel,
                      'note': 'Custom Item'
                    });
                  });
                });
                Navigator.pop(c);
              }
            },
            child: const Text('Add Item'),
          )
        ],
      ),
    );
  }

  void _showNoteOnlyDialog(int index, StateSetter setLocalState) {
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
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4318FF),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              setLocalState(() {
                setState(() {
                  _cartList[index]['note'] = currentNote;
                });
              });
              Navigator.pop(c);
            },
            child: const Text('Save Note'),
          )
        ],
      ),
    );
  }

  void _showPriceOnlyDialog(int index, StateSetter setLocalState) {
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
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              setLocalState(() {
                setState(() {
                  Map<String, dynamic> updatedItem = Map<String, dynamic>.from(_cartList[index]['item']);
                  updatedItem['price'] = int.tryParse(currentPrice) ?? 0;
                  _cartList[index]['item'] = updatedItem;
                });
              });
              Navigator.pop(c);
            },
            child: const Text('Save Price'),
          )
        ],
      ),
    );
  }

  void _showTransferTableDialog(String currentTable) {
    String? selectedNewTable;
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.all(16),
        title: const Text('Change/Split Table', style: TextStyle(fontWeight: FontWeight.bold)),
        content: SizedBox(
          width: 400,
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: _cds.streamTables(),
            builder: (ctx, snap) {
              if (!snap.hasData) {
                return const CircularProgressIndicator();
              }
              return StatefulBuilder(
                builder: (context, setStateSB) {
                  return DropdownButtonFormField<String>(
                    isExpanded: true,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      filled: true,
                      fillColor: const Color(0xFFF1F5F9),
                    ),
                    hint: const Text('Select Target Table'),
                    items: snap.data!.map((t) => DropdownMenuItem(
                      value: t['table_name'].toString(),
                      child: Text(t['table_name'].toString(), overflow: TextOverflow.ellipsis),
                    )).toList(),
                    onChanged: (val) => setStateSB(() => selectedNewTable = val),
                  );
                },
              );
            },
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
              if (selectedNewTable != null && selectedNewTable != currentTable) {
                Navigator.pop(c);
                bool isOccupied = _currentActiveOrders.any((o) => o['order_type'] == selectedNewTable);
                if (isOccupied) {
                  showDialog(
                    context: context,
                    builder: (mergeDialog) => AlertDialog(
                      title: Text('$selectedNewTable is Occupied!', style: const TextStyle(fontWeight: FontWeight.w900)),
                      content: const Text('MERGE items into the existing bill or SPLIT as new?'),
                      actions: [
                        TextButton(
                          onPressed: () async {
                            Navigator.pop(mergeDialog);
                            int splitNum = 1;
                            while (_currentActiveOrders.any((o) => o['order_type'] == '$selectedNewTable (Split $splitNum)')) {
                              splitNum++;
                            }
                            await _cds.transferTable(currentTable, '$selectedNewTable (Split $splitNum)');
                            if (!mounted) return;
                            setState(() => _selectedTable = '$selectedNewTable (Split $splitNum)');
                          },
                          child: const Text('Create Split Bill', style: TextStyle(color: Colors.orange, fontWeight: FontWeight.bold)),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
                          onPressed: () async {
                            Navigator.pop(mergeDialog);
                            var oldOrder = _currentActiveOrders.firstWhere((o) => o['order_type'] == currentTable);
                            var newOrder = _currentActiveOrders.firstWhere((o) => o['order_type'] == selectedNewTable);
                            List<dynamic> mergedItems = List.from(newOrder['items_detail'])..addAll(oldOrder['items_detail']);
                            int newTotal = (newOrder['total_amount'] as int) + (oldOrder['total_amount'] as int);
                            await _cds.client.from('orders').update({'items_detail': mergedItems, 'total_amount': newTotal}).eq('id', newOrder['id']);
                            await _cds.client.from('orders').delete().eq('id', oldOrder['id']);
                            if (!mounted) return;
                            setState(() => _selectedTable = selectedNewTable);
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Orders Merged!'), backgroundColor: Colors.green));
                          },
                          child: const Text('Merge Bills', style: TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                  );
                } else {
                  await _cds.transferTable(currentTable, selectedNewTable!);
                  if (!mounted) return;
                  setState(() => _selectedTable = selectedNewTable);
                }
              }
            },
            child: const Text('Proceed', style: TextStyle(fontWeight: FontWeight.bold)),
          )
        ],
      ),
    );
  }

  void _showPaymentMethodDialog(int orderId, int dueAmount, int currentPaidAmount, int totalAmount, {bool isSettling = false}) {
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
                    onTap: () => _processPayment(dialogCtx, orderId, 'Cash', dueAmount, currentPaidAmount, totalAmount, isSettling: isSettling),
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
                    onTap: () => _processPayment(dialogCtx, orderId, 'Online', dueAmount, currentPaidAmount, totalAmount, isSettling: isSettling),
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
                  'https://api.qrserver.com/v1/create-qr-code/?size=200x200&data=upi://pay?pa=$_shopUpiId&pn=${Uri.encodeComponent(_shopName)}&am=$dueAmount&cu=INR',
                  width: 150,
                  height: 150,
                  loadingBuilder: (c, child, progress) {
                    if (progress == null) return child;
                    return const SizedBox(
                      width: 150,
                      height: 150,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  },
                  errorBuilder: (c, e, s) => const SizedBox(
                    width: 150,
                    height: 150,
                    child: Center(child: Icon(Icons.qr_code, size: 50, color: Colors.grey)),
                  ),
                ),
              ),
            ]
          ],
        ),
      ),
    );
  }

  void _processPayment(BuildContext dialogCtx, int orderId, String method, int amountBeingPaid, int currentPaidAmount, int grandTotal, {bool isSettling = false}) async {
    Navigator.pop(dialogCtx);
    setState(() => _isPaying = true);
    try {
      int newTotalPaid = currentPaidAmount + amountBeingPaid;
      bool isFullyPaid = newTotalPaid >= grandTotal;

      await _cds.client.from('orders').update({
        'is_paid': isFullyPaid,
        'paid_amount': newTotalPaid,
        'payment_mode': method
      }).eq('id', orderId);
      
      if (!mounted) return;
      _playAlert('paid.mp3');
      
      if (!context.mounted) return;
      showProfessionalTopNotification(
        context, 
        isFullyPaid ? 'Payment Complete ✅' : 'Partial Payment Done ⚠️', 
        'Received ₹$amountBeingPaid via $method', 
        Icons.check_circle, 
        isFullyPaid ? const Color(0xFF05CD99) : Colors.orange
      );
      
      if (isSettling) {
        await Future.delayed(const Duration(milliseconds: 500));
        if (!mounted) return;
        setState(() => _isSettling = true); 
        await _cds.finalizeAndSaveOrder(orderType: _selectedTable!); 
        
        if (!mounted) return;
        _playAlert('settle.mp3');
        setState(() {
          _selectedTable = null;
          _isSettling = false;
        });
        
        if (!context.mounted) return;
        showProfessionalTopNotification(
          context,
          'Table Settled',
          'Bill finalized and table cleared',
          Icons.task_alt,
          const Color(0xFF4318FF),
        );
        if (MediaQuery.of(context).size.width < 1000) {
          Navigator.pop(context);
        }
      }
    } catch (e) {
      if (!context.mounted) return;
      showProfessionalTopNotification(context, 'Error', e.toString(), Icons.error, Colors.red);
    } finally {
      if (mounted) setState(() => _isPaying = false);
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
                      decoration: InputDecoration(
                        labelText: 'Expense Detail (e.g. Milk)',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                      ),
                      onChanged: (val) => title = val,
                    ), 
                    const SizedBox(height: 12), 
                    TextField(
                      decoration: InputDecoration(
                        labelText: 'Merchant / Vendor Name',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                      ),
                      onChanged: (val) => merchantName = val,
                    ), 
                    const SizedBox(height: 12), 
                    DropdownButtonFormField<String>(
                      initialValue: category, 
                      isExpanded: true, 
                      decoration: InputDecoration(
                        labelText: 'Category',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                      ), 
                      items: ['Inventory / Raw Material', 'Staff Salary', 'Electricity / Rent', 'Maintenance', 'Other']
                          .map((c) => DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis))).toList(), 
                      onChanged: (val) => setStateSB(() => category = val!),
                    ), 
                    const SizedBox(height: 12), 
                    TextField(
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Amount (₹)',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                      ),
                      onChanged: (val) => amountStr = val,
                    ),
                    const SizedBox(height: 12),
                    Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          CheckboxListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                            title: const Text('Add to Inventory Stock', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            value: addToInventory,
                            activeColor: const Color(0xFF4318FF),
                            onChanged: (val) => setStateSB(() => addToInventory = val!),
                          ),
                          if (addToInventory) Padding(
                            padding: const EdgeInsets.only(left: 16, right: 16, bottom: 16),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 2,
                                  child: TextField(
                                    decoration: InputDecoration(
                                      labelText: 'Quantity',
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                      filled: true,
                                      fillColor: const Color(0xFFF8FAFC),
                                    ),
                                    keyboardType: TextInputType.number,
                                    onChanged: (v) => invQty = v,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  flex: 1,
                                  child: DropdownButtonFormField<String>(
                                    isExpanded: true,
                                    initialValue: invUnit,
                                    decoration: InputDecoration(
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                      filled: true,
                                      fillColor: const Color(0xFFF8FAFC),
                                    ),
                                    items: ['Kg', 'Ltr', 'Pkt', 'Pcs', 'Gm'].map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                                    onChanged: (v) => setStateSB(() => invUnit = v!),
                                  ),
                                ),
                              ],
                            ),
                          )
                        ],
                      ),
                    )
                  ],
                ),
              ),
            ), 
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
              ), 
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444), foregroundColor: Colors.white), 
                onPressed: () async { 
                  if (title.isNotEmpty && amountStr.isNotEmpty && merchantName.isNotEmpty) { 
                    Navigator.pop(dialogContext); 
                    try { 
                      await _cds.addExpense(title, category, int.parse(amountStr), merchantName); 
                      if (addToInventory) {
                        await _cds.addInventoryItem(title, double.tryParse(invQty) ?? 1.0, invUnit);
                      }
                      if (!context.mounted) return;
                      showProfessionalTopNotification(context, 'Success', 'Expense Added Successfully!', Icons.check_circle, Colors.green); 
                    } catch (e) { 
                      if (!context.mounted) return;
                      showProfessionalTopNotification(context, 'Error', e.toString(), Icons.error, Colors.red); 
                    } 
                  } else { 
                    if (!context.mounted) return;
                    showProfessionalTopNotification(context, 'Incomplete', 'Please fill all fields!', Icons.warning, Colors.orange); 
                  } 
                }, 
                child: const Text('Add Expense'),
              )
            ],
          ); 
        },
      ),
    );
  }

  void _showTakeawayDialog() {
    int nextNumber = 1;
    for (var o in _currentActiveOrders) {
      String type = o['order_type'].toString();
      if (type.startsWith('Takeaway #')) {
        RegExp regExp = RegExp(r'Takeaway #(\d+)'); 
        var match = regExp.firstMatch(type);
        if (match != null) { 
          int num = int.tryParse(match.group(1) ?? '0') ?? 0; 
          if (num >= nextNumber) {
            nextNumber = num + 1; 
          }
        }
      }
    }
    String customerName = '';
    String customerPhone = '';
    showDialog(
      context: context, 
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white, 
        insetPadding: const EdgeInsets.all(16),
        title: Text('New Takeaway #$nextNumber', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF2B3674))), 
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
                )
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
              backgroundColor: const Color(0xFF05CD99),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ), 
            onPressed: () { 
              Navigator.pop(c); 
              if (customerPhone.trim().isNotEmpty) {
                _cds.addCustomer(customerName, customerPhone); 
              }
              String custInfo = customerName.trim();
              if (customerPhone.trim().isNotEmpty) {
                custInfo += custInfo.isEmpty ? customerPhone.trim() : ' • ${customerPhone.trim()}';
              }
              setState(() { 
                _selectedTable = 'Takeaway #$nextNumber${custInfo.isNotEmpty ? ' ($custInfo)' : ''}'; 
                _isMenuMode = true; 
                _isNotepadMode = false; 
                _cartList.clear(); 
              }); 
              if (MediaQuery.of(context).size.width < 1000) {
                _scaffoldKey.currentState?.openEndDrawer(); 
              }
            }, 
            child: const Text('Start Order', style: TextStyle(fontWeight: FontWeight.bold)),
          )
        ],
      ),
    );
  }

  void _showThermalPrintPreview(Map<String, dynamic> orderObj) {
    List<dynamic> items = orderObj['items_detail'] ?? []; 
    int grandTotal = 0;
    int paidAmount = int.tryParse(orderObj['paid_amount']?.toString() ?? '0') ?? 0;
    
    for (var item in items) { 
      if (item['status'] != 'CANCELLED') { 
        int p = int.parse(item['price'].toString()); 
        int q = int.parse(item['qty'].toString()); 
        grandTotal += (p * q); 
      } 
    }
    int dueAmount = grandTotal - paidAmount;
    if (dueAmount < 0) dueAmount = 0;

    showDialog(
      context: context,
      builder: (c) => FutureBuilder<Map<String, dynamic>>(
        future: _cds.getShopSettings(), 
        builder: (context, snapshot) { 
          String shopName = 'LOADING...'; 
          String shopAddress = ''; 
          String shopPhone = ''; 
          
          if (snapshot.connectionState == ConnectionState.done) { 
            final settings = snapshot.data ?? {'shop_name': 'MY RESTAURANT', 'address': '', 'phone': ''}; 
            shopName = settings['shop_name'].toString().toUpperCase(); 
            shopAddress = settings['address'].toString(); 
            shopPhone = settings['phone'].toString(); 
          } 
          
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
                    Text(
                      shopName,
                      style: const TextStyle(fontFamily: 'Courier', fontSize: 18, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ), 
                    if (shopAddress.isNotEmpty)
                      Text(
                        shopAddress,
                        style: const TextStyle(fontFamily: 'Courier', fontSize: 12),
                        textAlign: TextAlign.center,
                      ), 
                    if (shopPhone.isNotEmpty)
                      Text(
                        'Phone: $shopPhone',
                        style: const TextStyle(fontFamily: 'Courier', fontSize: 12),
                      ), 
                    const Divider(color: Colors.black, thickness: 1, height: 20), 
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Table: ${orderObj['order_type']}',
                            style: const TextStyle(fontFamily: 'Courier', fontWeight: FontWeight.bold),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          formatToAMPM(DateTime.now().toIso8601String()),
                          style: const TextStyle(fontFamily: 'Courier', fontSize: 10),
                        ),
                      ],
                    ), 
                    const Divider(color: Colors.black, thickness: 1, height: 20), 
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Item', style: TextStyle(fontFamily: 'Courier', fontWeight: FontWeight.bold)),
                        Text('Amt', style: TextStyle(fontFamily: 'Courier', fontWeight: FontWeight.bold)),
                      ],
                    ), 
                    const SizedBox(height: 10), 
                    ...items.where((i) => i['status'] != 'CANCELLED').map((item) { 
                      int p = int.parse(item['price'].toString()); 
                      int q = int.parse(item['qty'].toString()); 
                      bool isCounter = item['kitchen_name'] == 'Counter'; 
                      int rowTotal = (p * q); 
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '${item['qty']}x ${item['item_name']} ${item['is_parcel'] == true && !isCounter ? "(Pack)" : ""}',
                                style: const TextStyle(fontFamily: 'Courier', fontSize: 12),
                              ),
                            ),
                            Text(
                              '₹$rowTotal',
                              style: const TextStyle(fontFamily: 'Courier', fontSize: 12),
                            ),
                          ],
                        ),
                      ); 
                    }), 
                    const Divider(color: Colors.black, thickness: 1, height: 20), 
                    
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'GRAND TOTAL:',
                          style: TextStyle(fontFamily: 'Courier', fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        Text(
                          '₹$grandTotal',
                          style: const TextStyle(fontFamily: 'Courier', fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                      ],
                    ), 
                    
                    if (paidAmount > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 4.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'PAID AMOUNT:',
                              style: TextStyle(fontFamily: 'Courier', fontSize: 14),
                            ),
                            Text(
                              '- ₹$paidAmount',
                              style: const TextStyle(fontFamily: 'Courier', fontSize: 14),
                            ),
                          ],
                        ),
                      ),
                    
                    if (paidAmount > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 4.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'DUE AMOUNT:',
                              style: TextStyle(fontFamily: 'Courier', fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                            Text(
                              '₹$dueAmount',
                              style: const TextStyle(fontFamily: 'Courier', fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                          ],
                        ),
                      ),

                    const SizedBox(height: 16), 
                    
                    if (_shopUpiId.isNotEmpty && dueAmount > 0) ...[
                      const Text(
                        'SCAN TO PAY',
                        style: TextStyle(fontFamily: 'Courier', fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                      const SizedBox(height: 6),
                      Image.network(
                        'https://api.qrserver.com/v1/create-qr-code/?size=150x150&data=upi://pay?pa=$_shopUpiId&pn=${Uri.encodeComponent(_shopName)}&am=$dueAmount&cu=INR',
                        width: 120,
                        height: 120,
                      ),
                      const SizedBox(height: 12),
                    ],

                    const Text(
                      '*** THANK YOU VISIT AGAIN ***',
                      style: TextStyle(fontFamily: 'Courier', fontSize: 10),
                    ), 
                    const SizedBox(height: 20), 
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(c),
                            child: const Text('Close'),
                          ),
                        ), 
                        const SizedBox(width: 10), 
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: snapshot.connectionState != ConnectionState.done
                                ? null
                                : () { 
                                    Navigator.pop(c); 
                                    if(context.mounted) {
                                      showProfessionalTopNotification(context, 'Command Sent', 'Receipt sent to thermal printer.', Icons.print, Colors.black); 
                                    }
                                  }, 
                            icon: const Icon(Icons.print, size: 16), 
                            label: const Text('PRINT'), 
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.black,
                              foregroundColor: Colors.white,
                            ),
                          ),
                        )
                      ],
                    )
                  ],
                ),
              ),
            ),
          ); 
        },
      ),
    );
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
                  child: _buildRightSidebar(),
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
                  onToggleView: () => setState(() {
                    _isNotepadMode = !_isNotepadMode;
                    _isMenuMode = false;
                    _selectedTable = null;
                  }),
                  onSearchChanged: (val) => setState(() => _globalSearchQuery = val.toLowerCase()),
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
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        flex: 7,
                        child: _globalSearchQuery.isNotEmpty
                            ? _buildGlobalSearchResults()
                            : (_isNotepadMode
                                ? _buildNotepadView()
                                : (_isMenuMode
                                    ? _buildMenuView(gridColumns, dynamicAspectRatio)
                                    : _buildTablesView(gridColumns, dynamicAspectRatio))),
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
                              )
                            ],
                          ),
                          child: _buildRightSidebar(),
                        )
                    ],
                  ),
                )
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildNotepadView() {
    bool isSmallScreen = MediaQuery.of(context).size.width < 750;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 10),
          child: isSmallScreen
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '📋 Live Orders',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF1E293B)),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _notepadSearchController,
                      onChanged: (val) => setState(() => _notepadSearchQuery = val.toLowerCase()),
                      decoration: InputDecoration(
                        hintText: 'Search table or item...',
                        prefixIcon: const Icon(Icons.search, size: 18),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                        contentPadding: const EdgeInsets.symmetric(vertical: 0),
                      ),
                    ),
                  ],
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      '📋 Live Orders Overview',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF1E293B)),
                    ),
                    SizedBox(
                      width: 250,
                      child: TextField(
                        controller: _notepadSearchController,
                        onChanged: (val) => setState(() => _notepadSearchQuery = val.toLowerCase()),
                        decoration: InputDecoration(
                          hintText: 'Search table or item...',
                          prefixIcon: const Icon(Icons.search, size: 18),
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          contentPadding: const EdgeInsets.symmetric(vertical: 0),
                        ),
                      ),
                    )
                  ],
                ),
        ),
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: _ordersStream,
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              
              List<Map<String, dynamic>> allOrders = List.from(snapshot.data ?? []);
              for (var localO in _currentActiveOrders) {
                if (!allOrders.any((streamO) => streamO['id'] == localO['id'])) {
                  allOrders.add(localO);
                }
              }

              final validOrders = allOrders.where((order) {
                final List<dynamic> items = order['items_detail'] ?? [];
                bool matchesSearch = _notepadSearchQuery.isEmpty || 
                                     order['order_type'].toString().toLowerCase().contains(_notepadSearchQuery) || 
                                     items.any((i) => i['item_name'].toString().toLowerCase().contains(_notepadSearchQuery));
                bool hasActiveItems = items.any((i) => i['status'] != 'CANCELLED');
                return matchesSearch && hasActiveItems;
              }).toList();
              
              final tableOrders = validOrders.where((o) => !o['order_type'].toString().startsWith('Takeaway')).toList();
              final takeawayOrders = validOrders.where((o) => o['order_type'].toString().startsWith('Takeaway')).toList();

              Widget buildMobileList(List orders, String emptyMsg) {
                if (orders.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(40),
                      child: Text(
                        emptyMsg,
                        style: const TextStyle(color: Colors.grey, fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  itemCount: orders.length,
                  itemBuilder: (c, i) => _buildNotepadOrderCard(orders[i]),
                );
              }

              if (isSmallScreen) {
                return Column(
                  children: [
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade200,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () => setState(() => _notepadMobileTabIndex = 0),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: _notepadMobileTabIndex == 0 ? const Color(0xFF4318FF) : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: _notepadMobileTabIndex == 0
                                      ? [BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 4)]
                                      : [],
                                ),
                                child: Text(
                                  '🍽️ Dine-In (${tableOrders.length})',
                                  style: TextStyle(
                                    color: _notepadMobileTabIndex == 0 ? Colors.white : Colors.grey.shade700,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: InkWell(
                              onTap: () => setState(() => _notepadMobileTabIndex = 1),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: _notepadMobileTabIndex == 1 ? const Color(0xFFF97316) : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: _notepadMobileTabIndex == 1
                                      ? [BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 4)]
                                      : [],
                                ),
                                child: Text(
                                  '🛍️ Takeaway (${takeawayOrders.length})',
                                  style: TextStyle(
                                    color: _notepadMobileTabIndex == 1 ? Colors.white : Colors.grey.shade700,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          )
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: _notepadMobileTabIndex == 0
                          ? buildMobileList(tableOrders, "No active Dine-in tables.")
                          : buildMobileList(takeawayOrders, "No active Takeaways."),
                    )
                  ],
                );
              }
              
              Widget dineInColumn = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(left: 24, bottom: 12),
                    child: Text(
                      '🍽️ Dine-in Tables',
                      style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 1),
                    ),
                  ),
                  if (tableOrders.isEmpty)
                    const Expanded(child: Center(child: Text("No Dine-In Orders", style: TextStyle(color: Colors.grey))))
                  else
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        itemCount: tableOrders.length,
                        itemBuilder: (c, i) => _buildNotepadOrderCard(tableOrders[i]),
                      ),
                    )
                ],
              );

              Widget takeawayColumn = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(left: 24, bottom: 12),
                    child: Text(
                      '🛍 Takeaways & Parcels',
                      style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFF97316), letterSpacing: 1),
                    ),
                  ),
                  if (takeawayOrders.isEmpty)
                    const Expanded(child: Center(child: Text("No Takeaway Orders", style: TextStyle(color: Colors.grey))))
                  else
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.only(left: 12, right: 24),
                        itemCount: takeawayOrders.length,
                        itemBuilder: (c, i) => _buildNotepadOrderCard(takeawayOrders[i]),
                      ),
                    )
                ],
              );
              
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: dineInColumn),
                  Expanded(child: takeawayColumn),
                ],
              );
            },
          ),
        )
      ],
    );
  }

  Widget _buildNotepadOrderCard(Map<String, dynamic> order) {
    final List<dynamic> items = order['items_detail'] ?? []; 
    String orderStatus = order['status'] ?? ''; 
    String timeStr = order['created_at'] != null ? formatToAMPM(order['created_at']) : "Unknown";
    bool isNew = order['created_at'] != null && DateTime.now().difference(DateTime.parse(order['created_at']).toLocal()).inMinutes <= 3;
    bool isTakeaway = order['order_type'].toString().startsWith('Takeaway');
    
    // 🔥 DUE CALCULATION 🔥
    int grandTotal = 0;
    for (var item in items) {
      if (item['status'] != 'CANCELLED') {
        grandTotal += (int.parse(item['price'].toString()) * int.parse(item['qty'].toString()));
      }
    }
    int paidAmount = int.tryParse(order['paid_amount']?.toString() ?? '0') ?? 0;
    int dueAmount = grandTotal - paidAmount;
    if (dueAmount <= 0) dueAmount = 0;
    bool isOrderPaid = dueAmount == 0 && grandTotal > 0;
    
    int orderMinsPassed = order['created_at'] != null ? DateTime.now().difference(DateTime.parse(order['created_at']).toLocal()).inMinutes : 0;

    // 🔥 NOTIFICATION HIGHLIGHT LOGIC 🔥
    bool isHighlighted = _highlightedTable == order['order_type'].toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: isHighlighted ? Colors.yellow.shade50 : Colors.white, 
        borderRadius: BorderRadius.circular(16), 
        border: Border.all(
          color: isHighlighted ? Colors.yellow.shade600 : (isTakeaway ? Colors.orange.shade200 : Colors.blue.shade100), 
          width: isHighlighted ? 2.5 : 1.5
        ), 
        boxShadow: [
          if (isHighlighted)
            BoxShadow(color: Colors.yellow.withValues(alpha: 0.3), blurRadius: 15, spreadRadius: 2)
          else
            BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))
        ]
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () {
              setState(() => _selectedTable = order['order_type']);
              if (MediaQuery.of(context).size.width < 1000) {
                _scaffoldKey.currentState?.openEndDrawer();
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isHighlighted ? Colors.yellow.shade100 : (isTakeaway ? Colors.orange.shade50 : const Color(0xFFF1F5F9)),
                borderRadius: const BorderRadius.only(topLeft: Radius.circular(14), topRight: Radius.circular(14))
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start, 
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                '${order['order_type']}  |  $timeStr', 
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  color: isTakeaway ? Colors.orange.shade900 : const Color(0xFF1E293B)
                                ), 
                                overflow: TextOverflow.ellipsis,
                                maxLines: 2
                              )
                            ), 
                            if (isNew)
                              Container(
                                margin: const EdgeInsets.only(left: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(color: const Color(0xFFEF4444), borderRadius: BorderRadius.circular(6)),
                                child: const Text('NEW', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold))
                              ),
                            if (isOrderPaid)
                              Container(
                                margin: const EdgeInsets.only(left: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(color: Colors.green, borderRadius: BorderRadius.circular(6)),
                                child: const Text('PAID ✅', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold))
                              )
                          ]
                        ), 
                        if (order['staff_name'] != null && order['staff_name'].toString().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'By: ${order['staff_name']}',
                              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.bold)
                            )
                          )
                      ]
                    )
                  ),
                  ElevatedButton.icon(
                    onPressed: () {
                      setState(() {
                        _selectedTable = order['order_type'];
                        _isMenuMode = true;
                        _isNotepadMode = false;
                      });
                      if (MediaQuery.of(context).size.width < 1000) {
                        _scaffoldKey.currentState?.openEndDrawer();
                      }
                    },
                    icon: const Icon(Icons.add, size: 14),
                    label: const Text('Add', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF4318FF),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                      minimumSize: const Size(0, 32),
                      elevation: 0
                    )
                  )
                ]
              )
            )
          ),
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              children: List.generate(items.length, (idx) {
                final item = items[idx]; 
                if (item['status'] == 'CANCELLED') {
                  return const SizedBox();
                }
                String itemStatus = item['status'] ?? 'PENDING';
                String itemName = item['item_name'].toString();
                bool isParcelItem = item['is_parcel'] == true;
                
                bool matchesQuery = _notepadSearchQuery.isNotEmpty && itemName.toLowerCase().contains(_notepadSearchQuery);
                bool tableMatches = _notepadSearchQuery.isNotEmpty && order['order_type'].toString().toLowerCase().contains(_notepadSearchQuery);
                
                if (_notepadSearchQuery.isNotEmpty && !tableMatches && !matchesQuery) {
                  return const SizedBox();
                }

                bool isItemDelayed = orderMinsPassed >= 25 && (itemStatus == 'PENDING' || itemStatus == 'PREPARING');

                return Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.all(8), 
                  decoration: BoxDecoration(
                    color: matchesQuery ? Colors.yellow.shade200 : (isItemDelayed ? const Color(0xFFFEF2F2) : Colors.transparent), 
                    border: isItemDelayed ? Border.all(color: Colors.red.shade200, width: 1) : null,
                    borderRadius: BorderRadius.circular(8)
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: isItemDelayed ? Colors.white : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(6)
                        ),
                        child: Text(
                          '${item['qty']}x',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: isItemDelayed ? Colors.red.shade900 : const Color(0xFF1E293B)
                          )
                        )
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start, 
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  itemName,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: isItemDelayed ? Colors.red.shade900 : const Color(0xFF334155)
                                  )
                                ),
                                if (isParcelItem && item['kitchen_name'] != 'Counter')
                                  Container(
                                    margin: const EdgeInsets.only(left: 6),
                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                    decoration: BoxDecoration(color: Colors.orange, borderRadius: BorderRadius.circular(4)),
                                    child: const Text('📦 PACK', style: TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold))
                                  ),
                                if (isItemDelayed)
                                  Container(
                                    margin: const EdgeInsets.only(left: 6),
                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                    decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(4)),
                                    child: const Text('LATE', style: TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold))
                                  )
                              ],
                            ), 
                            if (item['note'] != null && item['note'].toString().isNotEmpty)
                              Text(
                                "📝 ${item['note']}",
                                style: TextStyle(
                                  color: isItemDelayed ? Colors.red.shade900 : const Color(0xFFEF4444),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600
                                )
                              )
                          ]
                        )
                      ),
                      if (itemStatus == 'PENDING')
                        InkWell(
                          onTap: () => _cds.updateKitchenItemStatus(order['id'], items, idx, 'PREPARING', grandTotal, orderStatus),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(color: const Color(0xFFF59E0B), borderRadius: BorderRadius.circular(8)),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.play_arrow, size: 14, color: Colors.white),
                                SizedBox(width: 4),
                                Text('Accept', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold))
                              ]
                            )
                          )
                        )
                      else if (itemStatus == 'PREPARING')
                        InkWell(
                          onTap: () => _cds.updateKitchenItemStatus(order['id'], items, idx, 'READY', grandTotal, orderStatus),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(color: const Color(0xFF05CD99), borderRadius: BorderRadius.circular(8)),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.check, size: 14, color: Colors.white),
                                SizedBox(width: 4),
                                Text('Tick', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold))
                              ]
                            )
                          )
                        )
                      else if (itemStatus == 'READY')
                        const Text('Delivered', style: TextStyle(color: Color(0xFF05CD99), fontWeight: FontWeight.bold, fontSize: 12))
                    ]
                  )
                );
              })
            )
          )
        ]
      )
    );
  }

  Widget _buildMenuView(int gridColumns, double ratio) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 10),
          child: Row(
            children: [
              InkWell(
                onTap: () {
                  setState(() {
                    _isMenuMode = false;
                    _menuSearchQuery = '';
                    _menuSearchController.clear();
                  });
                },
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.grey.shade200)
                  ),
                  child: const Icon(Icons.arrow_back_rounded, color: Color(0xFF1E293B), size: 20)
                )
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Add Food', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF1E293B))),
                    Text('Table: ${_selectedTable ?? ''}', style: const TextStyle(fontSize: 12, color: Color(0xFF4318FF), fontWeight: FontWeight.bold))
                  ]
                )
              ),
              Expanded(
                flex: 3,
                child: SizedBox(
                  height: 45,
                  child: TextField(
                    controller: _menuSearchController,
                    onChanged: (val) => setState(() => _menuSearchQuery = val.toLowerCase()),
                    decoration: InputDecoration(
                      hintText: 'Search food...',
                      prefixIcon: const Icon(Icons.fastfood_outlined, size: 20, color: Color(0xFF64748B)),
                      suffixIcon: _menuSearchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.cancel, color: Colors.grey, size: 18),
                              onPressed: () {
                                _menuSearchController.clear();
                                setState(() => _menuSearchQuery = '');
                                FocusScope.of(context).unfocus();
                              }
                            )
                          : null,
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(25), borderSide: BorderSide.none),
                      filled: true,
                      fillColor: Colors.white
                    )
                  )
                )
              )
            ]
          )
        ),
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: _menuStream,
            builder: (c, snapshot) {
              if (!snapshot.hasData || snapshot.data!.isEmpty) {
                return const Center(child: Text('No Menu Items Available'));
              }
              final menuItems = snapshot.data!;
              final Set<String> uniqueCategories = {'All'}; 
              for (var item in menuItems) {
                if (item['category'] != null) {
                  uniqueCategories.add(item['category'].toString());
                }
              }
              final List<String> categoriesList = uniqueCategories.toList();
              final filteredItems = menuItems.where((item) { 
                bool matchesCategory = _selectedMenuCategory == 'All' || item['category'] == _selectedMenuCategory; 
                bool matchesSearch = item['item_name'].toString().toLowerCase().contains(_menuSearchQuery); 
                return matchesCategory && matchesSearch; 
              }).toList();

              return Column(
                children: [
                  Container(
                    height: 55,
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: categoriesList.length,
                      itemBuilder: (c, i) {
                        final cat = categoriesList[i];
                        final isSel = cat == _selectedMenuCategory;
                        return GestureDetector(
                          onTap: () => setState(() => _selectedMenuCategory = cat),
                          child: Container(
                            margin: const EdgeInsets.only(right: 12, bottom: 5),
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isSel ? const Color(0xFF4318FF) : Colors.white,
                              borderRadius: BorderRadius.circular(25),
                              border: Border.all(color: isSel ? Colors.transparent : Colors.grey.shade300),
                              boxShadow: isSel ? [BoxShadow(color: const Color(0xFF4318FF).withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 3))] : []
                            ),
                            child: Text(
                              cat,
                              style: TextStyle(
                                color: isSel ? Colors.white : const Color(0xFF64748B),
                                fontWeight: FontWeight.bold,
                                fontSize: 13
                              )
                            )
                          )
                        );
                      }
                    )
                  ),
                  Expanded(
                    child: GridView.builder(
                      padding: const EdgeInsets.all(24.0),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: gridColumns,
                        crossAxisSpacing: 16,
                        mainAxisSpacing: 16,
                        childAspectRatio: ratio
                      ),
                      itemCount: filteredItems.length,
                      itemBuilder: (c, i) {
                        final item = filteredItems[i];
                        bool isAvail = item['is_available'] == true;
                        return GestureDetector(
                          onTap: () {
                            if (_selectedTable == null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('⚠️ PLEASE SELECT A TABLE FIRST!'), backgroundColor: Colors.red)
                              );
                              return;
                            }
                            if (!isAvail) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Item is Out of Stock!'), backgroundColor: Colors.red)
                              );
                              return;
                            }
                            
                            bool autoParcel = _selectedTable!.startsWith('Takeaway') && item['kitchen_name'] != 'Counter';

                            setState(() {
                              final existingIdx = _cartList.indexWhere(
                                (element) => element['item']['id'] == item['id'] && element['is_parcel'] == autoParcel && (element['note'] == null || element['note'] == '')
                              );
                              if (existingIdx >= 0) {
                                _cartList[existingIdx]['quantity']++;
                              } else {
                                _cartList.add({
                                  'item': Map<String,dynamic>.from(item),
                                  'quantity': 1,
                                  'is_parcel': autoParcel,
                                  'note': ''
                                });
                              }
                            });
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: isAvail ? Colors.white : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: isAvail ? Colors.transparent : Colors.red.shade100, width: 2),
                              boxShadow: [
                                BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10, offset: const Offset(0, 4))
                              ]
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: isAvail ? const Color(0xFFF1F5F9) : Colors.grey.shade200,
                                    shape: BoxShape.circle
                                  ),
                                  child: Icon(Icons.restaurant, size: 24, color: isAvail ? const Color(0xFF4318FF) : Colors.grey.shade400)
                                ),
                                const SizedBox(height: 8),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                                  child: Text(
                                    item['item_name'].toString(),
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                      color: isAvail ? const Color(0xFF1E293B) : Colors.grey
                                    )
                                  )
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '₹${item['price']}',
                                  style: TextStyle(
                                    color: isAvail ? const Color(0xFF05CD99) : Colors.grey,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14
                                  )
                                )
                              ]
                            )
                          )
                        );
                      }
                    )
                  )
                ]
              );
            }
          )
        )
      ]
    );
  }

  Widget _buildTablesView(int gridColumns, double ratio) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 20, 24, 10),
          child: Text('Live Floor Plan', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF1E293B)))
        ),
        Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: _zonesStream,
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const SizedBox();
              }
              final zones = snapshot.data!;
              if (zones.isEmpty) {
                return const Center(child: Text("Add Zones in Master Editor", style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic)));
              }
              if (_selectedArea == null && zones.isNotEmpty) {
                WidgetsBinding.instance.addPostFrameCallback((_) => setState(() => _selectedArea = zones.first['zone_name'].toString()));
              }
              
              return ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: zones.length,
                itemBuilder: (c, i) {
                  final area = zones[i]['zone_name'].toString();
                  final isSelected = area == _selectedArea;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedArea = area),
                    child: Container(
                      margin: const EdgeInsets.only(right: 12, bottom: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSelected ? const Color(0xFF4318FF) : Colors.white,
                        borderRadius: BorderRadius.circular(25),
                        border: Border.all(color: isSelected ? Colors.transparent : Colors.grey.shade300),
                        boxShadow: isSelected ? [BoxShadow(color: const Color(0xFF4318FF).withValues(alpha: 0.3), blurRadius: 8)] : []
                      ),
                      child: Text(
                        area,
                        style: TextStyle(
                          color: isSelected ? Colors.white : const Color(0xFF64748B),
                          fontWeight: FontWeight.bold,
                          fontSize: 14
                        )
                      )
                    )
                  );
                }
              );
            }
          )
        ),
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: _tablesStream,
            builder: (c, tablesSnapshot) {
              if (!tablesSnapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final allTables = tablesSnapshot.data ?? [];
              final tablesInArea = allTables.where((t) => t['zone_name'] == _selectedArea).map((t) => t['table_name'].toString()).toList();
              
              if (tablesInArea.isEmpty) {
                return const Center(child: Text('No tables found in this zone.', style: TextStyle(color: Colors.grey, fontSize: 16)));
              }
              
              return StreamBuilder<List<Map<String, dynamic>>>(
                stream: _ordersStream,
                builder: (c, ordersSnapshot) {
                  List<Map<String, dynamic>> activeOrders = ordersSnapshot.data ?? [];
                  return GridView.builder(
                    padding: const EdgeInsets.all(24.0),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: gridColumns,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      childAspectRatio: ratio
                    ),
                    itemCount: tablesInArea.length,
                    itemBuilder: (c, i) {
                      final tableName = tablesInArea[i];
                      final tableOrders = activeOrders.where((o) => o['order_type'].toString() == tableName || o['order_type'].toString().startsWith('$tableName (Split')).toList();
                      
                      bool isOccupied = tableOrders.isNotEmpty;
                      bool isCurrentlySelected = _selectedTable != null && _selectedTable!.startsWith(tableName);
                      bool isBillRequested = tableOrders.any((o) => o['status'] == 'BILL_REQUESTED');
                      
                      bool isLate = false;
                      int maxMinsPassed = 0;
                      for (var o in tableOrders) { 
                        if (o['created_at'] != null) { 
                          int passed = DateTime.now().difference(DateTime.parse(o['created_at']).toLocal()).inMinutes; 
                          if (passed > maxMinsPassed) {
                            maxMinsPassed = passed; 
                          }
                        } 
                      }
                      if (maxMinsPassed >= 25 && !isBillRequested) {
                        isLate = true;
                      }
                      
                      int tableBillAmount = 0;
                      for (var o in tableOrders) { 
                        for (var item in o['items_detail']) { 
                          if (item['status'] != 'CANCELLED') {
                            tableBillAmount += (int.parse(item['price'].toString()) * int.parse(item['qty'].toString())); 
                          }
                        } 
                      }
                      bool hasMultipleBills = tableOrders.length > 1; 

                      Color boxColor = isLate ? const Color(0xFFFEF2F2) : (isBillRequested ? const Color(0xFFF3E8FF) : (isOccupied ? const Color(0xFFFFF7ED) : Colors.white));
                      Color borderColor = isCurrentlySelected ? const Color(0xFF4318FF) : (isLate ? Colors.red.shade400 : (isBillRequested ? Colors.purple.shade300 : (isOccupied ? Colors.orange.shade300 : Colors.transparent)));
                      Color iconColor = isLate ? Colors.red.shade600 : (isBillRequested ? Colors.purple.shade600 : (isOccupied ? Colors.orange.shade600 : const Color(0xFF94A3B8)));
                      Color textColor = isLate ? Colors.red.shade900 : (isBillRequested ? Colors.purple.shade900 : (isOccupied ? Colors.orange.shade900 : const Color(0xFF1E293B)));

                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            _selectedTable = tableOrders.isNotEmpty ? tableOrders.first['order_type'].toString() : tableName;
                            _isMenuMode = false;
                            _isNotepadMode = false;
                          });
                          if (MediaQuery.of(context).size.width < 1000) {
                            _scaffoldKey.currentState?.openEndDrawer();
                          }
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: boxColor,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: borderColor, width: isCurrentlySelected ? 2 : 1),
                            boxShadow: [
                              BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))
                            ]
                          ),
                          alignment: Alignment.center,
                          child: Padding(
                            padding: const EdgeInsets.all(12.0),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Icon(
                                      isLate ? Icons.warning_amber_rounded : Icons.table_restaurant_rounded,
                                      size: 28,
                                      color: iconColor
                                    ),
                                    if (hasMultipleBills)
                                      Positioned(
                                        right: -6,
                                        top: -6,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                          decoration: BoxDecoration(color: Colors.purple.shade600, borderRadius: BorderRadius.circular(8)),
                                          child: Text('${tableOrders.length}', style: const TextStyle(fontSize: 9, color: Colors.white, fontWeight: FontWeight.bold))
                                        )
                                      )
                                  ]
                                ),
                                const SizedBox(height: 6),
                                Expanded(
                                  child: Text(
                                    tableName.replaceAll(RegExp(r'[^0-9A-Za-z ]'), ''),
                                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: textColor),
                                    textAlign: TextAlign.center,
                                    overflow: TextOverflow.ellipsis
                                  )
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: isLate ? Colors.red.shade500 : (isBillRequested ? Colors.purple.shade500 : (isOccupied ? Colors.orange.shade500 : const Color(0xFFF1F5F9))),
                                    borderRadius: BorderRadius.circular(20)
                                  ),
                                  child: Text(
                                    isLate ? '⚠️ ${maxMinsPassed}M LATE' : (isBillRequested ? 'Bill Req: ₹$tableBillAmount' : (isOccupied ? '₹$tableBillAmount${hasMultipleBills ? ' (${tableOrders.length} bills)' : ''}' : 'Available')),
                                    style: TextStyle(fontSize: 10, color: isOccupied ? Colors.white : const Color(0xFF64748B), fontWeight: FontWeight.bold),
                                    overflow: TextOverflow.ellipsis
                                  )
                                )
                              ]
                            )
                          )
                        )
                      );
                    }
                  );
                }
              );
            }
          )
        )
      ]
    );
  }

  Widget _buildRightSidebar() {
    if (_selectedTable == null) {
      return Container(
        color: Colors.white,
        child: const Center(
          child: Text("Select a table to start billing", style: TextStyle(fontSize: 16, color: Colors.grey, fontWeight: FontWeight.bold))
        )
      );
    }
    
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _ordersStream,
      builder: (c, snapshot) {
        List<Map<String, dynamic>> allActiveOrders = snapshot.data ?? [];
        
        for (var localO in _currentActiveOrders) {
          if (!allActiveOrders.any((streamO) => streamO['id'] == localO['id'])) {
            allActiveOrders.add(localO);
          }
        }

        String baseTableName = _selectedTable!.split(' (Split')[0];
        List<Map<String, dynamic>> tableActiveOrders = allActiveOrders.where((o) => o['order_type'].toString() == baseTableName || o['order_type'].toString().startsWith('$baseTableName (Split')).toList();
        List<String> uniqueTableNames = tableActiveOrders.map((o) => o['order_type'].toString()).toSet().toList();
        Map<String, dynamic>? activeOrderObj;
        
        for (var o in tableActiveOrders) {
          if (o['order_type'] == _selectedTable) {
            activeOrderObj = o; 
            break;
          }
        }
        
        if (activeOrderObj == null && tableActiveOrders.isNotEmpty) {
          activeOrderObj = tableActiveOrders.first;
          final String resolvedTable = activeOrderObj['order_type'].toString();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _selectedTable != resolvedTable) {
              setState(() => _selectedTable = resolvedTable);
            }
          });
        }
        
        List<dynamic> activeItemsList = activeOrderObj?['items_detail'] ?? [];
        int activeOrderId = activeOrderObj?['id'] ?? -1;
        
        // 🔥 DUE CALCULATION 🔥
        int grandTotal = 0;
        for (var item in activeItemsList) {
          if (item['status'] != 'CANCELLED') {
            grandTotal += (int.parse(item['price'].toString()) * int.parse(item['qty'].toString()));
          }
        }
        int paidAmount = int.tryParse(activeOrderObj?['paid_amount']?.toString() ?? '0') ?? 0;
        int dueAmount = grandTotal - paidAmount;
        if (dueAmount < 0) dueAmount = 0;
        
        bool isOrderPaid = dueAmount == 0 && grandTotal > 0;

        int newCartTotal = 0;
        for (var item in _cartList) {
          newCartTotal += (calculateItemPrice(item['item'], item['note'] ?? '') * (item['quantity'] as int));
        }

        String paymentMode = activeOrderObj?['payment_mode']?.toString() ?? '';
        String paidText = paymentMode.isNotEmpty && paymentMode != 'None' ? 'PAID ✅ ($paymentMode)' : 'PAID ✅';

        return Column(
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Colors.grey.shade100))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(Icons.table_bar, color: Color(0xFF4318FF)),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _selectedTable ?? '',
                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1E293B)),
                                overflow: TextOverflow.ellipsis
                              )
                            ),
                            IconButton(
                              icon: const Icon(Icons.multiple_stop, color: Colors.blue),
                              tooltip: 'Change/Split Table',
                              onPressed: () => _showTransferTableDialog(_selectedTable!)
                            )
                          ]
                        )
                      ),
                      if (activeOrderObj != null && isOrderPaid)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(color: Colors.green, borderRadius: BorderRadius.circular(8)),
                          child: Text(
                            paidText,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11)
                          )
                        )
                    ]
                  ),
                  if (uniqueTableNames.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ...uniqueTableNames.map((oType) {
                            bool isSelected = oType == _selectedTable;
                            return GestureDetector(
                              onTap: () => setState(() => _selectedTable = oType),
                              child: Container(
                                margin: const EdgeInsets.only(right: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: isSelected ? const Color(0xFF4318FF) : Colors.white,
                                  border: Border.all(color: const Color(0xFF4318FF)),
                                  borderRadius: BorderRadius.circular(20)
                                ),
                                child: Text(
                                  oType,
                                  style: TextStyle(
                                    color: isSelected ? Colors.white : const Color(0xFF4318FF),
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold
                                  )
                                )
                              )
                            );
                          }),
                          GestureDetector(
                            onTap: () => setState(() {
                              int newSplitNum = uniqueTableNames.length + 1;
                              _selectedTable = '$baseTableName (Split $newSplitNum)';
                            }),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(color: Colors.orange, borderRadius: BorderRadius.circular(20)),
                              child: const Row(
                                children: [
                                  Icon(Icons.call_split, size: 12, color: Colors.white),
                                  SizedBox(width: 4),
                                  Text('Split', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold))
                                ]
                              )
                            )
                          )
                        ]
                      )
                    )
                  ]
                ]
              )
            ),
            
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Colors.grey.shade100))),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => _showWaterOptionsDialog(setState),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(8)),
                        child: const Text('💧 Water', style: TextStyle(color: Colors.blue, fontWeight: FontWeight.bold, fontSize: 12))
                      )
                    )
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          _cartList.add({
                            'item': {'id': DateTime.now().millisecondsSinceEpoch, 'item_name': 'Leftover Packing', 'price': 10, 'kitchen_name': 'Counter'},
                            'quantity': 1,
                            'is_parcel': false,
                            'note': ''
                          });
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(8)),
                        child: const Text('📦 Pack ₹10', style: TextStyle(color: Colors.orange, fontWeight: FontWeight.bold, fontSize: 12))
                      )
                    )
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: InkWell(
                      onTap: () => _showCustomItemDialog(setState),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: const Color(0xFFEEF2FF), borderRadius: BorderRadius.circular(8)),
                        child: const Text('➕ Custom', style: TextStyle(color: Color(0xFF4318FF), fontWeight: FontWeight.bold, fontSize: 12))
                      )
                    )
                  )
                ]
              )
            ),
            
            Expanded(
              child: Container(
                color: const Color(0xFFF8FAFC),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (activeItemsList.isNotEmpty) ...[
                      const Text(
                        'KITCHEN TRACKING',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8), letterSpacing: 1.5)
                      ),
                      const SizedBox(height: 12),
                      ...activeItemsList.asMap().entries.map((entry) {
                        int idx = entry.key;
                        Map<String, dynamic> item = entry.value;
                        String status = item['status'] ?? 'PENDING';
                        
                        if (status == 'CANCELLED') {
                          return const SizedBox();
                        }
                        
                        bool isCounter = item['kitchen_name'] == 'Counter';
                        bool isParcel = item['is_parcel'] == true;
                        String note = item['note'] ?? '';
                        int qty = int.parse(item['qty'].toString());
                        int subT = (int.parse(item['price'].toString()) * qty);
                        
                        Color statusColor = status == 'READY' ? const Color(0xFF05CD99) : (status == 'PREPARING' ? Colors.orange : Colors.blue);
                        String statusText = status == 'READY' ? "✅ Ready" : (status == 'PREPARING' ? "👨‍🍳 Preparing" : "⏳ Pending");
                        
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.grey.shade200)
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start, 
                                  children: [
                                    Wrap(
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          "${item['qty']}x  ${item['item_name']}",
                                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Color(0xFF1E293B))
                                        ), 
                                        if (isParcel && !isCounter)
                                          Container(
                                            margin: const EdgeInsets.only(left: 8),
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(color: Colors.orange, borderRadius: BorderRadius.circular(6)),
                                            child: const Text('📦 PACK', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold))
                                          )
                                      ]
                                    ), 
                                    if (note.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(
                                          "📝 Note: $note",
                                          style: const TextStyle(fontSize: 12, color: Color(0xFFEF4444), fontWeight: FontWeight.bold)
                                        )
                                      ), 
                                    const SizedBox(height: 8), 
                                    Text(statusText, style: TextStyle(fontSize: 12, color: statusColor, fontWeight: FontWeight.bold))
                                  ]
                                )
                              ),
                              Row(
                                children: [
                                  if (status == 'PENDING')
                                    InkWell(
                                      onTap: () async { 
                                        await _cds.updateOrderItemQuantity(activeOrderId, List.from(activeItemsList), idx, qty - 1); 
                                        if (qty - 1 <= 0 && activeItemsList.length == 1) {
                                          setState(() => _selectedTable = null);
                                        } 
                                      },
                                      child: const Icon(Icons.remove_circle, color: Color(0xFFEF4444), size: 24)
                                    ),
                                  if (status == 'PENDING') const SizedBox(width: 10), 
                                  Text(
                                    "₹$subT",
                                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF1E293B))
                                  ), 
                                  if (status == 'PENDING') const SizedBox(width: 10),
                                  if (status == 'PENDING')
                                    InkWell(
                                      onTap: () async => await _cds.updateOrderItemQuantity(activeOrderId, List.from(activeItemsList), idx, qty + 1),
                                      child: const Icon(Icons.add_circle, color: Color(0xFF05CD99), size: 24)
                                    ), 
                                  const SizedBox(width: 12),
                                  if (status == 'PENDING')
                                    InkWell(
                                      onTap: () async { 
                                        List<dynamic> newDbList = List.from(activeItemsList); 
                                        await _cds.cancelOrderItem(activeOrderId, newDbList, idx, grandTotal - subT); 
                                        bool allGone = true; 
                                        for(var i in newDbList) {
                                          if(i['status'] != 'CANCELLED') {
                                            allGone = false; 
                                          }
                                        } 
                                        if (allGone) {
                                          setState(() => _selectedTable = null); 
                                        } else {
                                          setState((){}); 
                                        }
                                      },
                                      child: const Icon(Icons.cancel, color: Color(0xFFEF4444), size: 24)
                                    )
                                ]
                              )
                            ]
                          )
                        );
                      }),
                      const Divider(height: 32, color: Color(0xFFE2E8F0)),
                    ],

                    if (_cartList.isNotEmpty) ...[
                      const Text(
                        'NEW ORDER (UNSENT)',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF4318FF), letterSpacing: 1.5)
                      ),
                      const SizedBox(height: 12),
                      ..._cartList.asMap().entries.map((entry) {
                        int listIdx = entry.key;
                        Map<String, dynamic> v = Map<String, dynamic>.from(entry.value);
                        final i = v['item'];
                        final q = v['quantity'];
                        bool isParc = v['is_parcel'];
                        String nNote = v['note'] ?? '';
                        bool isCounterItem = i['kitchen_name'] == 'Counter';
                        final p = calculateItemPrice(i, nNote);
                        
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))
                            ]
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      children: [
                                        Text(
                                          i['item_name'].toString(),
                                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Color(0xFF1E293B))
                                        )
                                      ]
                                    ), 
                                    if (nNote.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4.0),
                                        child: Text(
                                          "📝 $nNote",
                                          style: const TextStyle(fontSize: 12, color: Color(0xFFEF4444), fontWeight: FontWeight.bold)
                                        )
                                      ), 
                                    const SizedBox(height: 12),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        InkWell(
                                          onTap: () => _showNoteOnlyDialog(listIdx, setState),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                            decoration: BoxDecoration(color: const Color(0xFFEEF2FF), borderRadius: BorderRadius.circular(6)),
                                            child: const Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.edit_note, color: Color(0xFF4318FF), size: 14),
                                                SizedBox(width: 4),
                                                Text('Note', style: TextStyle(color: Color(0xFF4318FF), fontSize: 11, fontWeight: FontWeight.bold))
                                              ]
                                            )
                                          )
                                        ), 
                                        InkWell(
                                          onTap: () => _showPriceOnlyDialog(listIdx, setState),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                            decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(6)),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.edit, color: Colors.green.shade700, size: 12),
                                                const SizedBox(width: 4),
                                                Text('Price', style: TextStyle(color: Colors.green.shade700, fontSize: 11, fontWeight: FontWeight.bold))
                                              ]
                                            )
                                          )
                                        ), 
                                        if (!isCounterItem)
                                          InkWell(
                                            onTap: () => setState(() => _cartList[listIdx]['is_parcel'] = !isParc),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                              decoration: BoxDecoration(color: isParc ? Colors.orange.shade50 : const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(6)),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(isParc ? Icons.check_box : Icons.check_box_outline_blank, size: 14, color: isParc ? Colors.orange : Colors.grey),
                                                  const SizedBox(width: 4),
                                                  Text('Pack', style: TextStyle(fontSize: 11, color: isParc ? Colors.orange : Colors.grey, fontWeight: FontWeight.bold))
                                                ]
                                              )
                                            )
                                          ), 
                                        if (isCounterItem)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                            decoration: BoxDecoration(color: Colors.teal.shade50, borderRadius: BorderRadius.circular(6)),
                                            child: const Text('✔️ Counter Item', style: TextStyle(fontSize: 10, color: Colors.teal, fontWeight: FontWeight.bold))
                                          )
                                      ]
                                    )
                                  ]
                                )
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Row(
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.remove_circle_outline, color: Color(0xFFEF4444), size: 24),
                                        onPressed: () => setState(() {
                                          if (q > 1) {
                                            _cartList[listIdx]['quantity']--;
                                          } else {
                                            _cartList.removeAt(listIdx);
                                          }
                                        })
                                      ),
                                      const SizedBox(width: 4),
                                      Text('$q', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                                      const SizedBox(width: 4),
                                      IconButton(
                                        icon: const Icon(Icons.add_circle_outline, color: Color(0xFF05CD99), size: 24),
                                        onPressed: () => setState(() => _cartList[listIdx]['quantity']++)
                                      )
                                    ]
                                  ), 
                                  const SizedBox(height: 8),
                                  Text(
                                    '₹${(p * q)}',
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF1E293B))
                                  )
                                ],
                              )
                            ]
                          )
                        );
                      })
                    ],
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: ElevatedButton.icon(
                        onPressed: () {
                          setState(() {
                            _isMenuMode = true;
                            _isNotepadMode = false;
                          });
                          if (MediaQuery.of(context).size.width < 1000) {
                            Navigator.pop(context);
                          }
                        },
                        icon: const Icon(Icons.restaurant_menu, size: 18),
                        label: const Text('OPEN MENU TO ADD ITEMS'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFEEF2FF),
                          foregroundColor: const Color(0xFF4318FF),
                          minimumSize: const Size(double.infinity, 50),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
                        )
                      )
                    )
                  ]
                )
              )
            ),
            
            // 🔥 ADVANCED TOTAL / DUE UI 🔥
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 20, offset: const Offset(0, -5))
                ],
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24))
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Total Saved Bill', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                      Text('₹$grandTotal', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF1E293B)))
                    ]
                  ),
                  if (newCartTotal > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('New Cart Items', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF4318FF))),
                          Text('+₹$newCartTotal', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF4318FF)))
                        ]
                      )
                    ),
                  if (paidAmount > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Already Paid', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.green)),
                          Text('-₹$paidAmount', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.green))
                        ]
                      )
                    ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Divider(height: 1)
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('DUE AMOUNT', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF1E293B))),
                      Text('₹${dueAmount + newCartTotal}', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Colors.red))
                    ]
                  ),
                  const SizedBox(height: 20),
                  
                  if (_cartList.isNotEmpty)
                    ElevatedButton.icon(
                      onPressed: _isSending ? null : () async {
                        setState(() => _isSending = true);
                        try {
                          List<Map<String, dynamic>> itemsFormatted = _cartList.map((v) {
                            bool isCounterItem = v['item']['kitchen_name'] == 'Counter';
                            return {
                              'item_name': v['item']['item_name'],
                              'price': calculateItemPrice(v['item'], v['note'] ?? ''),
                              'qty': v['quantity'],
                              'kitchen_name': v['item']['kitchen_name'] ?? 'General',
                              'status': isCounterItem ? 'READY' : 'PENDING',
                              'is_parcel': v['is_parcel'],
                              'note': v['note'] ?? ''
                            };
                          }).toList();
                          
                          int existingIdx = _currentActiveOrders.indexWhere((o) => o['order_type'] == _selectedTable);
                          
                          if (existingIdx >= 0) {
                            var existingOrder = _currentActiveOrders[existingIdx];
                            List<dynamic> existingItems = List.from(existingOrder['items_detail'] ?? []);
                            existingItems.addAll(itemsFormatted);
                            int newTotal = (int.tryParse(existingOrder['total_amount'].toString()) ?? 0) + newCartTotal;
                            
                            // Naye addon aane par automatically `is_paid` false ho jayega
                            await _cds.client.from('orders').update({
                              'items_detail': existingItems,
                              'total_amount': newTotal,
                              'is_paid': false 
                            }).eq('id', existingOrder['id']);
                          } else {
                            await _cds.sendKOT(orderType: _selectedTable!, items: itemsFormatted, totalAmount: newCartTotal, staffName: _staffName);
                          }

                          if (!context.mounted) return;
                          
                          setState(() { 
                            _cartList.clear(); 
                            _isMenuMode = false; 
                            if (_selectedTable != null && _selectedTable!.startsWith('Takeaway')) { 
                              _isNotepadMode = true;
                              _notepadSearchController.clear();
                              _notepadSearchQuery = '';
                              _selectedTable = null; 
                            } 
                          });
                          
                          if (MediaQuery.of(context).size.width < 1000) {
                            Navigator.pop(context); 
                          }
                          
                          showProfessionalTopNotification(context, 'KOT Sent! 🚀', 'Order routed to kitchen.', Icons.check_circle, const Color(0xFF05CD99));
                          _syncData();
                        } catch (e) { 
                          if (!context.mounted) return;
                          showProfessionalTopNotification(context, 'Error Sending KOT', e.toString(), Icons.error, Colors.red);
                        } finally { 
                          if (mounted) setState(() => _isSending = false); 
                        }
                      },
                      icon: _isSending ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Icon(Icons.send, color: Colors.white, size: 20), 
                      label: const Text('ROUTE KOT TO KITCHENS', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14, letterSpacing: 1)), 
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF4318FF),
                        minimumSize: const Size(double.infinity, 55),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))
                      )
                    )
                  else if (activeItemsList.isNotEmpty)
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () { _showThermalPrintPreview(activeOrderObj!); },
                            icon: const Icon(Icons.print, color: Colors.white, size: 16),
                            label: const Text('PRINT', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1E293B),
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
                            )
                          )
                        ), 
                        const SizedBox(width: 10), 
                        
                        // 🔥 ONLY SHOW PAID BUTTON IF DUE AMOUNT IS > 0 🔥
                        if (dueAmount > 0)
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _isPaying ? null : () {
                                _showPaymentMethodDialog(activeOrderId, dueAmount, paidAmount, grandTotal);
                              },
                              icon: _isPaying ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Icon(Icons.currency_rupee, color: Colors.white, size: 16),
                              label: Text(_isPaying ? 'WAIT...' : 'PAY ₹$dueAmount', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFF59E0B),
                                padding: const EdgeInsets.symmetric(vertical: 18),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
                              )
                            )
                          ), 
                        if (dueAmount > 0) const SizedBox(width: 10), 

                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _isSettling ? null : () async {
                              if (!isOrderPaid && dueAmount > 0) {
                                // 🔥 DIRECTLY OPEN PAYMENT FROM SETTLE BUTTON
                                _showPaymentMethodDialog(activeOrderId, dueAmount, paidAmount, grandTotal, isSettling: true);
                              } else {
                                setState(() => _isSettling = true); 
                                await _cds.finalizeAndSaveOrder(orderType: _selectedTable!); 
                                if (!context.mounted) return;
                                _playAlert('settle.mp3');
                                setState(() { _selectedTable = null; _isSettling = false; });
                                showProfessionalTopNotification(context, 'Table Settled', 'Bill finalized and table cleared', Icons.task_alt, const Color(0xFF4318FF));
                                if (MediaQuery.of(context).size.width < 1000) {
                                  Navigator.pop(context);
                                }
                              }
                            },
                            icon: _isSettling ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Icon(Icons.check_circle, color: Colors.white, size: 16),
                            label: Text(_isSettling ? 'WAIT...' : 'SETTLE', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF05CD99),
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
                            )
                          )
                        )
                      ]
                    )
                ]
              )
            )
          ]
        );
      }
    );
  }

  Widget _buildGlobalSearchResults() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _ordersStream,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final allOrders = snapshot.data!;
        List<Map<String, dynamic>> matchingItems = [];
        
        for (var order in allOrders) { 
          List<dynamic> items = order['items_detail'] ?? []; 
          for (var item in items) { 
            if (item['status'] != 'CANCELLED') { 
              if (item['item_name'].toString().toLowerCase().contains(_globalSearchQuery) || order['order_type'].toString().toLowerCase().contains(_globalSearchQuery)) { 
                matchingItems.add({'table': order['order_type'], 'item': item, 'order_id': order['id']}); 
              } 
            } 
          } 
        }
        
        if (matchingItems.isEmpty) {
          return const Center(
            child: Text('No active orders match your search.', style: TextStyle(fontSize: 16, color: Colors.grey))
          );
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
                  child: Icon(isParcel ? Icons.takeout_dining : Icons.table_bar, color: isParcel ? Colors.orange : const Color(0xFF4318FF))
                ),
                title: Text('${item['qty']}x ${item['item_name']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                subtitle: Text('Table/Token: ${match['table']} • Status: ${item['status']}'),
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: isParcel ? Colors.orange : const Color(0xFF4318FF), borderRadius: BorderRadius.circular(12)),
                  child: Text(isParcel ? 'PARCEL' : 'DINE-IN', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold))
                )
              )
            );
          }
        );
      }
    );
  }
}