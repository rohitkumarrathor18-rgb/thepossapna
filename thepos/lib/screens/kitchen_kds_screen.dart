// File: lib/screens/kitchen_kds_screen.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:audioplayers/audioplayers.dart';
import '../services/database_service.dart';
import '../utils/helpers.dart';
import 'splash_screen.dart';

class KitchenKdsScreen extends StatefulWidget {
  final bool isFromCounter;
  const KitchenKdsScreen({super.key, this.isFromCounter = false});

  @override
  State<KitchenKdsScreen> createState() => _KitchenKdsScreenState();
}

class _KitchenKdsScreenState extends State<KitchenKdsScreen> {
  final CDSEngine _cds = CDSEngine.instance;
  late Stream<List<Map<String, dynamic>>> _kotStream;
  late Stream<List<Map<String, dynamic>>> _kitchenStream;
  
  String? _selectedStation;
  String? _assignedSection;
  bool _isBatchView = false;
  String _kitchenSearchQuery = '';
  bool _isInitializing = true;
  
  StreamSubscription? _kitchenOrdersSub;
  final Map<int, int> _kitchenItemCounts = {};
  bool _isKitchenFirstLoad = true;
  
  @override
  void initState() {
    super.initState();
    WakelockPlus.enable(); 
    _initRoleAndStreams();
  }

  Future<void> _initRoleAndStreams() async {
    final prefs = await SharedPreferences.getInstance();
    _assignedSection = prefs.getString('saved_section') ?? 'ALL_STATIONS';
    
    if (_assignedSection != 'ALL_STATIONS' && _assignedSection != 'ALL') {
      _selectedStation = _assignedSection;
    }

    _kotStream = _cds.streamActiveOrders();
    _kitchenStream = _cds.streamKitchens();
    
    _kitchenOrdersSub = _kotStream.listen((orders) {
      if (!mounted) return;

      if (_selectedStation == null) { return; }
      if (_isKitchenFirstLoad) {
        _isKitchenFirstLoad = false;
        _updateKitchenCounts(orders);
        return;
      }
      
      bool hasNewForMe = false;
      for (var order in orders) {
        int id = order['id'];
        List<dynamic> items = order['items_detail'] ?? [];
        int myStationCount = items.where((i) {
          bool isService = i['item_name'].toString().startsWith('SERVICE:');
          bool isCounter = i['kitchen_name'].toString().trim().toLowerCase() == 'counter';
          if (isService || (_selectedStation == 'ALL_STATIONS' && isCounter)) { return false; }
          return (i['kitchen_name'].toString().trim().toLowerCase() == _selectedStation!.trim().toLowerCase() || _selectedStation == 'ALL_STATIONS');
        }).length;

        if (!_kitchenItemCounts.containsKey(id) || _kitchenItemCounts[id]! < myStationCount) {
          hasNewForMe = true;
        }
      }
      
      if (hasNewForMe) {
        try { 
          final player = AudioPlayer();
          player.play(AssetSource('new_order.mp3'));
          HapticFeedback.heavyImpact();
          Future.delayed(const Duration(milliseconds: 300), () => HapticFeedback.heavyImpact());
          Future.delayed(const Duration(milliseconds: 600), () => HapticFeedback.heavyImpact());

          if (mounted && context.mounted) {
            showProfessionalTopNotification(context, '👨‍🍳 New Order Alert!', 'New items arrived for $_selectedStation', Icons.restaurant, const Color(0xFFEF4444)); 
          }
        } catch(e) { 
          debugPrint("Notification error: $e"); 
        }
      }
      _updateKitchenCounts(orders);
    });

    if (mounted) { setState(() { _isInitializing = false; }); }
  }

