// File: lib/screens/waiter_app_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:audioplayers/audioplayers.dart';

import '../services/database_service.dart';
import '../services/notification_service.dart';
import '../utils/helpers.dart';
import 'splash_screen.dart';

enum WaiterView { tables, activeTable, menu }

class WaiterAppScreen extends StatefulWidget {
  const WaiterAppScreen({super.key});
  @override
  State<WaiterAppScreen> createState() => _WaiterAppScreenState();
}

class _WaiterAppScreenState extends State<WaiterAppScreen> {
  final CDSEngine _cds = CDSEngine.instance;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  late Stream<List<Map<String, dynamic>>> _menuStream;
  late Stream<List<Map<String, dynamic>>> _tablesStream;
  late Stream<List<Map<String, dynamic>>> _ordersStream;
  late Stream<List<Map<String, dynamic>>> _zonesStream;

  WaiterView _currentView = WaiterView.tables;
  String? _selectedTable;
  String? _selectedArea;
  String _menuSearchQuery = '';
  String _selectedMenuCategory = 'All';

  String _staffName = 'Captain';
  String _avatarStyle = 'micah';
  String _avatarSeed = '';

  final List<Map<String, dynamic>> _cartList = [];
  bool _isSending = false;

  List<Map<String, dynamic>> _currentActiveOrders = [];
  StreamSubscription? _ordersSub;

