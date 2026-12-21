import 'dart:async';
// File: lib/services/database_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CDSEngine {
  CDSEngine._() {
    _openSessionsHub.transform = _applySessionOverlay;
    _activeOrdersHub.transform = _applyOrderOverlay;
  }
  static final CDSEngine instance = CDSEngine._();

  SupabaseClient get client => Supabase.instance.client;

  List _toMapList(dynamic rows) {
    if (rows is! List) return [];
    return rows.map((e) => Map.from(e as Map)).toList();
  }

  // ==========================================
  // 1. REAL-TIME STREAMS
  // ==========================================

  

  late final _CachedStreamHub<List<Map<String, dynamic>>> _zonesHub = _CachedStreamHub<List<Map<String, dynamic>>>(
    () => client
        .from('zones')
        .stream(primaryKey: ['id'])
        .order('id', ascending: true)
        .map((rows) => rows.map((e) => Map<String, dynamic>.from(e)).toList()),
  );

  late final _CachedStreamHub<List<Map<String, dynamic>>> _tablesHub = _CachedStreamHub<List<Map<String, dynamic>>>(
    () => client
        .from('tables')
        .stream(primaryKey: ['id'])
        .order('id', ascending: true)
        .map((rows) => rows.map((e) => Map<String, dynamic>.from(e)).toList()),
  );

  late final _CachedStreamHub<List<Map<String, dynamic>>> _menuHub = _CachedStreamHub<List<Map<String, dynamic>>>(
    () => client
        .from('menu_item')
        .stream(primaryKey: ['id'])
        .order('item_name', ascending: true)
        .map((rows) => rows.map((e) => Map<String, dynamic>.from(e)).toList()),
  );

  late final _CachedStreamHub<List<Map<String, dynamic>>> _openSessionsHub = _CachedStreamHub<List<Map<String, dynamic>>>(
    () => client
        .from('table_sessions')
        .stream(primaryKey: ['id'])
        .eq('status', 'OPEN')
        .order('opened_at', ascending: true)
        .map((rows) => rows.map((e) => Map<String, dynamic>.from(e)).toList()),
  );

  late final _CachedStreamHub<List<Map<String, dynamic>>> _activeOrdersHub = _CachedStreamHub<List<Map<String, dynamic>>>(
    () => client
        .from('orders')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .limit(500)
        .map((rows) {
          final active = rows
              .where((o) {
                final st = (o['status'] ?? '').toString().toUpperCase();
                return st != 'COMPLETED' && st != 'CANCELLED';
              })
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          active.sort((a, b) => (a['created_at'] ?? '')
              .toString()
              .compareTo((b['created_at'] ?? '').toString()));
          return active;
        }),
  );

  List<Map<String, dynamic>>? get cachedZones => _zonesHub.latest;
  List<Map<String, dynamic>>? get cachedTables => _tablesHub.latest;
  List<Map<String, dynamic>>? get cachedMenu => _menuHub.latest;
  List<Map<String, dynamic>>? get cachedOpenSessions => _openSessionsHub.latest;
  List<Map<String, dynamic>>? get cachedActiveOrders => _activeOrdersHub.latest;

  Stream<List<Map<String, dynamic>>> streamZones() => _zonesHub.stream;
  Stream<List<Map<String, dynamic>>> streamTables() => _tablesHub.stream;
  Stream<List<Map<String, dynamic>>> streamMenu() => _menuHub.stream;
  Stream<List<Map<String, dynamic>>> streamOpenSessions() {
    _ensureWindowsSync();
    return _openSessionsHub.stream;
  }
  Stream<List<Map<String, dynamic>>> streamActiveOrders() {
    _ensureWindowsSync();
    return _activeOrdersHub.stream;
  }

  Timer? _windowsSyncTimer;
  bool _isRefreshingCaches = false;
  int _cacheSyncToken = 0;

  void _ensureWindowsSync() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.windows) return;
    if (_windowsSyncTimer != null) return;
    _windowsSyncTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      unawaited(refreshActiveCaches());
    });
  }

  void _evictSessionFromLocalCache({
    String? sessionId,
    List<int>? orderIds,
  }) {
    _cacheSyncToken++;
    final ids = orderIds ?? const <int>[];
    for (final id in ids) {
      _evictedOrderIds.add(id);
      _pendingOrderPatches.remove(id);
      _pendingAddedOrders.remove(id);
    }
    if (sessionId != null && sessionId.isNotEmpty) {
      _evictedSessionIds.add(sessionId);
      _pendingAddedOrders.removeWhere(
        (_, v) => v['session_id']?.toString() == sessionId,
      );
    }
    _activeOrdersHub.reemit();
    _openSessionsHub.reemit();

    Future.delayed(const Duration(seconds: 5), () {
      for (final id in ids) {
        _evictedOrderIds.remove(id);
      }
      if (sessionId != null && sessionId.isNotEmpty) {
        _evictedSessionIds.remove(sessionId);
      }
    });
  }

  Future<void> refreshActiveCaches() async {
    if (_isRefreshingCaches) return;
    _isRefreshingCaches = true;
    final int syncToken = ++_cacheSyncToken;
    try {
      final results = await Future.wait([
        client
            .from('orders')
            .select()
            .neq('status', 'COMPLETED')
            .neq('status', 'CANCELLED')
            .order('created_at', ascending: false)
            .limit(500),
        client
            .from('table_sessions')
            .select()
            .eq('status', 'OPEN')
            .order('opened_at', ascending: true),
      ]);
      if (syncToken != _cacheSyncToken) return;

      final activeOrders = results[0]
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final openSessions = results[1]
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      _activeOrdersHub.pushLocal(activeOrders);
      _openSessionsHub.pushLocal(openSessions);
    } catch (e) {
      debugPrint('Windows fallback cache sync error: $e');
    } finally {
      _isRefreshingCaches = false;
    }
  }

  late final _CachedStreamHub<List<Map<String, dynamic>>> _addonsHub = _CachedStreamHub<List<Map<String, dynamic>>>(
    () => client
        .from('category_addons')
        .stream(primaryKey: ['id'])
        .order('addon_name', ascending: true)
        .map((rows) => rows.map((e) => Map<String, dynamic>.from(e)).toList()),
  );

  List<Map<String, dynamic>>? get cachedAddons => _addonsHub.latest;
  Stream<List<Map<String, dynamic>>> streamCategoryAddons() => _addonsHub.stream;

  late final _CachedStreamHub<List<Map<String, dynamic>>> _kitchensHub =
      _CachedStreamHub<List<Map<String, dynamic>>>(
    () => client
        .from('kitchens')
        .stream(primaryKey: ['id'])
        .order('id', ascending: true)
        .map((rows) => rows.map((e) => Map<String, dynamic>.from(e)).toList()),
  );

  late final _CachedStreamHub<List<Map<String, dynamic>>> _staffHub =
      _CachedStreamHub<List<Map<String, dynamic>>>(
    () => client
        .from('staff')
        .stream(primaryKey: ['id'])
        .order('id', ascending: true)
        .map((rows) => rows.map((e) => Map<String, dynamic>.from(e)).toList()),
  );

  late final _CachedStreamHub<List<Map<String, dynamic>>> _inventoryHub =
      _CachedStreamHub<List<Map<String, dynamic>>>(
    () => client
        .from('inventory')
        .stream(primaryKey: ['id'])
        .order('id', ascending: false)
        .map((rows) => rows.map((e) => Map<String, dynamic>.from(e)).toList()),
  );

  List<Map<String, dynamic>>? get cachedKitchens => _kitchensHub.latest;
  List<Map<String, dynamic>>? get cachedStaff => _staffHub.latest;
  List<Map<String, dynamic>>? get cachedInventory => _inventoryHub.latest;

  Stream<List<Map<String, dynamic>>> streamKitchens() => _kitchensHub.stream;
  Stream<List<Map<String, dynamic>>> streamStaff() => _staffHub.stream;
  Stream<List<Map<String, dynamic>>> streamInventory() => _inventoryHub.stream;

  final Map<int, Map<String, dynamic>> _pendingOrderPatches = {};
  final Map<int, int> _pendingOrderVersions = {};
  final Map<int, Map<String, dynamic>> _pendingAddedOrders = {};
  final Set<int> _evictedOrderIds = {};
  final Set<String> _evictedSessionIds = {};
  final Map<int, Future<void>> _orderWriteQueue = {};
  final Map<String, Map<String, dynamic>> _analyticsCache = {};
  final Map<String, DateTime> _analyticsCacheTime = {};
  bool _warmedUp = false;

  void warmUp() {
    if (_warmedUp) return;
    _warmedUp = true;
    _zonesHub._ensureStarted();
    _tablesHub._ensureStarted();
    _menuHub._ensureStarted();
    _openSessionsHub._ensureStarted();
    _activeOrdersHub._ensureStarted();
    _addonsHub._ensureStarted();
    _kitchensHub._ensureStarted();
    _staffHub._ensureStarted();
    _inventoryHub._ensureStarted();
    _ensureWindowsSync();
    unawaited(getShopSettings());
    final now = DateTime.now();
    unawaited(fetchAnalytics(
      startDate: DateTime(now.year, now.month, now.day),
      endDate: DateTime(now.year, now.month, now.day, 23, 59, 59),
    ));
  }

  List<Map<String, dynamic>> _applySessionOverlay(
    List<Map<String, dynamic>> rows,
  ) {
    if (_evictedSessionIds.isEmpty) return rows;
    return rows
        .where((s) => !_evictedSessionIds.contains(s['id']?.toString() ?? ''))
        .toList();
  }

  List<Map<String, dynamic>> _applyOrderOverlay(
    List<Map<String, dynamic>> rows,
  ) {
    final out = <Map<String, dynamic>>[];
    final seenIds = <int>{};
    for (final row in rows) {
      final id = int.tryParse((row['id'] ?? '').toString());
      final sid = row['session_id']?.toString() ?? '';
      if (id != null && _evictedOrderIds.contains(id)) continue;
      if (sid.isNotEmpty && _evictedSessionIds.contains(sid)) continue;
      if (id != null) seenIds.add(id);
      if (id != null && _pendingOrderPatches.containsKey(id)) {
        out.add(Map<String, dynamic>.from(_pendingOrderPatches[id]!));
      } else {
        out.add(row);
      }
    }
    if (_pendingAddedOrders.isNotEmpty) {
      final added = <Map<String, dynamic>>[];
      for (final entry in _pendingAddedOrders.entries) {
        if (!seenIds.contains(entry.key)) {
          final sid = entry.value['session_id']?.toString() ?? '';
          if (sid.isEmpty || !_evictedSessionIds.contains(sid)) {
            added.add(Map<String, dynamic>.from(entry.value));
          }
        }
      }
      if (added.isNotEmpty) return [...added, ...out];
    }
    return out;
  }

  Map<String, dynamic>? _findOrderRow(int orderId) {
    if (_pendingOrderPatches.containsKey(orderId)) {
      return Map<String, dynamic>.from(_pendingOrderPatches[orderId]!);
    }
    if (_pendingAddedOrders.containsKey(orderId)) {
      return Map<String, dynamic>.from(_pendingAddedOrders[orderId]!);
    }
    final latest = _activeOrdersHub.latest;
    if (latest != null) {
      for (final r in latest) {
        if (int.tryParse((r['id'] ?? '').toString()) == orderId) {
          return Map<String, dynamic>.from(r);
        }
      }
    }
    return null;
  }

  String _analyticsKey(DateTime start, DateTime end) =>
      '${start.year}-${start.month}-${start.day}_${end.year}-${end.month}-${end.day}';

  Map<String, dynamic>? getCachedAnalytics({
    required DateTime startDate,
    required DateTime endDate,
  }) {
    final cached = _analyticsCache[_analyticsKey(startDate, endDate)];
    return cached == null ? null : Map<String, dynamic>.from(cached);
  }

  Future<void> updateZoneBooking({
    required int zoneId,
    required bool isBooked,
    String bookingTitle = '',
    String bookingNote = '',
  }) async {
    await client
        .from('zones')
        .update({
          'is_booked': isBooked,
          'booking_title': isBooked ? bookingTitle.trim() : '',
          'booking_note': isBooked ? bookingNote.trim() : '',
        })
        .eq('id', zoneId);
  }

  // ==========================================
  // 2. SHOP SETTINGS
  // ==========================================

  Map? _cachedShopSettings;
  DateTime? _shopSettingsFetchedAt;

  Future getShopSettings({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _cachedShopSettings != null &&
        _shopSettingsFetchedAt != null &&
        DateTime.now().difference(_shopSettingsFetchedAt!).inSeconds < 60) {
      return Map.from(_cachedShopSettings!);
    }
    try {
      final data = await client
          .from('shop_settings')
          .select()
          .limit(1)
          .maybeSingle();
      final res = data != null ? Map.from(data) : {};
      _cachedShopSettings = res;
      _shopSettingsFetchedAt = DateTime.now();
      return Map.from(res);
    } catch (e) {
      debugPrint('getShopSettings error: $e');
      return _cachedShopSettings != null ? Map.from(_cachedShopSettings!) : {};
    }
  }

  // ==========================================
  // 3. TABLE SESSIONS (DINE-IN & SPLIT)
  // ==========================================

  Future createTableSession({
    required int physicalTableId,
    required String openedBy,
    bool createNew = false,
  }) async {
    if (!createNew) {
      final existing = await client
          .from('table_sessions')
          .select()
          .eq('physical_table_id', physicalTableId)
          .eq('status', 'OPEN')
          .order('opened_at', ascending: true)
          .limit(1)
          .maybeSingle();

      if (existing != null) {
        return Map.from(existing);
      }
    }

    final tableData = await client
        .from('tables')
        .select('table_name')
        .eq('id', physicalTableId)
        .maybeSingle();

    final String tableName =
        tableData?['table_name']?.toString() ?? 'Table $physicalTableId';

    final inserted = await client
        .from('table_sessions')
        .insert({
          'physical_table_id': physicalTableId,
          'session_label': tableName,
          'status': 'OPEN',
          'opened_by': openedBy,
          'opened_at': DateTime.now().toUtc().toIso8601String(),
        })
        .select()
        .single();

    return Map.from(inserted);
  }

  Future closeTableSession(String sessionId) async {
    await client
        .from('table_sessions')
        .update({
          'status': 'CLOSED',
          'closed_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', sessionId);
    _evictSessionFromLocalCache(sessionId: sessionId);
    unawaited(refreshActiveCaches());
  }

  // ==========================================
  // 4. KOT & ORDER MANAGEMENT
  // ==========================================

  Future createKOT({
    required String sessionId,
    required String orderType,
    required List items,
    required int totalAmount,
    required String staffName,
    required String createdBy,
    bool isFromCounter = false,
  }) async {
    final safeItems = _toMapList(items);
    int computedTotal = 0;
    for (final map in safeItems) {
      if (map['status'] != 'CANCELLED') {
        final p = int.tryParse(map['price'].toString()) ?? 0;
        final q = int.tryParse(map['qty'].toString()) ?? 0;
        computedTotal += p * q;
      }
    }

    if (isFromCounter) {
      for (final map in safeItems) {
        if (map['status'] != 'CANCELLED') {
          map['status'] = 'SERVED';
          map['kitchen_name'] = 'Counter';
        }
      }
    }
    final bool allServed =
        safeItems.isNotEmpty && safeItems.every((i) => i['status'] == 'SERVED');
    final bool allReady =
        safeItems.isNotEmpty && safeItems.every((i) => i['status'] == 'READY');
    final String initialOrderStatus = (isFromCounter || allServed)
        ? 'SERVED'
        : (allReady ? 'READY' : 'PENDING');

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final int finalAmount = computedTotal > 0 ? computedTotal : totalAmount;
    final int tempId = -DateTime.now().microsecondsSinceEpoch;
    final Map<String, dynamic> payload = {
      'session_id': sessionId.isEmpty ? null : sessionId,
      'order_type': orderType,
      'items_detail': safeItems,
      'total_amount': finalAmount,
      'status': initialOrderStatus,
      'staff_name': staffName,
      'created_by': createdBy,
      'created_at': nowIso,
    };

    _pendingAddedOrders[tempId] = {'id': tempId, ...payload};
    _activeOrdersHub.reemit();

    try {
      final res = await client
          .from('orders')
          .insert(payload)
          .select('id')
          .single();
      final int realId = res['id'] as int;
      _pendingAddedOrders.remove(tempId);
      _pendingAddedOrders[realId] = {'id': realId, ...payload};
      _activeOrdersHub.reemit();
      Future.delayed(const Duration(seconds: 3), () {
        _pendingAddedOrders.remove(realId);
      });
      return realId;
    } catch (e) {
      _pendingAddedOrders.remove(tempId);
      _activeOrdersHub.reemit();
      rethrow;
    }
  }

  Future updateKitchenItemStatus(
    int orderId,
    List items,
    int idx,
    String nextStatus,
    int totalAmount,
    String currentOrderStatus,
  ) {
    final baseRow = _findOrderRow(orderId);
    final List sourceItems =
        (baseRow != null &&
                baseRow['items_detail'] is List &&
                (baseRow['items_detail'] as List).length > idx)
            ? (baseRow['items_detail'] as List)
            : items;
    final updatedItems = _toMapList(sourceItems);

    if (idx >= 0 && idx < updatedItems.length) {
      updatedItems[idx]['status'] = nextStatus;
    }

    int exactOrderTotal = 0;
    for (final it in updatedItems) {
      if (it['status'] != 'CANCELLED') {
        final p = int.tryParse(it['price'].toString()) ?? 0;
        final q = int.tryParse(it['qty'].toString()) ?? 0;
        exactOrderTotal += p * q;
      }
    }

    final String effectiveOrderStatus =
        baseRow?['status']?.toString() ?? currentOrderStatus;
    String derivedStatus = effectiveOrderStatus;
    if (effectiveOrderStatus != 'BILL_REQUESTED') {
      final active =
          updatedItems.where((i) => i['status'] != 'CANCELLED').toList();
      if (active.isEmpty) {
        derivedStatus = 'CANCELLED';
      } else if (active.every((i) => i['status'] == 'SERVED')) {
        derivedStatus = 'SERVED';
      } else if (active.every(
        (i) => i['status'] == 'READY' || i['status'] == 'SERVED',
      )) {
        derivedStatus = 'READY';
      } else if (active.any((i) => i['status'] == 'PREPARING')) {
        derivedStatus = 'PREPARING';
      } else {
        derivedStatus = 'PENDING';
      }
    }

    final int myVersion = (_pendingOrderVersions[orderId] ?? 0) + 1;
    _pendingOrderVersions[orderId] = myVersion;
    if (baseRow != null) {
      final nextRow = Map<String, dynamic>.from(baseRow);
      nextRow['items_detail'] = updatedItems;
      nextRow['total_amount'] = exactOrderTotal;
      nextRow['status'] = derivedStatus;
      _pendingOrderPatches[orderId] = nextRow;
      _activeOrdersHub.reemit();
    }

    final prev = _orderWriteQueue[orderId] ?? Future<void>.value();
    final next = prev.then<void>((_) {}, onError: (_) {}).then<void>((_) async {
      try {
        await client
            .from('orders')
            .update({
              'items_detail': updatedItems,
              'total_amount': exactOrderTotal,
              'status': derivedStatus,
            })
            .eq('id', orderId);
        Future.delayed(const Duration(milliseconds: 1200), () {
          if (_pendingOrderVersions[orderId] == myVersion) {
            _pendingOrderPatches.remove(orderId);
            _activeOrdersHub.reemit();
          }
        });
      } catch (e) {
        if (_pendingOrderVersions[orderId] == myVersion) {
          _pendingOrderPatches.remove(orderId);
          _activeOrdersHub.reemit();
        }
        rethrow;
      }
    });
    _orderWriteQueue[orderId] = next;
    return next;
  }

  Future markTableDone(String tableName) async {
    await client
        .from('orders')
        .update({'status': 'BILL_REQUESTED'})
        .eq('order_type', tableName)
        .neq('status', 'COMPLETED')
        .neq('status', 'CANCELLED');
  }

  Future settleOrderSession({
    required String? sessionId,
    required String orderType,
    required List activeOrders,
    required int totalAmount,
    required String paymentMode,
    required String settledBy,
  }) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final safeOrders = _toMapList(activeOrders);
    final List allItems = [];
    final List<int> orderIds = [];
    int computedGrandTotal = 0;

    for (final o in safeOrders) {
      final oid = int.tryParse((o['id'] ?? '').toString());
      if (oid != null) orderIds.add(oid);
      for (final raw in (o['items_detail'] ?? [])) {
        final item = Map.from(raw as Map);
        if (item['status'] != 'CANCELLED') {
          allItems.add(item);
          final p = int.tryParse(item['price'].toString()) ?? 0;
          final q = int.tryParse(item['qty'].toString()) ?? 0;
          computedGrandTotal += p * q;
        }
      }
    }

    final int finalBill =
        computedGrandTotal > 0 ? computedGrandTotal : totalAmount;

    _evictSessionFromLocalCache(sessionId: sessionId, orderIds: orderIds);

    final List<Future<dynamic>> writes = [
      client.from('order_history').insert({
        'session_id': sessionId,
        'order_type': orderType,
        'items_detail': allItems,
        'total_amount': finalBill,
        'payment_mode': paymentMode,
        'settled_by': settledBy,
        'created_at': nowIso,
      }),
    ];

    if (sessionId != null && sessionId.isNotEmpty) {
      writes.add(() async {
        try {
          await client
              .from('qr_orders')
              .update({'status': 'SETTLED', 'updated_at': nowIso})
              .eq('pos_session_id', sessionId)
              .eq('status', 'ACCEPTED');
        } catch (_) {}
      }());
    }
    if (orderIds.isNotEmpty) {
      writes.add(() async {
        try {
          await client
              .from('qr_orders')
              .update({'status': 'SETTLED', 'updated_at': nowIso})
              .inFilter('pos_order_id', orderIds)
              .eq('status', 'ACCEPTED');
        } catch (_) {}
      }());
    }
    if (orderIds.isNotEmpty) {
      writes.add(
        client
            .from('orders')
            .update({'status': 'COMPLETED'})
            .inFilter('id', orderIds),
      );
    }
    if (sessionId != null && sessionId.isNotEmpty) {
      writes.add(
        client
            .from('table_sessions')
            .update({'status': 'CLOSED', 'closed_at': nowIso})
            .eq('id', sessionId),
      );
    }

    await Future.wait(writes);
    _analyticsCache.clear();
    _analyticsCacheTime.clear();
    unawaited(refreshActiveCaches());
  }

  Future<void> forceCancelSessionOrOrders({
    required String? sessionId,
    required List activeOrders,
  }) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final safeOrders = _toMapList(activeOrders);
    final List<int> orderIds = [];
    for (final o in safeOrders) {
      final oid = int.tryParse((o['id'] ?? '').toString());
      if (oid != null) orderIds.add(oid);
    }

    _evictSessionFromLocalCache(sessionId: sessionId, orderIds: orderIds);

    final List<Future<dynamic>> writes = [];
    if (orderIds.isNotEmpty) {
      writes.add(
        client
            .from('orders')
            .update({'status': 'CANCELLED'})
            .inFilter('id', orderIds),
      );
    }
    if (sessionId != null && sessionId.isNotEmpty) {
      writes.add(
        client
            .from('table_sessions')
            .update({'status': 'CLOSED', 'closed_at': nowIso})
            .eq('id', sessionId),
      );
    }

    if (writes.isNotEmpty) {
      await Future.wait(writes);
    }
    unawaited(refreshActiveCaches());
  }

  Future<void> reopenSettledOrder(Map historyOrder) async {
    final dynamic historyId = historyOrder['id'];
    String sessionId = (historyOrder['session_id'] ?? '').toString().trim();
    final String orderType = (historyOrder['order_type'] ?? 'Order').toString();
    final List itemsDetail =
        List.from((historyOrder['items_detail'] as List?) ?? []);
    final int totalAmount =
        int.tryParse((historyOrder['total_amount'] ?? '0').toString()) ?? 0;

    int? physicalTableId;
    final lowerType = orderType.trim().toLowerCase();
    if (!lowerType.startsWith('takeaway') && !lowerType.startsWith('parcel')) {
      try {
        final baseLabel = lowerType
            .replaceAll(RegExp(r'\s*\([^)]*\)$'), '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        final allTables = await client.from('tables').select('id, table_name');
        for (final t in (allTables as List)) {
          final tNorm = (t['table_name'] ?? '')
              .toString()
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim()
              .toLowerCase();
          if (tNorm == baseLabel) {
            physicalTableId = int.tryParse((t['id'] ?? '').toString());
            break;
          }
        }
      } catch (_) {}
    }

    if (sessionId.isNotEmpty) {
      final existingSess = await client
          .from('table_sessions')
          .select('id')
          .eq('id', sessionId)
          .maybeSingle();
      if (existingSess != null) {
        final Map<String, dynamic> sessUpdate = {'status': 'OPEN'};
        if (physicalTableId != null) {
          sessUpdate['physical_table_id'] = physicalTableId;
        }
        await client
            .from('table_sessions')
            .update(sessUpdate)
            .eq('id', sessionId);
      } else {
        sessionId = '';
      }
    }

    if (sessionId.isEmpty) {
      final Map<String, dynamic> newSess = {
        'session_label': orderType,
        'status': 'OPEN',
        'opened_by': 'Admin Reopen',
        'opened_at': DateTime.now().toUtc().toIso8601String(),
      };
      if (physicalTableId != null) {
        newSess['physical_table_id'] = physicalTableId;
      }
      final created = await client
          .from('table_sessions')
          .insert(newSess)
          .select('id')
          .single();
      sessionId = created['id'].toString();
    }

    final existingOrders = await client
        .from('orders')
        .select('id')
        .eq('session_id', sessionId)
        .eq('status', 'COMPLETED');

    if ((existingOrders as List).isNotEmpty) {
      await client
          .from('orders')
          .update({
            'status': 'READY',
            'is_paid': false,
            'paid_amount': 0,
            'payment_mode': '',
          })
          .eq('session_id', sessionId)
          .eq('status', 'COMPLETED');
    } else {
      await client.from('orders').insert({
        'session_id': sessionId,
        'order_type': orderType,
        'items_detail': itemsDetail,
        'total_amount': totalAmount,
        'status': 'READY',
        'is_paid': false,
        'paid_amount': 0,
        'payment_mode': '',
      });
    }

    if (historyId != null) {
      await client.from('order_history').delete().eq('id', historyId);
    }
  }

  // ==========================================
  // 5. INVENTORY & EXPENSES
  // ==========================================

  Future addInventoryItem(
    String itemName,
    double quantity,
    String unit,
  ) async {
    await client.from('inventory').insert({
      'item_name': itemName,
      'quantity': quantity,
      'unit': unit,
    });
  }

  Future addExpense({
    required String title,
    required int amount,
    String category = 'General',
    String merchantName = '',
    String addedBy = 'Counter',
  }) async {
    await client.from('expenses').insert({
      'title': title,
      'amount': amount,
      'category': category,
      'merchant_name': merchantName,
      'added_by': addedBy,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
    _analyticsCache.clear();
    _analyticsCacheTime.clear();
  }
  Future<void> updateExpense({
    required dynamic id,
    required String title,
    required int amount,
    String category = 'General',
    String merchantName = '',
  }) async {
    await client.from('expenses').update({
      'title': title,
      'amount': amount,
      'category': category,
      'merchant_name': merchantName,
    }).eq('id', id);
    _analyticsCache.clear();
    _analyticsCacheTime.clear();
  }

  Future<void> deleteExpense(dynamic id) async {
    await client.from('expenses').delete().eq('id', id);
    _analyticsCache.clear();
    _analyticsCacheTime.clear();
  }


  // ==========================================
  // 6. ANALYTICS (SALES & EXPENSES)
  // ==========================================

  Future fetchAnalytics({
    required DateTime startDate,
    required DateTime endDate,
    bool forceRefresh = false,
  }) async {
    final key = _analyticsKey(startDate, endDate);
    if (!forceRefresh && _analyticsCache.containsKey(key)) {
      final ts = _analyticsCacheTime[key];
      if (ts != null && DateTime.now().difference(ts).inSeconds < 20) {
        return Map<String, dynamic>.from(_analyticsCache[key]!);
      }
    }

    final startIso = startDate.toUtc().toIso8601String();
    final endIso = endDate.toUtc().toIso8601String();

    try {
      final results = await Future.wait([
        client
            .from('order_history')
            .select()
            .gte('created_at', startIso)
            .lte('created_at', endIso)
            .order('created_at', ascending: false),
        client
            .from('expenses')
            .select()
            .gte('created_at', startIso)
            .lte('created_at', endIso)
            .order('created_at', ascending: false),
      ]);

      final payload = <String, dynamic>{
        'history': _toMapList(results[0]),
        'expenses': _toMapList(results[1]),
      };
      _analyticsCache[key] = payload;
      _analyticsCacheTime[key] = DateTime.now();
      return Map<String, dynamic>.from(payload);
    } catch (e) {
      debugPrint('fetchAnalytics error: $e');
      if (_analyticsCache.containsKey(key)) {
        return Map<String, dynamic>.from(_analyticsCache[key]!);
      }
      return {
        'history': [],
        'expenses': [],
      };
    }
  }

  // ==========================================
  // 7. COUNTER POS COMPATIBILITY METHODS
  // ==========================================

  Stream<List<Map<String, dynamic>>> streamAllOrdersForSession(String sessionId) {
    return streamActiveOrders().map((rows) {
      final matched = rows
          .where((o) => o['session_id']?.toString() == sessionId)
          .toList();
      matched.sort((a, b) =>
          (a['created_at'] ?? '').toString().compareTo((b['created_at'] ?? '').toString()));
      return matched;
    });
  }

  Future<String?> transferTable(String currentTable, String newTableName) async {
    String norm(String s) =>
        s.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();
    String baseName(String s) =>
        norm(s.replaceAll(RegExp(r'\s*\([^)]*\)$'), ''));

    int? newPhysicalTableId;
    int? oldPhysicalTableId;
    try {
      final allTables = await client.from('tables').select('id, table_name');
      final targetBase = baseName(newTableName);
      final currentBase = baseName(currentTable);
      for (final t in allTables) {
        final tBase = baseName((t['table_name'] ?? '').toString());
        final tid = int.tryParse((t['id'] ?? '').toString());
        if (tid != null && tBase == targetBase) {
          newPhysicalTableId = tid;
        }
        if (tid != null && tBase == currentBase) {
          oldPhysicalTableId = tid;
        }
      }
    } catch (_) {}

    final openSessions = await client
        .from('table_sessions')
        .select()
        .eq('status', 'OPEN');

    final targetNorm = norm(newTableName);
    final currentNorm = norm(currentTable);
    final isCurrentSplit = currentTable.contains('(');
    final isTargetSplit = newTableName.contains('(');

    final existingTargetSessions = openSessions.where((s) {
      final lbl = norm((s['session_label'] ?? '').toString());
      if (lbl == currentNorm) return false;
      if (lbl == targetNorm) return true;
      if (!isTargetSplit && newPhysicalTableId != null) {
        final pid = int.tryParse((s['physical_table_id'] ?? '').toString());
        final isSessionSplit =
            (s['session_label'] ?? '').toString().contains('(');
        if (pid == newPhysicalTableId && !isSessionSplit) return true;
      }
      return false;
    }).toList();

    final matchingSessions = openSessions.where((s) {
      final lbl = norm((s['session_label'] ?? '').toString());
      if (lbl == currentNorm) return true;
      if (!isCurrentSplit && oldPhysicalTableId != null) {
        final pid = int.tryParse((s['physical_table_id'] ?? '').toString());
        final isSessionSplit =
            (s['session_label'] ?? '').toString().contains('(');
        if (pid == oldPhysicalTableId && !isSessionSplit) return true;
      }
      return false;
    }).toList();

    String? activeSessionId;

    if (existingTargetSessions.isNotEmpty) {
      final targetSession = existingTargetSessions.first;
      final targetSid = targetSession['id'].toString();
      activeSessionId = targetSid;

      if (newPhysicalTableId != null &&
          targetSession['physical_table_id'] != newPhysicalTableId) {
        await client
            .from('table_sessions')
            .update({'physical_table_id': newPhysicalTableId})
            .eq('id', targetSid);
      }

      for (final s in matchingSessions) {
        final sid = s['id']?.toString();
        if (sid == null || sid.isEmpty || sid == targetSid) continue;

        await client
            .from('orders')
            .update({
              'session_id': targetSid,
              'order_type': newTableName,
            })
            .eq('session_id', sid)
            .neq('status', 'COMPLETED')
            .neq('status', 'CANCELLED');

        await client
            .from('table_sessions')
            .update({'status': 'CLOSED'})
            .eq('id', sid);
      }
    } else {
      final Map<String, dynamic> sessionUpdate = {
        'session_label': newTableName,
      };
      if (newPhysicalTableId != null) {
        sessionUpdate['physical_table_id'] = newPhysicalTableId;
      }

      if (matchingSessions.isNotEmpty) {
        for (final s in matchingSessions) {
          final sid = s['id']?.toString();
          if (sid == null || sid.isEmpty) continue;
          activeSessionId ??= sid;

          await client
              .from('table_sessions')
              .update(sessionUpdate)
              .eq('id', sid);

          await client
              .from('orders')
              .update({'order_type': newTableName})
              .eq('session_id', sid)
              .neq('status', 'COMPLETED')
              .neq('status', 'CANCELLED');
        }
      } else {
        final updatedRows = await client
            .from('table_sessions')
            .update(sessionUpdate)
            .eq('session_label', currentTable)
            .eq('status', 'OPEN')
            .select('id');
        if ((updatedRows as List).isNotEmpty) {
          activeSessionId = updatedRows.first['id']?.toString();
        }
      }
    }

    await client
        .from('orders')
        .update({'order_type': newTableName})
        .eq('order_type', currentTable)
        .neq('status', 'COMPLETED')
        .neq('status', 'CANCELLED');

    return activeSessionId;
  }

  // ==========================================
  // 8. UNIVERSAL QR ORDERING (COUNTER QUEUE)
  // ==========================================

  Stream<List<Map<String, dynamic>>> streamPendingQrOrders() {
    return client
        .from('qr_orders')
        .stream(primaryKey: ['id'])
        .eq('status', 'PENDING')
        .order('created_at', ascending: true)
        .map((rows) => rows.map((e) => Map<String, dynamic>.from(e)).toList());
  }

  Future<int> acceptQrOrder({
    required Map<String, dynamic> qrOrder,
    required String staffName,
    int? overridePhysicalTableId,
    String? overrideTableName,
    bool isTakeawayOverride = false,
  }) async {
    final String custName = (qrOrder['customer_name'] ?? '').toString().trim();
    final String qrSourceLabel = custName.isNotEmpty
        ? '$custName (Table QR)'
        : 'By Customer (Table QR)';
    final String custPhone = (qrOrder['customer_phone'] ?? '').toString().trim();
    final String custNote = (qrOrder['customer_note'] ?? '').toString().trim();
    final String rawTableName = (overrideTableName ?? qrOrder['table_name'] ?? 'Takeaway').toString().trim();

    final bool isTakeaway = isTakeawayOverride ||
        (overridePhysicalTableId == null &&
            qrOrder['physical_table_id'] == null &&
            rawTableName.toLowerCase().startsWith('takeaway'));

    String sessionId = '';
    String orderType = rawTableName;

    if (isTakeaway) {
      final infoParts = <String>[
        if (custName.isNotEmpty) custName,
        if (custPhone.isNotEmpty) custPhone,
      ];
      final session = await createTakeawaySession(
        customerInfo: infoParts.isEmpty ? 'QR Takeaway' : infoParts.join(' • '),
        openedBy: qrSourceLabel,
      );
      sessionId = session['id'].toString();
      orderType = (session['session_label'] ?? 'Takeaway').toString();
    } else {
      int? tableId = overridePhysicalTableId ??
          int.tryParse((qrOrder['physical_table_id'] ?? '').toString());

      if (tableId == null || tableId <= 0) {
        final allTables = await client.from('tables').select('id, table_name');
        final targetNorm = rawTableName.toLowerCase();
        for (final t in (allTables as List)) {
          final tName = (t['table_name'] ?? '').toString().trim().toLowerCase();
          if (tName == targetNorm) {
            tableId = int.tryParse((t['id'] ?? '').toString());
            break;
          }
        }
      }

      if (tableId == null || tableId <= 0) {
        throw Exception('Valid table select karein ya Takeaway choose karein.');
      }

      final session = await createTableSession(
        physicalTableId: tableId,
        openedBy: qrSourceLabel,
      );
      sessionId = session['id'].toString();
      orderType = (session['session_label'] ?? rawTableName).toString();
    }

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final rawItems = List<dynamic>.from((qrOrder['items_detail'] as List?) ?? const []);
    int computedTotal = 0;
    final List<Map<String, dynamic>> formattedItems = [];

    for (int i = 0; i < rawItems.length; i++) {
      final item = Map<String, dynamic>.from(rawItems[i] as Map);
      final int qty = int.tryParse((item['qty'] ?? '1').toString()) ?? 1;
      final int price = int.tryParse((item['price'] ?? '0').toString()) ?? 0;
      if (qty <= 0) continue;
      computedTotal += qty * price;

      final String kitchenName = (item['kitchen_name'] ?? 'General').toString().trim();
      final bool isCounterItem = kitchenName == 'Counter';
      final String baseNote = (item['note'] ?? '').toString().trim();
      final List<String> noteParts = [
        if (baseNote.isNotEmpty) baseNote,
        if (i == 0 && custNote.isNotEmpty) 'Note: $custNote',
      ];

      formattedItems.add({
        'uid': '${(DateTime.now().millisecondsSinceEpoch % 89000) + 10000 + i}',
        'added_at': nowIso,
        'item_name': (item['item_name'] ?? 'Item').toString(),
        'price': price,
        'qty': qty,
        'kitchen_name': kitchenName.isEmpty ? 'General' : kitchenName,
        'status': isCounterItem ? 'READY' : 'PENDING',
        'is_parcel': isTakeaway || (item['is_parcel'] == true),
        'src_device': 'QR_MENU',
        'note': noteParts.join(' • '),
      });
    }

    if (formattedItems.isEmpty) {
      throw Exception('QR order mein koi valid item nahi mila.');
    }

    final int kotId = await createKOT(
      sessionId: sessionId,
      orderType: orderType,
      items: formattedItems,
      totalAmount: computedTotal,
      staffName: qrSourceLabel,
      createdBy: qrSourceLabel,
      isFromCounter: false,
    );

    await client.from('qr_orders').update({
      'status': 'ACCEPTED',
      'pos_order_id': kotId,
      'pos_session_id': sessionId,
      'table_name': orderType,
      'order_type': orderType,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', qrOrder['id']);

    return kotId;
  }

  Future<void> rejectQrOrder({
    required dynamic qrOrderId,
    String reason = '',
  }) async {
    final updated = await client
        .from('qr_orders')
        .update({
          'status': 'REJECTED',
          'reject_reason': reason.trim(),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', qrOrderId)
        .select('id, status');

    if ((updated as List).isEmpty) {
      throw Exception('DB update blocked! Supabase mein qr_orders UPDATE policy run karein.');
    }
  }

  Future createTakeawaySession({
    String customerInfo = '',
    String openedBy = 'Counter',
  }) async {
    final nowUtc = DateTime.now().toUtc();
    final nowIst = nowUtc.add(const Duration(hours: 5, minutes: 30));
    final startOfTodayUtc = DateTime.utc(
      nowIst.year,
      nowIst.month,
      nowIst.day,
    ).subtract(const Duration(hours: 5, minutes: 30));

    final todayTakeaways = await client
        .from('table_sessions')
        .select('session_label')
        .ilike('session_label', 'Takeaway%')
        .gte('opened_at', startOfTodayUtc.toIso8601String());

    int maxNum = 0;
    final numRegex = RegExp(r'#(\d+)');
    for (final row in (todayTakeaways as List)) {
      final lbl = (row['session_label'] ?? '').toString();
      final match = numRegex.firstMatch(lbl);
      if (match != null) {
        final parsed = int.tryParse(match.group(1) ?? '') ?? 0;
        if (parsed > maxNum) maxNum = parsed;
      }
    }

    final int nextNum = maxNum + 1;
    final String label = customerInfo.trim().isEmpty
        ? 'Takeaway #$nextNum'
        : 'Takeaway #$nextNum (${customerInfo.trim()})';

    final inserted = await client
        .from('table_sessions')
        .insert({
          'session_label': label,
          'status': 'OPEN',
          'opened_by': openedBy,
          'opened_at': nowUtc.toIso8601String(),
        })
        .select()
        .single();

    return Map.from(inserted);
  }

  Future addCustomer(String name, String phone) async {
    try {
      await client.from('customers').insert({
        'name': name,
        'phone': phone,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('addCustomer error: $e');
    }
  }

  Future updateOrderItemQuantity(
    int orderId,
    List items,
    int idx,
    int newQty,
  ) {
    final baseRow = _findOrderRow(orderId);
    final List sourceItems =
        (baseRow != null &&
                baseRow['items_detail'] is List &&
                (baseRow['items_detail'] as List).length > idx)
            ? (baseRow['items_detail'] as List)
            : items;
    final updated = _toMapList(sourceItems);
    if (idx < 0 || idx >= updated.length) return Future<void>.value();

    if (newQty <= 0) {
      updated[idx]['status'] = 'CANCELLED';
    } else {
      updated[idx]['qty'] = newQty;
    }

    int total = 0;
    bool allCancelled = true;
    for (final i in updated) {
      if (i['status'] != 'CANCELLED') {
        allCancelled = false;
        total += (int.tryParse(i['price'].toString()) ?? 0) *
            (int.tryParse(i['qty'].toString()) ?? 0);
      }
    }

    final int myVersion = (_pendingOrderVersions[orderId] ?? 0) + 1;
    _pendingOrderVersions[orderId] = myVersion;
    if (baseRow != null) {
      final nextRow = Map<String, dynamic>.from(baseRow);
      nextRow['items_detail'] = updated;
      nextRow['total_amount'] = total;
      if (allCancelled) nextRow['status'] = 'CANCELLED';
      if (allCancelled) {
        _evictedOrderIds.add(orderId);
        _pendingOrderPatches.remove(orderId);
      } else {
        _pendingOrderPatches[orderId] = nextRow;
      }
      _activeOrdersHub.reemit();
    }

    final prev = _orderWriteQueue[orderId] ?? Future<void>.value();
    final next = prev.then<void>((_) {}, onError: (_) {}).then<void>((_) async {
      try {
        final updateData = <String, dynamic>{
          'items_detail': updated,
          'total_amount': total,
        };
        if (allCancelled) updateData['status'] = 'CANCELLED';
        await client.from('orders').update(updateData).eq('id', orderId);
        Future.delayed(const Duration(milliseconds: 1200), () {
          if (_pendingOrderVersions[orderId] == myVersion) {
            _pendingOrderPatches.remove(orderId);
            _evictedOrderIds.remove(orderId);
            _activeOrdersHub.reemit();
          }
        });
      } catch (e) {
        if (_pendingOrderVersions[orderId] == myVersion) {
          _pendingOrderPatches.remove(orderId);
          _evictedOrderIds.remove(orderId);
          _activeOrdersHub.reemit();
        }
        rethrow;
      }
    });
    _orderWriteQueue[orderId] = next;
    return next;
  }

  Future cancelOrderItem(
    int orderId,
    List items,
    int idx, [
    int? updatedTotal,
  ]) async {
    await updateOrderItemQuantity(orderId, items, idx, 0);
  }

  bool _isValidPaymentMode(dynamic raw) {
    final m = (raw ?? '').toString().trim().toLowerCase();
    return m.isNotEmpty &&
        m != 'none' &&
        m != 'null' &&
        m != 'unpaid' &&
        m != 'pending';
  }

  Future finalizeAndSaveOrder({
    required String sessionId,
    String? overridePaymentMode,
  }) async {
    final rows = await client
        .from('orders')
        .select()
        .eq('session_id', sessionId)
        .neq('status', 'COMPLETED')
        .neq('status', 'CANCELLED');

    final activeOrders = _toMapList(rows);

    if (activeOrders.isEmpty) {
      await closeTableSession(sessionId);
      return;
    }

    int grandTotal = 0;
    String? paidOrderMode;
    String? fallbackValidMode;
    final String orderType =
        activeOrders.first['order_type']?.toString() ?? 'Table';

    for (final o in activeOrders) {
      final rawItems = (o['items_detail'] as List? ?? []);
      for (final raw in rawItems) {
        final it = Map.from(raw as Map);
        if (it['status'] != 'CANCELLED') {
          final p = int.tryParse(it['price'].toString()) ?? 0;
          final q = int.tryParse(it['qty'].toString()) ?? 0;
          grandTotal += p * q;
        }
      }
      final rawMode = (o['payment_mode'] ?? '').toString().trim();
      if (_isValidPaymentMode(rawMode)) {
        fallbackValidMode = rawMode;
        final int paidAmt =
            int.tryParse((o['paid_amount'] ?? '0').toString()) ?? 0;
        if (o['is_paid'] == true || paidAmt > 0) {
          paidOrderMode = rawMode;
        }
      }
    }

    final String paymentMode = _isValidPaymentMode(overridePaymentMode)
        ? overridePaymentMode!.trim()
        : (paidOrderMode ?? fallbackValidMode ?? 'Cash');

    await settleOrderSession(
      sessionId: sessionId,
      orderType: orderType,
      activeOrders: activeOrders,
      totalAmount: grandTotal,
      paymentMode: paymentMode,
      settledBy: 'Counter',
    );
    final settledIds = activeOrders
        .map((o) => int.tryParse((o['id'] ?? '').toString()))
        .whereType<int>()
        .toList();
    _evictSessionFromLocalCache(sessionId: sessionId, orderIds: settledIds);
    unawaited(refreshActiveCaches());
  }
}

class _CachedStreamHub<T> {
  final Stream<T> Function() _factory;
  T Function(T)? transform;
  StreamSubscription<T>? _sub;
  final StreamController<T> _controller = StreamController<T>.broadcast();
  T? _rawLatest;
  T? latest;
  bool _started = false;

  _CachedStreamHub(this._factory);

  T _apply(T data) => transform != null ? transform!(data) : data;

  void _ensureStarted() {
    if (_started) return;
    _started = true;
    _connect();
  }

  void reemit() {
    final raw = _rawLatest;
    if (raw == null) return;
    final out = _apply(raw);
    latest = out;
    if (!_controller.isClosed) {
      _controller.add(out);
    }
  }

  void pushLocal(T data) {
    _rawLatest = data;
    final out = _apply(data);
    latest = out;
    if (!_controller.isClosed) {
      _controller.add(out);
    }
  }

  void _connect() {
    _sub?.cancel();
    _sub = _factory().listen(
      (data) {
        _rawLatest = data;
        final out = _apply(data);
        latest = out;
        if (!_controller.isClosed) {
          _controller.add(out);
        }
      },
      onError: (Object err, StackTrace st) {
        debugPrint('Realtime stream error, reconnecting: $err');
        Future.delayed(const Duration(seconds: 2), () {
          if (_started && !_controller.isClosed) {
            _connect();
          }
        });
      },
      onDone: () {
        debugPrint('Realtime stream closed, reconnecting...');
        Future.delayed(const Duration(seconds: 2), () {
          if (_started && !_controller.isClosed) {
            _connect();
          }
        });
      },
    );
  }

  Stream<T> get stream {
    _ensureStarted();
    return _ReplayBroadcastStream<T>(this);
  }
}

class _ReplayBroadcastStream<T> extends Stream<T> {
  final _CachedStreamHub<T> _hub;
  _ReplayBroadcastStream(this._hub);

  @override
  bool get isBroadcast => true;

  @override
  Stream<T> asBroadcastStream({
    void Function(StreamSubscription<T> subscription)? onListen,
    void Function(StreamSubscription<T> subscription)? onCancel,
  }) {
    if (onListen == null && onCancel == null) return this;
    return super.asBroadcastStream(onListen: onListen, onCancel: onCancel);
  }

  @override
  StreamSubscription<T> listen(
    void Function(T event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    final sc = StreamController<T>();
    final cached = _hub.latest;
    if (cached != null) {
      sc.add(cached);
    }
    final sub = _hub._controller.stream.listen(
      (e) {
        if (!sc.isClosed) sc.add(e);
      },
      onError: (Object err, StackTrace st) {
        if (!sc.isClosed) sc.addError(err, st);
      },
    );
    sc.onCancel = () => sub.cancel();
    return sc.stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}