  void _updateKitchenCounts(List<Map<String, dynamic>> orders) {
    if (mounted) {
      setState(() {
        for (var order in orders) {
          int id = order['id'];
          List<dynamic> items = order['items_detail'] ?? [];
          _kitchenItemCounts[id] = items.where((i) {
            bool isService = i['item_name'].toString().startsWith('SERVICE:');
            bool isCounter = i['kitchen_name'].toString().trim().toLowerCase() == 'counter';
            if (isService || (_selectedStation == 'ALL_STATIONS' && isCounter)) { return false; }
            return (i['kitchen_name'].toString().trim().toLowerCase() == _selectedStation!.trim().toLowerCase() || _selectedStation == 'ALL_STATIONS');
          }).length;
        }
      });
    }
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    _kitchenOrdersSub?.cancel();
    super.dispose();
  }
  
  void _logout() {
    SharedPreferences.getInstance().then((prefs) {
      prefs.remove('saved_role');
      prefs.remove('saved_username');
      prefs.remove('saved_section');
      if (mounted && context.mounted) {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const StaffLoginScreen()));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isInitializing) { return const Scaffold(body: Center(child: CircularProgressIndicator())); }

    if (_selectedStation == null) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          leading: widget.isFromCounter ? IconButton(icon: const Icon(Icons.arrow_back, color: Color(0xFF1E293B)), onPressed: () => Navigator.pop(context)) : null,
          backgroundColor: Colors.white, elevation: 1, shape: Border(bottom: BorderSide(color: Colors.grey.shade200)),
          title: Row(children: [if(!widget.isFromCounter) Image.asset('assets/icon.png', width: 35, height: 35, errorBuilder: (c, e, s) => const Icon(Icons.soup_kitchen, color: Color(0xFF2B3674))), const SizedBox(width: 12), const Expanded(child: Text('Select Kitchen Station', style: TextStyle(color: Color(0xFF1E293B), fontWeight: FontWeight.w900), overflow: TextOverflow.ellipsis))]),
          actions: [IconButton(icon: const Icon(Icons.logout, color: Colors.redAccent), onPressed: _logout)]
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _kitchenStream,
              builder: (context, snapshot) {
                if (!snapshot.hasData) { return const CircularProgressIndicator(color: Color(0xFF4318FF)); }
                final kitchens = snapshot.data ?? [];
                return Wrap(spacing: 20, runSpacing: 20, alignment: WrapAlignment.center, children: [_buildStationCard('ALL_STATIONS', 'Master Kitchen', Icons.dashboard), ...kitchens.map((k) => _buildStationCard(k['kitchen_name'].toString(), k['kitchen_name'].toString(), Icons.soup_kitchen))]);
              }
            )
          )
        )
      );
    }
    
    bool isSmallScreen = MediaQuery.of(context).size.width < 600;
    bool canChangeStation = (_assignedSection == 'ALL_STATIONS' || _assignedSection == 'ALL');

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        leading: widget.isFromCounter ? IconButton(icon: const Icon(Icons.arrow_back, color: Color(0xFF1E293B)), onPressed: () => Navigator.pop(context)) : null,
        backgroundColor: Colors.white, elevation: 1, shape: Border(bottom: BorderSide(color: Colors.grey.shade200)),
        title: Row(
          children: [
            if(!widget.isFromCounter) Image.asset('assets/icon.png', width: 32, height: 32, errorBuilder: (c, e, s) => const Icon(Icons.soup_kitchen, color: Color(0xFF4318FF))), 
            if(!widget.isFromCounter) const SizedBox(width: 8), 
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(_selectedStation == 'ALL_STATIONS' ? 'Master Kitchen' : 'Station: $_selectedStation', style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1E293B), fontSize: 16), overflow: TextOverflow.ellipsis),
                  const Text('Master 👨‍🍳', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10, color: Color(0xFF64748B))),
                ],
              )
            )
          ]
        ),
        actions: [
          if (canChangeStation) isSmallScreen ? IconButton(icon: const Icon(Icons.swap_horiz, color: Color(0xFF4318FF)), onPressed: () => setState(() => _selectedStation = null)) : TextButton.icon(onPressed: () => setState(() => _selectedStation = null), icon: const Icon(Icons.swap_horiz, color: Color(0xFF4318FF)), label: const Text('Change Station', style: TextStyle(color: Color(0xFF4318FF), fontWeight: FontWeight.bold))),
          IconButton(icon: const Icon(Icons.logout, color: Colors.redAccent), onPressed: _logout)
        ]
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 4, offset: const Offset(0, 2))]),
            child: isSmallScreen ? Column(children: [_buildToggleButtons(), const SizedBox(height: 12), _buildSearchBar()]) : Row(children: [_buildToggleButtons(), const SizedBox(width: 16), Expanded(child: _buildSearchBar())]),
          ),
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _kotStream,
              builder: (c, snapshot) {
                if (!snapshot.hasData) { return const Center(child: CircularProgressIndicator(color: Color(0xFF4318FF))); }
                final allKots = snapshot.data ?? [];
                List<Map<String, dynamic>> stationKots = [];
                
                for (var order in allKots) {
                  List<dynamic> items = order['items_detail'] ?? [];
                  bool hasMyItems = items.any((i) {
                    bool isService = i['item_name'].toString().startsWith('SERVICE:');
                    bool isCounter = i['kitchen_name'].toString().trim().toLowerCase() == 'counter';
                    if (isService || (_selectedStation == 'ALL_STATIONS' && isCounter)) { return false; }
                    bool isMyStation = (i['kitchen_name'].toString().trim().toLowerCase() == _selectedStation!.trim().toLowerCase() || _selectedStation == 'ALL_STATIONS');
                    bool isPendingOrPrep = (i['status'] == 'PENDING' || i['status'] == 'PREPARING');
                    bool matchesSearch = i['item_name'].toString().toLowerCase().contains(_kitchenSearchQuery);
                    return isMyStation && isPendingOrPrep && matchesSearch;
                  });
                  if (hasMyItems) { stationKots.add(order); }
                }
                
                if (stationKots.isEmpty) { return Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)]), child: const Text("No orders found...", style: TextStyle(color: Color(0xFF1E293B), fontWeight: FontWeight.bold, fontSize: 16)))); }
                
                // 🔥 NEW BATCH VIEW UI - PURE SUMMARY FORMAT 🔥
                if (_isBatchView) {
                  Map<String, List<Map<String, dynamic>>> batchDetails = {};
                  for (var order in stationKots) {
                    List<dynamic> items = order['items_detail'] ?? [];
                    for (int idx = 0; idx < items.length; idx++) {
                      var item = items[idx];
                      bool isService = item['item_name'].toString().startsWith('SERVICE:');
                      bool isCounter = item['kitchen_name'].toString().trim().toLowerCase() == 'counter';
                      if (isService || (_selectedStation == 'ALL_STATIONS' && isCounter)) { continue; }
                      
                      bool isMyStation = (_selectedStation == 'ALL_STATIONS' || item['kitchen_name'].toString().trim().toLowerCase() == _selectedStation!.trim().toLowerCase());
                      bool matchesSearch = item['item_name'].toString().toLowerCase().contains(_kitchenSearchQuery);
                      
                      if (isMyStation && (item['status'] == 'PENDING' || item['status'] == 'PREPARING') && matchesSearch) {
                        batchDetails.putIfAbsent(item['item_name'].toString(), () => []).add({
                          'order_id': order['id'],
                          'order_type': order['order_type'],
                          'item': item,
                        });
                      }
                    }
                  }
                  
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const Text('CONSOLIDATED BATCH SUMMARY', style: TextStyle(color: Color(0xFF1E293B), fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 1.5)), 
                          const SizedBox(height: 24),
                          Wrap(
                            spacing: 20,
                            runSpacing: 20,
                            alignment: WrapAlignment.center,
                            children: batchDetails.entries.map((entry) {
                              int totalQty = entry.value.fold(0, (sum, i) => sum + (int.tryParse(i['item']['qty'].toString()) ?? 0));
                              
                              return Container(
                                width: isSmallScreen ? double.infinity : 350,
                                decoration: BoxDecoration(
                                  color: Colors.white, 
                                  borderRadius: BorderRadius.circular(16), 
                                  border: Border.all(color: Colors.grey.shade200),
                                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10, offset: const Offset(0, 4))]
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min, // Automatically adjust height based on content
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14), 
                                      decoration: const BoxDecoration(color: Color(0xFFEEF2FF), borderRadius: BorderRadius.vertical(top: Radius.circular(16))), 
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween, 
                                        children: [
                                          Expanded(child: Text(entry.key, style: const TextStyle(color: Color(0xFF4318FF), fontSize: 16, fontWeight: FontWeight.w900), overflow: TextOverflow.ellipsis)), 
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                            decoration: BoxDecoration(color: const Color(0xFF4318FF), borderRadius: BorderRadius.circular(8)),
                                            child: Text('Qty: $totalQty', style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold))
                                          )
                                        ]
                                      )
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.all(16.0),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: entry.value.map((bItem) {
                                          var actualItem = bItem['item'];
                                          bool isParcel = actualItem['is_parcel'] == true; 
                                          String note = actualItem['note'] ?? '';
                                          return Padding(
                                            padding: const EdgeInsets.only(bottom: 12.0), 
                                            child: Row(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                const Icon(Icons.arrow_right, color: Colors.grey, size: 20), 
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Wrap(
                                                        crossAxisAlignment: WrapCrossAlignment.center,
                                                        children: [
                                                          Text('${actualItem['qty']}x ', style: const TextStyle(color: Color(0xFF1E293B), fontWeight: FontWeight.w900, fontSize: 14)), 
                                                          Text('${bItem['order_type']}', style: const TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.bold, fontSize: 13)), 
                                                          if (isParcel) Container(margin: const EdgeInsets.only(left: 6), padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: Colors.orange, borderRadius: BorderRadius.circular(4)), child: const Text('PACK', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold))), 
                                                        ],
                                                      ),
                                                      if (note.isNotEmpty) Padding(
                                                        padding: const EdgeInsets.only(top: 4),
                                                        child: Text('📝 $note', style: const TextStyle(color: Colors.redAccent, fontSize: 12, fontWeight: FontWeight.bold)),
                                                      )
                                                    ],
                                                  )
                                                ),
                                              ]
                                            )
                                          );
                                        }).toList()
                                      )
                                    )
                                  ]
                                )
                              );
                            }).toList()
                          )
                        ]
                      )
                    )
                  );
                }

                return SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      spacing: 16,
                      runSpacing: 16,
                      alignment: WrapAlignment.start,
                      children: stationKots.map((order) {
                        final String tableName = order['order_type'] ?? 'Unknown';
                        final String time = order['created_at'] != null ? formatToAMPM(order['created_at']) : '--:--';
                        final List<dynamic> allItems = order['items_detail'] ?? [];
                        
                        int minsPassed = 0;
                        if (order['created_at'] != null) {
                          minsPassed = DateTime.now().difference(DateTime.parse(order['created_at']).toLocal()).inMinutes;
                        }
                        bool isLate = minsPassed >= 25;

                        return Container(
                          width: isSmallScreen ? double.infinity : 340,
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: isLate ? Colors.red : Colors.transparent, width: 2), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 15, offset: const Offset(0, 5))]),
                          child: Column(
                            mainAxisSize: MainAxisSize.min, 
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                decoration: BoxDecoration(color: isLate ? Colors.redAccent : const Color(0xFF1E293B), borderRadius: const BorderRadius.vertical(top: Radius.circular(14))),
                                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Expanded(child: Text(tableName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white), overflow: TextOverflow.ellipsis)), Text(isLate ? '⚠️ $minsPassed Mins Late' : time, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white))])
                              ),
                              ListView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                padding: const EdgeInsets.all(12), itemCount: allItems.length,
                                itemBuilder: (c, idx) {
                                  final item = allItems[idx];
                                  bool isService = item['item_name'].toString().startsWith('SERVICE:'); bool isCounter = item['kitchen_name'].toString().trim().toLowerCase() == 'counter';
                                  if (isService || (_selectedStation == 'ALL_STATIONS' && isCounter)) { return const SizedBox(); }
                                  bool isMyStation = (item['kitchen_name'].toString().trim().toLowerCase() == _selectedStation!.trim().toLowerCase() || _selectedStation == 'ALL_STATIONS');
                                  bool matchesSearch = item['item_name'].toString().toLowerCase().contains(_kitchenSearchQuery);
                                  if (!isMyStation || !matchesSearch || item['status'] == 'CANCELLED' || item['status'] == 'READY') { return const SizedBox(); }
                                  
                                  bool isParcel = item['is_parcel'] == true; String itemStatus = item['status'] ?? 'PENDING'; String itemNote = item['note'] ?? '';
                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8)),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)), child: Text('${item['qty']}x', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF4318FF)))), const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(_selectedStation == 'ALL_STATIONS' ? '${item['item_name']} • ${item['kitchen_name']}' : item['item_name'].toString(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF1E293B))),
                                                  if (itemNote.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text("📝 NOTE: $itemNote", style: const TextStyle(color: Colors.redAccent, fontSize: 12, fontWeight: FontWeight.bold))),
                                                  if (isParcel) Container(margin: const EdgeInsets.only(top: 4), padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: Colors.orange, borderRadius: BorderRadius.circular(4)), child: const Text('PACK PARCEL', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold, letterSpacing: 1)))
                                                ]
                                              )
                                            )
                                          ]
                                        ),
                                        const SizedBox(height: 12),
                                        Row(
                                          children: [
                                            if (itemStatus == 'PENDING') Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF59E0B), padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))), onPressed: () => _cds.updateKitchenItemStatus(order['id'], allItems, idx, 'PREPARING', order['total_amount'], order['status'] ?? ''), icon: const Icon(Icons.play_arrow, color: Colors.white, size: 18), label: const Text('ACCEPT', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13))))
                                            else if (itemStatus == 'PREPARING') Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF05CD99), padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))), onPressed: () => _cds.updateKitchenItemStatus(order['id'], allItems, idx, 'READY', order['total_amount'], order['status'] ?? ''), icon: const Icon(Icons.check, color: Colors.white, size: 18), label: const Text('READY', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13))))
                                          ],
                                        )
                                      ]
                                    )
                                  );
                                }
                              )
                            ],
                          )
                        );
                      }).toList()
                    ),
                  ),
                );
              }
            )
          )
        ],
      )
    );
  }

  Widget _buildToggleButtons() {
    return Container(
      decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(12)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(onTap: () => setState(() => _isBatchView = false), child: Container(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12), alignment: Alignment.center, decoration: BoxDecoration(color: !_isBatchView ? const Color(0xFF4318FF) : Colors.transparent, borderRadius: BorderRadius.circular(12)), child: Text('Table View', style: TextStyle(color: !_isBatchView ? Colors.white : const Color(0xFF1E293B), fontWeight: FontWeight.bold, fontSize: 14)))),
          InkWell(onTap: () => setState(() => _isBatchView = true), child: Container(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12), alignment: Alignment.center, decoration: BoxDecoration(color: _isBatchView ? const Color(0xFF4318FF) : Colors.transparent, borderRadius: BorderRadius.circular(12)), child: Text('Batch Mode', style: TextStyle(color: _isBatchView ? Colors.white : const Color(0xFF1E293B), fontWeight: FontWeight.bold, fontSize: 14))))
        ]
      )
    );
  }

  Widget _buildSearchBar() {
    return TextField(onChanged: (val) { setState(() { _kitchenSearchQuery = val.toLowerCase(); }); }, decoration: InputDecoration(hintText: 'Search food in orders...', prefixIcon: const Icon(Icons.search, color: Color(0xFF64748B)), contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none), filled: true, fillColor: const Color(0xFFF8FAFC)));
  }

  Widget _buildStationCard(String id, String title, IconData icon) {
    return InkWell(onTap: () { setState(() { _selectedStation = id; _isKitchenFirstLoad = true; }); }, child: Container(width: 180, height: 140, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4))]), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(icon, size: 50, color: const Color(0xFF4318FF)), const SizedBox(height: 12), Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF1E293B), fontSize: 16, fontWeight: FontWeight.bold))])));
  }
}