  int _notificationCount = 0;
  final List<Map<String, dynamic>> _notifications = [];
  bool _isFirstLoad = true;
  final Set<int> _delayedNotifiedOrders = {};

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    notificationRoutingNotifier.addListener(_onNotificationRoute);
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) {
        setState(() {
          _staffName = prefs.getString('saved_username') ?? 'Captain';
          _avatarStyle = prefs.getString('saved_avatar_style') ?? 'micah';
          _avatarSeed = prefs.getString('saved_avatar_seed') ?? _staffName;
        });
      }
    });
    _syncData();
  }

  void _syncData() {
    _ordersSub?.cancel();

    setState(() {
      _menuStream = _cds.streamMenu();
      _ordersStream = _cds.streamActiveOrders();
      _zonesStream = _cds.streamZones();
      _tablesStream = _cds.streamTables();
    });

    _ordersSub = _ordersStream.listen((orders) {
      if (!mounted) {
        return;
      }
      setState(() => _currentActiveOrders = orders);

      try {
        if (_isFirstLoad) {
          _isFirstLoad = false;
          return;
        }

        for (var order in orders) {
          int id = order['id'];
          List<dynamic> items = order['items_detail'] ?? [];
          String orderTable = order['order_type'].toString();

          if (order['created_at'] != null &&
              !_delayedNotifiedOrders.contains(id)) {
            int minsPassed = DateTime.now()
                .difference(DateTime.parse(order['created_at']).toLocal())
                .inMinutes;
            bool hasPending = items.any(
              (i) => i['status'] == 'PENDING' || i['status'] == 'PREPARING',
            );

            if (minsPassed >= 25 && hasPending) {
              _playAlert('delay.mp3');
              if (mounted) {
                showProfessionalTopNotification(
                  context,
                  '⚠ Delayed Order',
                  '$orderTable is waiting over 25 mins',
                  Icons.warning_amber_rounded,
                  Colors.redAccent,
                  onTap: () => _routeToTable(orderTable),
                );
              }
              _addNotification(
                'Delay Warning: Over 25 mins',
                orderTable,
                'delay',
              );
              _delayedNotifiedOrders.add(id);
            }
          }
        }
      } catch (e) {
        debugPrint("Stream Error: $e");
      }
    });
  }

  void _routeToTable(String tableName) {
    setState(() {
      _selectedTable = tableName;
      _currentView = WaiterView.activeTable;
    });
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
    if (!mounted) {
      return;
    }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const StaffLoginScreen()),
    );
  }

  void _showAvatarPicker() {
    final List<Map<String, String>> avatars = [
      {'style': 'micah', 'seed': 'Felix'},
      {'style': 'micah', 'seed': 'Lily'},
      {'style': 'micah', 'seed': 'Jack'},
      {'style': 'micah', 'seed': 'Chloe'},
      {'style': 'avataaars', 'seed': 'Oliver'},
      {'style': 'avataaars', 'seed': 'Emma'},
      {'style': 'avataaars', 'seed': 'Sam'},
      {'style': 'avataaars', 'seed': 'Mia'},
      {'style': 'fun-emoji', 'seed': 'Happy'},
      {'style': 'fun-emoji', 'seed': 'Cool'},
      {'style': 'fun-emoji', 'seed': 'Wink'},
      {'style': 'bottts', 'seed': 'Robot1'},
      {'style': 'bottts', 'seed': 'Robot2'},
      {'style': 'lorelei', 'seed': 'Hero'},
      {'style': 'lorelei', 'seed': 'Princess'},
    ];

    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text(
          'Choose Your Avatar',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            color: Color(0xFF1E293B),
          ),
        ),
        content: SizedBox(
          width: 350,
          child: GridView.builder(
            shrinkWrap: true,
            itemCount: avatars.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
            ),
            itemBuilder: (ctx, i) {
              final style = avatars[i]['style']!;
              final seed = avatars[i]['seed']!;
              return InkWell(
                onTap: () async {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setString('saved_avatar_style', style);
                  await prefs.setString('saved_avatar_seed', seed);
                  if (mounted) {
                    setState(() {
                      _avatarStyle = style;
                      _avatarSeed = seed;
                    });
                  }
                  if (!c.mounted) return;
                  Navigator.pop(c);
                },
                child: CircleAvatar(
                  radius: 30,
                  backgroundColor: const Color(0xFFF1F5F9),
                  backgroundImage: NetworkImage(
                    'https://api.dicebear.com/7.x/$style/png?seed=$seed&backgroundColor=f1f5f9',
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text(
              'Close',
              style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold),
            ),
          ),
        ],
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
        title: Text(
          'New Takeaway #$nextNumber',
          style: const TextStyle(
            fontWeight: FontWeight.w900,
            color: Color(0xFF1E293B),
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Customer Name (Optional)',
                  prefixIcon: const Icon(
                    Icons.person,
                    color: Color(0xFF4318FF),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF1F5F9),
                ),
                onChanged: (val) => customerName = val,
              ),
              const SizedBox(height: 12),
              TextField(
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'Mobile Number (Optional)',
                  prefixIcon: const Icon(Icons.phone, color: Color(0xFF4318FF)),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF1F5F9),
                ),
                onChanged: (val) => customerPhone = val,
              ),
            ],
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
              backgroundColor: const Color(0xFF05CD99),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () {
              Navigator.pop(c);
              if (customerPhone.trim().isNotEmpty) {
                _cds.addCustomer(customerName, customerPhone);
              }
              String custInfo = customerName.trim();
              if (customerPhone.trim().isNotEmpty) {
                custInfo += custInfo.isEmpty
                    ? customerPhone.trim()
                    : ' • ${customerPhone.trim()}';
              }
              setState(() {
                _selectedTable =
                    'Takeaway #$nextNumber${custInfo.isNotEmpty ? ' ($custInfo)' : ''}';
                _currentView = WaiterView.menu;
                _cartList.clear();
              });
            },
            child: const Text(
              'Start Order',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _showWaterOptionsDialog(StateSetter setSheetState) {
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.all(16),
        title: const Text(
          'Select Water Bottle',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.water_drop, color: Colors.blue),
                title: const Text(
                  'Water Bottle (Half Ltr) - ₹10',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                onTap: () {
                  setSheetState(() {
                    setState(() {
                      _cartList.add({
                        'item': {
                          'id': DateTime.now().millisecondsSinceEpoch,
                          'item_name': 'Water (Half Ltr)',
                          'price': 10,
                          'kitchen_name': 'Counter',
                        },
                        'quantity': 1,
                        'is_parcel': false,
                        'note': '',
                      });
                    });
                  });
                  Navigator.pop(c);
                },
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.water_drop, color: Colors.blue),
                title: const Text(
                  'Water Bottle (1 Ltr) - ₹20',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                onTap: () {
                  setSheetState(() {
                    setState(() {
                      _cartList.add({
                        'item': {
                          'id': DateTime.now().millisecondsSinceEpoch,
                          'item_name': 'Water (1 Ltr)',
                          'price': 20,
                          'kitchen_name': 'Counter',
                        },
                        'quantity': 1,
                        'is_parcel': false,
                        'note': '',
                      });
                    });
                  });
                  Navigator.pop(c);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCustomItemDialog(StateSetter setSheetState) {
    String name = '';
    String priceStr = '';

    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text(
          'Add Custom Extra Item',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            color: Color(0xFF1E293B),
          ),
        ),
        content: SingleChildScrollView(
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
                setSheetState(() {
                  setState(() {
                    _cartList.add({
                      'item': {
                        'id': DateTime.now().millisecondsSinceEpoch,
                        'item_name': name.trim(),
                        'price': int.tryParse(priceStr) ?? 0,
                        'kitchen_name': 'Counter',
                      },
                      'quantity': 1,
                      'is_parcel': false,
                      'note': 'Custom Item',
                    });
                  });
                });
                Navigator.pop(c);
              }
            },
            child: const Text('Add Item'),
          ),
        ],
      ),
    );
  }

  void _showNoteOnlyDialog(int index, StateSetter setSheetState) {
    String currentNote = _cartList[index]['note'] ?? '';

    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text(
          'Add/Edit Note',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Color(0xFF1E293B),
          ),
        ),
        content: TextField(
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
              setSheetState(() {
                setState(() {
                  _cartList[index]['note'] = currentNote;
                });
              });
              Navigator.pop(c);
            },
            child: const Text('Save Note'),
          ),
        ],
      ),
    );
  }

  void _showPriceOnlyDialog(int index, StateSetter setSheetState) {
    String currentPrice = _cartList[index]['item']['price'].toString();

    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text(
          'Edit Item Price',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Color(0xFF1E293B),
          ),
        ),
        content: TextField(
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
              setSheetState(() {
                setState(() {
                  Map<String, dynamic> updatedItem = Map<String, dynamic>.from(
                    _cartList[index]['item'],
                  );
                  updatedItem['price'] = int.tryParse(currentPrice) ?? 0;
                  _cartList[index]['item'] = updatedItem;
                });
              });
              Navigator.pop(c);
            },
            child: const Text('Save Price'),
          ),
        ],
      ),
    );
  }

  int get _cartTotal {
    int t = 0;
    for (var item in _cartList) {
      int price = calculateItemPrice(item['item'], item['note'] ?? '');
      t += (price * (item['quantity'] as int));
    }
    return t;
  }

  void _showServiceRequestDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (c) => SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '🛎 Request Service',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _buildServiceChip('🧻 Tissue Paper'),
                    _buildServiceChip('🧹 Clean Table'),
                    _buildServiceChip('❄️ AC On'),
                    _buildServiceChip('🌀 Fan On'),
                    _buildServiceChip('👶 Zero Spicy (Kids)'),
                    _buildServiceChip('🍽 Extra Cutlery'),
                    _buildServiceChip('🥛 Normal Water'),
                    _buildServiceChip('🌶 Extra Spices'),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildServiceChip(String title) {
    return InkWell(
      onTap: () async {
        final nav = Navigator.of(context);
        final messenger = ScaffoldMessenger.of(context);
        nav.pop();

        try {
          List<Map<String, dynamic>> serviceItem = [
            {
              'item_name': 'SERVICE: $title',
              'price': 0,
              'qty': 1,
              'kitchen_name': 'Counter',
              'status': 'PENDING',
              'is_parcel': false,
              'note': '',
            },
          ];
          await _cds.sendKOT(
            orderType: _selectedTable!,
            items: serviceItem,
            totalAmount: 0,
            staffName: _staffName,
          );
          messenger.showSnackBar(
            SnackBar(
              content: Text('$title alert sent to Counter!'),
              backgroundColor: Colors.green,
            ),
          );
        } catch (e) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Failed to send request'),
              backgroundColor: Colors.red,
            ),
          );
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFCBD5E1)),
        ),
        child: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: Color(0xFF334155),
          ),
        ),
      ),
    );
  }

  void _showTransferTableDialog(String currentTable) {
    String? selectedNewTable;
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text(
          'Change/Split Table',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        content: StreamBuilder<List<Map<String, dynamic>>>(
          stream: _cds.streamTables(),
          builder: (ctx, snap) {
            if (!snap.hasData) {
              return const CircularProgressIndicator();
            }
            return StatefulBuilder(
              builder: (context, setStateSB) {
                return DropdownButtonFormField<String>(
                  decoration: InputDecoration(
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor: const Color(0xFFF1F5F9),
                  ),
                  hint: const Text('Select Target Table'),
                  items: snap.data!
                      .map(
                        (t) => DropdownMenuItem(
                          value: t['table_name'].toString(),
                          child: Text(t['table_name'].toString()),
                        ),
                      )
                      .toList(),
                  onChanged: (val) => setStateSB(() => selectedNewTable = val),
                );
              },
            );
          },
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
              final nav = Navigator.of(context);
              if (selectedNewTable != null &&
                  selectedNewTable != currentTable) {
                nav.pop();
                bool isOccupied = _currentActiveOrders.any(
                  (o) => o['order_type'] == selectedNewTable,
                );

                if (isOccupied) {
                  showDialog(
                    context: context,
                    builder: (mergeDialog) => AlertDialog(
                      title: Text(
                        '$selectedNewTable is Occupied!',
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                      content: const Text(
                        'Do you want to MERGE items into the existing bill or SPLIT this as a new bill?',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () async {
                            final mergeNav = Navigator.of(mergeDialog);
                            mergeNav.pop();
                            int splitNum = 1;
                            while (_currentActiveOrders.any(
                              (o) =>
                                  o['order_type'] ==
                                  '$selectedNewTable (Split $splitNum)',
                            )) {
                              splitNum++;
                            }
                            await _cds.transferTable(
                              currentTable,
                              '$selectedNewTable (Split $splitNum)',
                            );
                            if (!mounted) return;
                            setState(
                              () => _selectedTable =
                                  '$selectedNewTable (Split $splitNum)',
                            );
                          },
                          child: const Text(
                            'Create Split Bill',
                            style: TextStyle(
                              color: Colors.orange,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue,
                          ),
                          onPressed: () async {
                            final mergeNav = Navigator.of(mergeDialog);
                            final messenger = ScaffoldMessenger.of(context);
                            mergeNav.pop();

                            var oldOrder = _currentActiveOrders.firstWhere(
                              (o) => o['order_type'] == currentTable,
                            );
                            var newOrder = _currentActiveOrders.firstWhere(
                              (o) => o['order_type'] == selectedNewTable,
                            );

                            List<dynamic> mergedItems = List.from(
                              newOrder['items_detail'],
                            )..addAll(oldOrder['items_detail']);
                            int newTotal =
                                (newOrder['total_amount'] as int) +
                                (oldOrder['total_amount'] as int);

                            await _cds.client
                                .from('orders')
                                .update({
                                  'items_detail': mergedItems,
                                  'total_amount': newTotal,
                                })
                                .eq('id', newOrder['id']);
                            await _cds.client
                                .from('orders')
                                .delete()
                                .eq('id', oldOrder['id']);

                            if (!mounted) return;
                            setState(() => _selectedTable = selectedNewTable);
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text('Orders Merged!'),
                                backgroundColor: Colors.green,
                              ),
                            );
                          },
                          child: const Text(
                            'Merge Bills',
                            style: TextStyle(color: Colors.white),
                          ),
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
            child: const Text(
              'Proceed',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _handleBackNavigation() {
    setState(() {
      if (_currentView == WaiterView.menu) {
        _currentView = _cartList.isEmpty
            ? WaiterView.tables
            : WaiterView.activeTable;
      } else if (_currentView == WaiterView.activeTable) {
        _currentView = WaiterView.tables;
      }
    });
  }

  void _showNotificationPanel() {
    setState(() => _notificationCount = 0);
    showDialog(
      context: context,
      builder: (c) => Dialog(
        alignment: Alignment.topRight,
        insetPadding: const EdgeInsets.only(
          top: 75,
          right: 24,
          left: 24,
          bottom: 24,
        ),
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
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(16),
                  ),
                  border: Border(
                    bottom: BorderSide(color: Colors.grey.shade200),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: const [
                        Icon(
                          Icons.notifications_active,
                          color: Color(0xFF4318FF),
                          size: 20,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Notifications',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                      ],
                    ),
                    if (_notifications.isNotEmpty)
                      InkWell(
                        onTap: () {
                          setState(() {
                            _notifications.clear();
                          });
                          Navigator.pop(c);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Clear All',
                            style: TextStyle(
                              color: Colors.redAccent,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Flexible(
                child: _notifications.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(40),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(
                              Icons.notifications_off_outlined,
                              size: 48,
                              color: Colors.grey,
                            ),
                            SizedBox(height: 16),
                            Text(
                              'All caught up!',
                              style: TextStyle(
                                color: Colors.grey,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: _notifications.length,
                        separatorBuilder: (c, i) =>
                            Divider(height: 1, color: Colors.grey.shade100),
                        itemBuilder: (c, i) {
                          var notif = _notifications[i];
                          IconData nIcon = Icons.info_outline;
                          Color nColor = Colors.blue;

                          if (notif['type'] == 'service') {
                            nIcon = Icons.room_service;
                            nColor = Colors.orange;
                          } else if (notif['type'] == 'new' ||
                              notif['type'] == 'addon') {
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
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            leading: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: nColor.withValues(alpha: 0.1),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(nIcon, color: nColor, size: 20),
                            ),
                            title: Text(
                              notif['msg'],
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                color: Color(0xFF334155),
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4.0),
                              child: Text(
                                '${notif['table']} • ${notif['time']}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                  fontWeight: FontWeight.bold,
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

  Widget _buildActionChip({
    required String title,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    int badgeCount = 0,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: 0.2)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(icon, color: color, size: 14),
                  if (badgeCount > 0)
                    Positioned(
                      right: -6,
                      top: -6,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '$badgeCount',
                          style: const TextStyle(
                            fontSize: 8,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: const Color(0xFFF8FAFC),
          body: SafeArea(
            child: Column(
              children: [
                // 🔥 TOP APP BAR AREA 🔥
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      bottom: BorderSide(color: Colors.grey.shade200, width: 1),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.02),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.start, // Fixed alignment for multiline
                        children: [
                          // 🔥 FIX: WRAPPED LEFT SIDE IN EXPANDED TO PREVENT OVERFLOW 🔥
                          Expanded(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (_currentView != WaiterView.tables) ...[
                                  IconButton(
                                    icon: const Icon(
                                      Icons.arrow_back,
                                      color: Color(0xFF1E293B),
                                    ),
                                    onPressed: _handleBackNavigation,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                  ),
                                  const SizedBox(width: 12),
                                ] else ...[
                                  Image.asset(
                                    'assets/icon.png',
                                    width: 32,
                                    height: 32,
                                    errorBuilder: (c, e, s) => const Icon(
                                      Icons.restaurant,
                                      color: Color(0xFF4318FF),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                // 🔥 FIX: WRAPPED TEXT IN EXPANDED AND ADDED MAXLINES 🔥
                                Expanded(
                                  child: Text(
                                    _currentView == WaiterView.tables
                                        ? 'THE POS'
                                        : (_selectedTable ?? ''),
                                    style: const TextStyle(
                                      color: Color(0xFF1E293B),
                                      fontWeight: FontWeight.w900,
                                      fontSize: 18,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 2, 
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8), // Added spacing between name and avatar
                          Row(
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    _staffName.toUpperCase(),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13,
                                      color: Color(0xFF1E293B),
                                    ),
                                  ),
                                  const Text(
                                    'Captain 👨‍✈️',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 10,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: _showAvatarPicker,
                                child: Stack(
                                  alignment: Alignment.bottomRight,
                                  children: [
                                    CircleAvatar(
                                      radius: 18,
                                      backgroundColor: const Color(0xFFEEF2FF),
                                      backgroundImage: NetworkImage(
                                        'https://api.dicebear.com/7.x/$_avatarStyle/png?seed=$_avatarSeed&backgroundColor=eef2ff',
                                      ),
                                      onBackgroundImageError: (e, s) {},
                                      child: const Icon(
                                        Icons.person,
                                        color: Colors.transparent,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.all(2),
                                      decoration: const BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.edit,
                                        size: 8,
                                        color: Color(0xFF4318FF),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _buildActionChip(
                            title: 'Sync',
                            icon: Icons.refresh,
                            color: const Color(0xFF4318FF),
                            onTap: _syncData,
                          ),
                          if (_currentView == WaiterView.tables)
                            _buildActionChip(
                              title: 'Takeaway',
                              icon: Icons.shopping_bag,
                              color: const Color(0xFF05CD99),
                              onTap: _showTakeawayDialog,
                            ),
                          if (_currentView != WaiterView.tables)
                            _buildActionChip(
                              title: 'Service',
                              icon: Icons.room_service,
                              color: Colors.orange,
                              onTap: _showServiceRequestDialog,
                            ),
                          _buildActionChip(
                            title: 'Alerts',
                            icon: Icons.notifications_active,
                            color: const Color(0xFFF59E0B),
                            onTap: _showNotificationPanel,
                            badgeCount: _notificationCount,
                          ),
                          if (_currentView == WaiterView.tables)
                            _buildActionChip(
                              title: 'Logout',
                              icon: Icons.logout,
                              color: Colors.redAccent,
                              onTap: _logout,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(child: _buildCurrentView()),
              ],
            ),
          ),
          floatingActionButton:
              _currentView == WaiterView.menu && _cartList.isNotEmpty
              ? FloatingActionButton.extended(
                  backgroundColor: const Color(0xFF4318FF),
                  onPressed: _showCartBottomSheet,
                  icon: const Icon(Icons.shopping_cart, color: Colors.white),
                  label: Text(
                    '${_cartList.length} Items (₹$_cartTotal)',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                )
              : null,
        );
      },
    );
  }

  Widget _buildCurrentView() {
    switch (_currentView) {
      case WaiterView.tables:
        return _buildFloorPlan();
      case WaiterView.activeTable:
        return _buildActiveTableScreen();
      case WaiterView.menu:
        return _buildMenuScreen();
    }
  }

  Widget _buildFloorPlan() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            'Seating Zones & Parcels',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: Color(0xFF1E293B),
            ),
          ),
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
              if (_selectedArea == null && zones.isNotEmpty) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  setState(() {
                    _selectedArea = zones.first['zone_name'].toString();
                  });
                });
              }
              List<String> allZones = zones
                  .map((z) => z['zone_name'].toString())
                  .toList();
              if (!allZones.contains('Takeaways')) {
                allZones.add('Takeaways');
              }

              return ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: allZones.length,
                itemBuilder: (c, i) {
                  final area = allZones[i];
                  bool isSel = area == _selectedArea;
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _selectedArea = area;
                        _selectedTable = null;
                      });
                    },
                    child: Container(
                      margin: const EdgeInsets.only(right: 12),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSel ? const Color(0xFF4318FF) : Colors.white,
                        borderRadius: BorderRadius.circular(25),
                        border: Border.all(
                          color: isSel
                              ? Colors.transparent
                              : Colors.grey.shade300,
                        ),
                        boxShadow: isSel
                            ? [
                                BoxShadow(
                                  color: const Color(0xFF4318FF)
                                      .withValues(alpha: 0.3),
                                  blurRadius: 8,
                                ),
                              ]
                            : [],
                      ),
                      child: Text(
                        area,
                        style: TextStyle(
                          color: isSel ? Colors.white : const Color(0xFF64748B),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            _selectedArea == 'Takeaways' ? 'Live Parcels' : 'Live Tables',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: Color(0xFF1E293B),
            ),
          ),
        ),
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: _tablesStream,
            builder: (c, tablesSnap) {
              if (!tablesSnap.hasData) {
                return const Center(
                  child: CircularProgressIndicator(color: Color(0xFF4318FF)),
                );
              }
              List<String> tables = [];
              if (_selectedArea == 'Takeaways') {
                tables = _currentActiveOrders
                    .where(
                      (o) => o['order_type'].toString().startsWith('Takeaway'),
                    )
                    .map((o) => o['order_type'].toString())
                    .toSet()
                    .toList();
              } else {
                tables = tablesSnap.data!
                    .where((t) => t['zone_name'] == _selectedArea)
                    .map((t) => t['table_name'].toString())
                    .toList();
              }
              if (tables.isEmpty) {
                return const Center(
                  child: Text(
                    'No active items here.',
                    style: TextStyle(color: Colors.grey),
                  ),
                );
              }

              return StreamBuilder<List<Map<String, dynamic>>>(
                stream: _ordersStream,
                builder: (c, ordersSnap) {
                  List<Map<String, dynamic>> activeOrders =
                      ordersSnap.data ?? [];
                  return GridView.builder(
                    padding: const EdgeInsets.all(16),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 220,
                          crossAxisSpacing: 16,
                          mainAxisSpacing: 16,
                          childAspectRatio: 1.1,
                        ),
                    itemCount: tables.length,
                    itemBuilder: (c, i) {
                      String table = tables[i];
                      final tableOrders = activeOrders.where((o) {
                        String ot = o['order_type'].toString();
                        return ot == table || ot.startsWith('$table (Split');
                      }).toList();

                      bool isOccupied = tableOrders.isNotEmpty;
                      bool hasMultipleBills = tableOrders.length > 1;
                      String lastMessage = "Available";
                      String time = "";
                      IconData msgIcon = _selectedArea == 'Takeaways'
                          ? Icons.takeout_dining
                          : Icons.event_available;
                      Color iconColor = const Color(0xFF94A3B8);

                      if (isOccupied) {
                        var lastOrder = tableOrders.last;
                        lastMessage = "₹${lastOrder['total_amount']}";
                        iconColor = Colors.orange;
                        msgIcon = _selectedArea == 'Takeaways'
                            ? Icons.takeout_dining
                            : Icons.table_restaurant;
                        if (lastOrder['created_at'] != null) {
                          time = formatToAMPM(lastOrder['created_at']);
                        }
                        if (lastOrder['status'] == 'FOOD_READY') {
                          msgIcon = Icons.done_all;
                          iconColor = const Color(0xFF05CD99);
                          lastMessage = "Ready! 🍲";
                        } else if (lastOrder['status'] == 'BILL_REQUESTED') {
                          msgIcon = Icons.receipt;
                          iconColor = Colors.purple;
                          lastMessage = "Bill Req 💳";
                        }
                        if (hasMultipleBills) {
                          lastMessage =
                              "$lastMessage • ${tableOrders.length} Bills";
                        }
                      }

                      return InkWell(
                        onTap: () {
                          setState(() {
                            _selectedTable = tableOrders.isNotEmpty
                                ? tableOrders.first['order_type'].toString()
                                : table;
                            _currentView = isOccupied
                                ? WaiterView.activeTable
                                : WaiterView.menu;
                            _menuSearchQuery = '';
                            _cartList.clear();
                          });
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: isOccupied
                                ? const Color(0xFFFFF7ED)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isOccupied
                                  ? Colors.orange.shade300
                                  : Colors.grey.shade200,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.03),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Icon(msgIcon, size: 32, color: iconColor),
                                  if (hasMultipleBills)
                                    Positioned(
                                      right: -8,
                                      top: -4,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.purple.shade600,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Text(
                                          '${tableOrders.length}',
                                          style: const TextStyle(
                                            fontSize: 9,
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Text(
                                  table,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14,
                                    color: isOccupied
                                        ? Colors.orange.shade900
                                        : const Color(0xFF1E293B),
                                  ),
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 2,
                                ),
                              ),
                              if (time.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 2,
                                    bottom: 2,
                                  ),
                                  child: Text(
                                    time,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: Colors.grey,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: isOccupied
                                      ? Colors.orange
                                      : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  lastMessage,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: isOccupied
                                        ? Colors.white
                                        : const Color(0xFF64748B),
                                    fontWeight: FontWeight.bold,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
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
  }

  Widget _buildActiveTableScreen() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _ordersStream,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(color: Color(0xFF4318FF)),
          );
        }

        List<Map<String, dynamic>> allActiveOrders = snapshot.data ?? [];
        String baseTableName = _selectedTable!.split(' (Split')[0];

        List<Map<String, dynamic>> tableActiveOrders = allActiveOrders.where((
          o,
        ) {
          String ot = o['order_type'].toString();
          return ot == baseTableName || ot.startsWith('$baseTableName (Split');
        }).toList();

        List<String> uniqueTableNames = tableActiveOrders
            .map((o) => o['order_type'].toString())
            .toSet()
            .toList();
        uniqueTableNames.sort();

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

        if (activeOrderObj == null) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.check_circle_outline,
                  size: 80,
                  color: Color(0xFF05CD99),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Bill Settled ✅\nYeh table ab khaali hai',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF4318FF),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () {
                    setState(() {
                      _currentView = WaiterView.tables;
                      _selectedTable = null;
                    });
                  },
                  icon: const Icon(Icons.arrow_back),
                  label: const Text(
                    'Back to Tables',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          );
        }

        List<dynamic> activeItemsList = activeOrderObj['items_detail'] ?? [];
        int activeOrderId = activeOrderObj['id'] ?? -1;
        bool isOrderPaid = activeOrderObj['is_paid'] == true;
        int previousTotal = 0;
        int orderMinsPassed = activeOrderObj['created_at'] != null
            ? DateTime.now()
                  .difference(
                    DateTime.parse(activeOrderObj['created_at']).toLocal(),
                  )
                  .inMinutes
            : 0;

        for (var item in activeItemsList) {
          if (item['status'] != 'CANCELLED') {
            int p = int.parse(item['price'].toString());
            int q = int.parse(item['qty'].toString());
            previousTotal += (p * q);
          }
        }

        return Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'Current Running Bill',
                        style: TextStyle(
                          color: Color(0xFF64748B),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (isOrderPaid)
                        Container(
                          margin: const EdgeInsets.only(left: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'PAID ✅',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '₹$previousTotal',
                    style: const TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (uniqueTableNames.length > 1)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: uniqueTableNames.map((oType) {
                            bool isSel = oType == _selectedTable;
                            int billAmt = 0;
                            for (var o in tableActiveOrders) {
                              if (o['order_type'] == oType) {
                                for (var item in (o['items_detail'] ?? [])) {
                                  if (item['status'] != 'CANCELLED') {
                                    billAmt +=
                                        (int.parse(item['price'].toString()) *
                                        int.parse(item['qty'].toString()));
                                  }
                                }
                              }
                            }
                            String chipLabel = oType.contains('(Split')
                                ? 'Split ${oType.split('(Split ')[1].replaceAll(')', '')}'
                                : 'Main Bill';
                            return GestureDetector(
                              onTap: () =>
                                  setState(() => _selectedTable = oType),
                              child: Container(
                                margin: const EdgeInsets.only(right: 8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: isSel
                                      ? const Color(0xFF4318FF)
                                      : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: isSel
                                        ? const Color(0xFF4318FF)
                                        : Colors.grey.shade300,
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      chipLabel,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w900,
                                        color: isSel
                                            ? Colors.white
                                            : const Color(0xFF1E293B),
                                      ),
                                    ),
                                    Text(
                                      '₹$billAmt',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: isSel
                                            ? Colors.white70
                                            : const Color(0xFF64748B),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue.shade600,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () =>
                              _showTransferTableDialog(_selectedTable!),
                          icon: const Icon(
                            Icons.multiple_stop,
                            color: Colors.white,
                            size: 18,
                          ),
                          label: const Text(
                            'CHANGE',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.orange.shade600,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () {
                            setState(() {
                              int newSplitNum = uniqueTableNames.length + 1;
                              _selectedTable =
                                  '$baseTableName (Split $newSplitNum)';
                              _currentView = WaiterView.menu;
                              _cartList.clear();
                            });
                          },
                          icon: const Icon(
                            Icons.call_split,
                            color: Colors.white,
                            size: 18,
                          ),
                          label: const Text(
                            'SPLIT',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.purple.shade600,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            try {
                              await _cds.markTableDone(_selectedTable!);
                              if (!mounted) return;
                              setState(() {
                                _currentView = WaiterView.tables;
                              });
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Bill Request Sent to Counter!',
                                  ),
                                  backgroundColor: Colors.green,
                                ),
                              );
                            } catch (e) {
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text('Error: $e'),
                                  backgroundColor: Colors.red,
                                ),
                              );
                            }
                          },
                          icon: const Icon(
                            Icons.receipt_long,
                            color: Colors.white,
                            size: 18,
                          ),
                          label: const Text(
                            'REQ BILL',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: activeItemsList.length,
                itemBuilder: (c, idx) {
                  var item = activeItemsList[idx];
                  String status = item['status'] ?? 'PENDING';
                  bool isParcel = item['is_parcel'] == true;
                  String note = item['note'] ?? '';
                  int qty = int.parse(item['qty'].toString());
                  int subT = (int.parse(item['price'].toString()) * qty);

                  if (status == 'CANCELLED') {
                    return const SizedBox();
                  }

                  bool isItemDelayed =
                      orderMinsPassed >= 25 &&
                      (status == 'PENDING' || status == 'PREPARING');

                  Color statusColor;
                  String statusText;
                  if (status == 'READY') {
                    statusColor = const Color(0xFF05CD99);
                    statusText = "✅ Ready";
                  } else if (status == 'PREPARING') {
                    statusColor = Colors.orange;
                    statusText = "👨‍🍳 Preparing";
                  } else {
                    statusColor = Colors.blue;
                    statusText = "⏳ Pending";
                  }

                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isItemDelayed ? Colors.red.shade50 : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isItemDelayed
                            ? Colors.red.shade200
                            : Colors.grey.shade200,
                      ),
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
                                    "${item['qty']}x ${item['item_name']}",
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 16,
                                      color: isItemDelayed
                                          ? Colors.red.shade900
                                          : const Color(0xFF1E293B),
                                    ),
                                  ),
                                  if (isParcel)
                                    Container(
                                      margin: const EdgeInsets.only(left: 6),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.orange,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: const Text(
                                        'PACK',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  if (isItemDelayed)
                                    Container(
                                      margin: const EdgeInsets.only(left: 6),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.red,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Text(
                                        'LATE',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 8,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              if (note.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    "📝 Note: $note",
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isItemDelayed
                                          ? Colors.red.shade900
                                          : const Color(0xFFEF4444),
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 8),
                              Text(
                                statusText,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: statusColor,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Row(
                              children: [
                                if (status == 'PENDING')
                                  InkWell(
                                    onTap: () async {
                                      await _cds.updateOrderItemQuantity(
                                        activeOrderId,
                                        List.from(activeItemsList),
                                        idx,
                                        qty - 1,
                                      );
                                      if (qty - 1 <= 0 &&
                                          activeItemsList.length == 1) {
                                        if (mounted) {
                                          setState(
                                            () => _currentView =
                                                WaiterView.tables,
                                          );
                                        }
                                      }
                                    },
                                    child: const Icon(
                                      Icons.remove_circle,
                                      color: Color(0xFFEF4444),
                                      size: 22,
                                    ),
                                  ),
                                if (status == 'PENDING')
                                  const SizedBox(width: 10),
                                Text(
                                  "₹$subT",
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 16,
                                    color: isItemDelayed
                                        ? Colors.red.shade900
                                        : const Color(0xFF1E293B),
                                  ),
                                ),
                                if (status == 'PENDING')
                                  const SizedBox(width: 10),
                                if (status == 'PENDING')
                                  InkWell(
                                    onTap: () async {
                                      await _cds.updateOrderItemQuantity(
                                        activeOrderId,
                                        List.from(activeItemsList),
                                        idx,
                                        qty + 1,
                                      );
                                    },
                                    child: const Icon(
                                      Icons.add_circle,
                                      color: Color(0xFF05CD99),
                                      size: 22,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),

                            if (status == 'PENDING')
                              InkWell(
                                onTap: () async {
                                  List<dynamic> newDbList = List.from(
                                    activeItemsList,
                                  );
                                  int newTot = previousTotal - subT;
                                  await _cds.cancelOrderItem(
                                    activeOrderId,
                                    newDbList,
                                    idx,
                                    newTot,
                                  );

                                  bool allGone = true;
                                  for (var i in newDbList) {
                                    if (i['status'] != 'CANCELLED') {
                                      allGone = false;
                                    }
                                  }

                                  if (allGone) {
                                    if (mounted) {
                                      setState(() {
                                        _selectedTable = null;
                                        _currentView = WaiterView.tables;
                                      });
                                    }
                                  } else {
                                    if (mounted) {
                                      setState(() {});
                                    }
                                  }
                                },
                                child: const Icon(
                                  Icons.cancel,
                                  color: Color(0xFFEF4444),
                                  size: 24,
                                ),
                              )
                            else if (status != 'CANCELLED')
                              const Icon(
                                Icons.lock,
                                color: Colors.grey,
                                size: 18,
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black12,
                    blurRadius: 10,
                    offset: Offset(0, -5),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF4318FF),
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: () {
                            setState(() {
                              _currentView = WaiterView.menu;
                            });
                          },
                          icon: const Icon(
                            Icons.restaurant_menu,
                            color: Colors.white,
                            size: 18,
                          ),
                          label: const Text(
                            'ADD FOOD',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMenuScreen() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            onChanged: (val) =>
                setState(() => _menuSearchQuery = val.toLowerCase()),
            decoration: InputDecoration(
              hintText: 'Search food...',
              prefixIcon: const Icon(Icons.search, color: Color(0xFF64748B)),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(25),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
            ),
          ),
        ),
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: _menuStream,
            builder: (c, snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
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
                bool matchesCategory =
                    _selectedMenuCategory == 'All' ||
                    item['category'] == _selectedMenuCategory;
                bool matchesSearch = item['item_name']
                    .toString()
                    .toLowerCase()
                    .contains(_menuSearchQuery);
                return matchesCategory && matchesSearch;
              }).toList();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: categoriesList.length,
                      itemBuilder: (c, i) {
                        final cat = categoriesList[i];
                        bool isSel = cat == _selectedMenuCategory;
                        return GestureDetector(
                          onTap: () =>
                              setState(() => _selectedMenuCategory = cat),
                          child: Container(
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isSel
                                  ? const Color(0xFF4318FF)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isSel
                                    ? Colors.transparent
                                    : Colors.grey.shade300,
                              ),
                            ),
                            child: Text(
                              cat,
                              style: TextStyle(
                                color: isSel
                                    ? Colors.white
                                    : const Color(0xFF1E293B),
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 80),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 200,
                            crossAxisSpacing: 16,
                            mainAxisSpacing: 16,
                            childAspectRatio: 0.95,
                          ),
                      itemCount: filteredItems.length,
                      itemBuilder: (c, i) {
                        final item = filteredItems[i];
                        bool isAvail = item['is_available'] == true;
                        return GestureDetector(
                          onTap: () {
                            if (_selectedTable == null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    '⚠️ PLEASE SELECT A TABLE OR TAKEAWAY FIRST!',
                                  ),
                                  backgroundColor: Colors.red,
                                  duration: Duration(seconds: 3),
                                ),
                              );
                              return;
                            }
                            if (!isAvail) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Out of Stock!'),
                                  backgroundColor: Colors.red,
                                ),
                              );
                              return;
                            }
                            setState(() {
                              final existingIdx = _cartList.indexWhere(
                                (element) =>
                                    element['item']['id'] == item['id'] &&
                                    element['is_parcel'] == false &&
                                    (element['note'] == null ||
                                        element['note'] == ''),
                              );
                              if (existingIdx >= 0) {
                                _cartList[existingIdx]['quantity']++;
                              } else {
                                _cartList.add({
                                  'item': Map<String, dynamic>.from(item),
                                  'quantity': 1,
                                  'is_parcel': false,
                                  'note': '',
                                });
                              }
                            });
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: isAvail
                                  ? Colors.white
                                  : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isAvail
                                    ? Colors.transparent
                                    : Colors.red.shade100,
                                width: 2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: isAvail
                                        ? const Color(0xFFEEF2FF)
                                        : Colors.grey.shade200,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.restaurant_menu,
                                    color: isAvail
                                        ? const Color(0xFF4318FF)
                                        : Colors.grey,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  child: Text(
                                    item['item_name'].toString(),
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                      color: isAvail
                                          ? const Color(0xFF1E293B)
                                          : Colors.grey,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '₹${item['price']}',
                                  style: TextStyle(
                                    color: isAvail
                                        ? const Color(0xFF05CD99)
                                        : Colors.grey,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 15,
                                  ),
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

  void _showCartBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          return Container(
            height: MediaQuery.of(context).size.height * 0.85,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              children: [
                // HEADER
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: const BoxDecoration(
                    color: Color(0xFFF4F7FE),
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 🔥 FIX: ADDED EXPANDED AND MAXLINES TO CART HEADER 🔥
                      Expanded(
                        child: Text(
                          '${_selectedTable ?? ""} Cart',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF1E293B),
                          ),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 2,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.grey),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),

                // QUICK ACTIONS
                Container(
                  padding: const EdgeInsets.all(12),
                  color: Colors.white,
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => _showWaterOptionsDialog(setSheetState),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              '💧 Water',
                              style: TextStyle(
                                color: Colors.blue,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: InkWell(
                          onTap: () {
                            setSheetState(() {
                              setState(() {
                                _cartList.add({
                                  'item': {
                                    'id': DateTime.now().millisecondsSinceEpoch,
                                    'item_name': 'Leftover Packing',
                                    'price': 10,
                                    'kitchen_name': 'Counter',
                                  },
                                  'quantity': 1,
                                  'is_parcel': false,
                                  'note': '',
                                });
                              });
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Colors.orange.shade50,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              '📦 Pack ₹10',
                              style: TextStyle(
                                color: Colors.orange,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: InkWell(
                          onTap: () {
                            Navigator.pop(context);
                            _showCustomItemDialog(setSheetState);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: const Color(0xFFEEF2FF),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              '➕ Custom',
                              style: TextStyle(
                                color: Color(0xFF4318FF),
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // CART ITEMS
                Expanded(
                  child: _cartList.isEmpty
                      ? const Center(
                          child: Text(
                            "Cart is empty",
                            style: TextStyle(color: Colors.grey),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: _cartList.length,
                          itemBuilder: (c, i) {
                            final item = _cartList[i]['item'];
                            final qty = _cartList[i]['quantity'];
                            final note = _cartList[i]['note'] ?? '';
                            final bool isParc =
                                _cartList[i]['is_parcel'] ?? false;
                            final p = calculateItemPrice(item, note);
                            final bool isCounterItem =
                                item['kitchen_name'] == 'Counter';

                            return Card(
                              margin: const EdgeInsets.only(bottom: 12),
                              elevation: 0,
                              color: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(color: Colors.grey.shade200),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            children: [
                                              Text(
                                                item['item_name'],
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 16,
                                                  color: Color(0xFF1E293B),
                                                ),
                                              ),
                                              if (isParc)
                                                Container(
                                                  margin: const EdgeInsets.only(
                                                    left: 6,
                                                  ),
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 2,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.orange,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                  ),
                                                  child: const Text(
                                                    'PACK',
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 9,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          if (note.isNotEmpty)
                                            Text(
                                              "📝 $note",
                                              style: const TextStyle(
                                                color: Color(0xFFEF4444),
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          const SizedBox(height: 8),
                                          Wrap(
                                            spacing: 12,
                                            runSpacing: 8,
                                            children: [
                                              InkWell(
                                                onTap: () =>
                                                    _showNoteOnlyDialog(
                                                      i,
                                                      setSheetState,
                                                    ),
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 6,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: const Color(
                                                      0xFFEEF2FF,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                  ),
                                                  child: const Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        Icons.edit_note,
                                                        color: Color(
                                                          0xFF4318FF,
                                                        ),
                                                        size: 14,
                                                      ),
                                                      SizedBox(width: 4),
                                                      Text(
                                                        'Note',
                                                        style: TextStyle(
                                                          color: Color(
                                                            0xFF4318FF,
                                                          ),
                                                          fontSize: 11,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              InkWell(
                                                onTap: () =>
                                                    _showPriceOnlyDialog(
                                                      i,
                                                      setSheetState,
                                                    ),
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 6,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.green.shade50,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        Icons.edit,
                                                        color: Colors
                                                            .green
                                                            .shade700,
                                                        size: 12,
                                                      ),
                                                      const SizedBox(width: 4),
                                                      Text(
                                                        'Price',
                                                        style: TextStyle(
                                                          color: Colors
                                                              .green
                                                              .shade700,
                                                          fontSize: 11,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              if (!isCounterItem)
                                                InkWell(
                                                  onTap: () {
                                                    setSheetState(() {
                                                      setState(() {
                                                        _cartList[i]['is_parcel'] =
                                                            !isParc;
                                                      });
                                                    });
                                                  },
                                                  child: Container(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 8,
                                                          vertical: 6,
                                                        ),
                                                    child: Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Icon(
                                                          isParc
                                                              ? Icons.check_box
                                                              : Icons
                                                                    .check_box_outline_blank,
                                                          size: 16,
                                                          color: isParc
                                                              ? Colors.orange
                                                              : Colors.grey,
                                                        ),
                                                        const SizedBox(
                                                          width: 4,
                                                        ),
                                                        Text(
                                                          'Pack',
                                                          style: TextStyle(
                                                            fontSize: 12,
                                                            color: isParc
                                                                ? Colors.orange
                                                                : Colors.grey,
                                                            fontWeight:
                                                                FontWeight.bold,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              if (isCounterItem)
                                                const Text(
                                                  '✔ Counter Item',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    color: Color(0xFF05CD99),
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    Row(
                                      children: [
                                        IconButton(
                                          icon: const Icon(
                                            Icons.remove_circle_outline,
                                            color: Color(0xFFEF4444),
                                            size: 28,
                                          ),
                                          onPressed: () {
                                            setSheetState(() {
                                              setState(() {
                                                if (qty > 1) {
                                                  _cartList[i]['quantity']--;
                                                } else {
                                                  _cartList.removeAt(i);
                                                  if (_cartList.isEmpty) {
                                                    Navigator.pop(context);
                                                  }
                                                }
                                              });
                                            });
                                          },
                                        ),
                                        Text(
                                          '$qty',
                                          style: const TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.add_circle_outline,
                                            color: Color(0xFF05CD99),
                                            size: 28,
                                          ),
                                          onPressed: () {
                                            setSheetState(() {
                                              setState(() {
                                                _cartList[i]['quantity']++;
                                              });
                                            });
                                          },
                                        ),
                                      ],
                                    ),
                                    SizedBox(
                                      width: 55,
                                      child: Text(
                                        '₹${(p * qty)}',
                                        textAlign: TextAlign.right,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 16,
                                          color: Color(0xFF1E293B),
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

                // BOTTOM TOTAL / SEND KOT
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 10,
                        offset: const Offset(0, -5),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'Total Amount',
                              style: TextStyle(
                                color: Color(0xFF64748B),
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              '₹$_cartTotal',
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                          ],
                        ),
                        ElevatedButton.icon(
                          onPressed: _cartList.isEmpty || _isSending
                              ? null
                              : () async {
                                  final messenger = ScaffoldMessenger.of(
                                    context,
                                  );
                                  final nav = Navigator.of(context);

                                  setSheetState(() => _isSending = true);

                                  try {
                                    final List<Map<String, dynamic>>
                                    itemsFormatted = _cartList.map((v) {
                                      final bool isTakeaway = _selectedTable!
                                          .startsWith('Takeaway');
                                      final bool isCounterItem =
                                          v['item']['kitchen_name'] ==
                                          'Counter';

                                      return {
                                        'item_name': v['item']['item_name'],
                                        'price': calculateItemPrice(
                                          v['item'],
                                          v['note'] ?? '',
                                        ),
                                        'qty': v['quantity'],
                                        'kitchen_name':
                                            v['item']['kitchen_name'] ??
                                            'General',
                                        'status': isCounterItem
                                            ? 'READY'
                                            : 'PENDING',
                                        'is_parcel': isTakeaway
                                            ? true
                                            : (isCounterItem
                                                  ? false
                                                  : v['is_parcel']),
                                        'note': v['note'] ?? '',
                                      };
                                    }).toList();

                                    final int existingIdx = _currentActiveOrders
                                        .indexWhere(
                                          (o) =>
                                              o['order_type'] == _selectedTable,
                                        );

                                    if (existingIdx >= 0) {
                                      final existingOrder =
                                          _currentActiveOrders[existingIdx];

                                      final List<dynamic> existingItems =
                                          List.from(
                                            existingOrder['items_detail'] ?? [],
                                          );

                                      existingItems.addAll(itemsFormatted);

                                      final int newTotal =
                                          (int.tryParse(
                                                existingOrder['total_amount']
                                                    .toString(),
                                              ) ??
                                              0) +
                                          _cartTotal;

                                      await _cds.client
                                          .from('orders')
                                          .update({
                                            'items_detail': existingItems,
                                            'total_amount': newTotal,
                                            'is_paid': false,
                                          })
                                          .eq('id', existingOrder['id']);
                                    } else {
                                      await _cds.sendKOT(
                                        orderType: _selectedTable!,
                                        items: itemsFormatted,
                                        totalAmount: _cartTotal,
                                        staffName: _staffName,
                                      );
                                    }

                                    if (!mounted) return;

                                    setState(() {
                                      _cartList.clear();

                                      if (_selectedTable != null &&
                                          _selectedTable!.startsWith(
                                            'Takeaway',
                                          )) {
                                        _currentView = WaiterView.tables;
                                        _selectedTable = null;
                                      } else {
                                        _currentView = WaiterView.activeTable;
                                      }
                                    });

                                    nav.pop();
                                    _syncData();
                                  } catch (e) {
                                    messenger.showSnackBar(
                                      SnackBar(
                                        content: Text('Error: $e'),
                                        backgroundColor: Colors.red,
                                      ),
                                    );
                                  } finally {
                                    if (mounted) {
                                      setSheetState(() => _isSending = false);
                                    }
                                  }
                                },
                          icon: _isSending
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.send, color: Colors.white),
                          label: const Text(
                            'SEND KOT',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF4318FF),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 16,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}