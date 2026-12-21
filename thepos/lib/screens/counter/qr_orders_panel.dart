import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/database_service.dart';
import '../shared/qr_poster_dialog.dart';

typedef JsonMap = Map<String, dynamic>;
typedef JsonList = List<JsonMap>;

class QrOrdersLiveStrip extends StatefulWidget {
  final String staffName;
  final String shopName;
  final VoidCallback? onPlayAlert;

  const QrOrdersLiveStrip({
    super.key,
    required this.staffName,
    required this.shopName,
    this.onPlayAlert,
  });

  @override
  State<QrOrdersLiveStrip> createState() => _QrOrdersLiveStripState();
}

class _QrOrdersLiveStripState extends State<QrOrdersLiveStrip> {
  final CDSEngine _cds = CDSEngine.instance;
  final ValueNotifier<JsonList> _pendingOrders = ValueNotifier<JsonList>(const []);
  final ValueNotifier<bool> _popupCompact = ValueNotifier<bool>(false);
  final Set<String> _locallyRemovedIds = {};
  final Set<String> _knownOrderIds = {};

  OverlayEntry? _floatingEntry;
  StreamSubscription<JsonList>? _streamSub;
  Timer? _pollTimer;
  String? _loadError;
  bool _seeded = false;

  @override
  void initState() {
    super.initState();
    _fetchPendingNow();
    _streamSub = _cds.streamPendingQrOrders().listen(
      (rows) => _applyIncomingRows(rows),
      onError: (e) {
        if (mounted) setState(() => _loadError = e.toString());
      },
    );
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) => _fetchPendingNow());
  }

  @override
  void dispose() {
    _removeFloatingPopup();
    _pollTimer?.cancel();
    _streamSub?.cancel();
    _pendingOrders.dispose();
    _popupCompact.dispose();
    super.dispose();
  }

  void _removeFloatingPopup() {
    _floatingEntry?.remove();
    _floatingEntry = null;
  }

  void _showFloatingPopup({bool forceExpand = false, bool respectActiveDialog = false}) {
    if (!mounted) return;
    if (_pendingOrders.value.isEmpty) {
      _removeFloatingPopup();
      return;
    }

    // Agar billing / payment ya koi aur modal dialog khula hai, toh compact mode rakhein
    final bool hasModalAbove = ModalRoute.of(context)?.isCurrent == false;
    if (forceExpand) {
      _popupCompact.value = false;
    } else if (respectActiveDialog && hasModalAbove) {
      _popupCompact.value = true;
    }

    if (_floatingEntry != null) {
      _floatingEntry!.markNeedsBuild();
      return;
    }

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    _floatingEntry = OverlayEntry(
      builder: (_) => _FloatingQrPopupCard(
        staffName: widget.staffName,
        shopName: widget.shopName,
        pendingNotifier: _pendingOrders,
        compactNotifier: _popupCompact,
        onRemoveImmediately: _removeImmediately,
        onForceRefresh: _fetchPendingNow,
        onHide: _removeFloatingPopup,
      ),
    );
    overlay.insert(_floatingEntry!);
  }

  Future<void> _fetchPendingNow() async {
    try {
      final rows = await _cds.client
          .from('qr_orders')
          .select()
          .eq('status', 'PENDING')
          .order('created_at', ascending: true);
      final list = (rows as List).map((e) => JsonMap.from(e as Map)).toList();
      _applyIncomingRows(list);
    } catch (e) {
      if (mounted && _pendingOrders.value.isEmpty) {
        setState(() => _loadError = e.toString());
      }
    }
  }

  void _applyIncomingRows(JsonList rows) {
    if (!mounted) return;
    if (_loadError != null) setState(() => _loadError = null);

    final filtered = rows
        .where((o) =>
            (o['status'] ?? 'PENDING').toString().toUpperCase() == 'PENDING' &&
            !_locallyRemovedIds.contains((o['id'] ?? '').toString()))
        .toList();

    final serverIds = rows.map((o) => (o['id'] ?? '').toString()).toSet();
    _locallyRemovedIds.removeWhere((id) => !serverIds.contains(id));

    final bool hasNew = _checkNewArrival(filtered);
    _pendingOrders.value = filtered;

    if (filtered.isEmpty) {
      _removeFloatingPopup();
      return;
    }

    if (hasNew) {
      if (widget.onPlayAlert != null) {
        widget.onPlayAlert!();
      } else {
        SystemSound.play(SystemSoundType.alert);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showFloatingPopup(respectActiveDialog: true);
      });
    }
  }

  bool _checkNewArrival(JsonList orders) {
    final currentIds = orders
        .map((o) => (o['id'] ?? '').toString())
        .where((s) => s.isNotEmpty)
        .toSet();
    if (!_seeded) {
      _knownOrderIds.addAll(currentIds);
      _seeded = true;
      return false;
    }

    final newlyArrived = orders
        .where((o) => !_knownOrderIds.contains((o['id'] ?? '').toString()))
        .toList();
    _knownOrderIds
      ..clear()
      ..addAll(currentIds);

    return newlyArrived.isNotEmpty;
  }

  void _removeImmediately(String idKey) {
    _locallyRemovedIds.add(idKey);
    final updated = _pendingOrders.value
        .where((o) => (o['id'] ?? '').toString() != idKey)
        .toList();
    _pendingOrders.value = updated;
    if (updated.isEmpty) {
      _removeFloatingPopup();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<JsonList>(
      valueListenable: _pendingOrders,
      builder: (context, pending, _) {
        if (_loadError != null && pending.isEmpty) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            color: const Color(0xFFF1F5F9),
            child: Row(
              children: [
                const Icon(Icons.qr_code_2_rounded, size: 16, color: Color(0xFF64748B)),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'QR Ordering: Supabase qr_orders table / RLS check karein',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => QrPosterDialog.show(context, shopName: widget.shopName),
                  icon: const Icon(Icons.print_rounded, size: 15),
                  label: const Text('QR Poster', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          );
        }

        if (pending.isEmpty) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(color: Color(0xFF10B981), shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                const Text(
                  'QR Orders Live (0 Pending)',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
                ),
                const Spacer(),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  ),
                  onPressed: () => QrPosterDialog.show(context, shopName: widget.shopName),
                  icon: const Icon(Icons.qr_code_2_rounded, size: 16, color: Color(0xFF3D5A3E)),
                  label: const Text(
                    'Universal QR Poster',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF3D5A3E)),
                  ),
                ),
              ],
            ),
          );
        }

        final uniqueTables = pending
            .map((o) => (o['table_name'] ?? o['order_type'] ?? 'Takeaway').toString().trim())
            .toSet();

        return Material(
          color: const Color(0xFFFEF3C7),
          child: InkWell(
            onTap: () => _showFloatingPopup(forceExpand: true),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFFF59E0B), width: 1.5)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.notifications_active_rounded, color: Color(0xFFB45309), size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${pending.length} New QR Order${pending.length > 1 ? 's' : ''} (${uniqueTables.join(', ')})',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13.5,
                        color: Color(0xFF92400E),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFD97706),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => _showFloatingPopup(forceExpand: true),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('Show Popup', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Universal QR Poster',
                    icon: const Icon(Icons.qr_code_2_rounded, color: Color(0xFF92400E)),
                    onPressed: () => QrPosterDialog.show(context, shopName: widget.shopName),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FloatingQrPopupCard extends StatefulWidget {
  final String staffName;
  final String shopName;
  final ValueNotifier<JsonList> pendingNotifier;
  final ValueNotifier<bool> compactNotifier;
  final void Function(String idKey) onRemoveImmediately;
  final Future<void> Function() onForceRefresh;
  final VoidCallback onHide;

  const _FloatingQrPopupCard({
    required this.staffName,
    required this.shopName,
    required this.pendingNotifier,
    required this.compactNotifier,
    required this.onRemoveImmediately,
    required this.onForceRefresh,
    required this.onHide,
  });

  @override
  State<_FloatingQrPopupCard> createState() => _FloatingQrPopupCardState();
}

class _FloatingQrPopupCardState extends State<_FloatingQrPopupCard> {
  final CDSEngine _cds = CDSEngine.instance;
  JsonList _tables = [];
  final Map<String, String> _selectedTargets = {};
  final Set<String> _busyIds = {};
  final Set<String> _busyGroups = {};
  String? _confirmRejectId;
  String _rejectReason = '';
  String? _inlineStatus;
  bool _inlineIsError = false;
  Timer? _statusTimer;
  Offset? _dragOffset;

  @override
  void initState() {
    super.initState();
    _loadTables();
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    super.dispose();
  }

  void _showInlineFeedback(String message, {bool isError = false}) {
    _statusTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _inlineStatus = message;
      _inlineIsError = isError;
    });
    _statusTimer = Timer(Duration(seconds: isError ? 5 : 3), () {
      if (mounted) setState(() => _inlineStatus = null);
    });
  }

  Future<void> _loadTables() async {
    try {
      final rows = await _cds.client
          .from('tables')
          .select('id, table_name, zone_name')
          .order('id', ascending: true);
      if (mounted) {
        setState(() {
          _tables = (rows as List).map((e) => JsonMap.from(e as Map)).toList();
        });
      }
    } catch (_) {}
  }

  String _initialTargetKey(JsonMap ord) {
    final pid = ord['physical_table_id'];
    if (pid != null && _tables.any((t) => t['id'].toString() == pid.toString())) {
      return 'T:$pid';
    }
    final tName = (ord['table_name'] ?? '').toString().trim().toLowerCase();
    if (tName.startsWith('takeaway')) return 'TAKEAWAY';
    for (final t in _tables) {
      if ((t['table_name'] ?? '').toString().trim().toLowerCase() == tName) {
        return 'T:${t['id']}';
      }
    }
    return 'TAKEAWAY';
  }

  String _groupLabelFor(JsonMap ord) {
    final raw = (ord['table_name'] ?? ord['order_type'] ?? 'Takeaway').toString().trim();
    return raw.isEmpty ? 'Takeaway' : raw;
  }

  String _formatTime(dynamic raw) {
    final dt = DateTime.tryParse((raw ?? '').toString())?.toLocal();
    if (dt == null) return '';
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final ap = dt.hour >= 12 ? 'PM' : 'AM';
    return '$h:$m $ap';
  }

  Future<void> _handleAccept(JsonMap ord) async {
    final idKey = ord['id'].toString();
    setState(() {
      _busyIds.add(idKey);
      if (_confirmRejectId == idKey) _confirmRejectId = null;
    });
    try {
      final target = _selectedTargets[idKey] ?? _initialTargetKey(ord);
      int? tableId;
      String? tableName;
      bool isTakeaway = target == 'TAKEAWAY';

      if (!isTakeaway && target.startsWith('T:')) {
        tableId = int.tryParse(target.substring(2));
        final match = _tables.where((t) => t['id'].toString() == tableId.toString()).toList();
        if (match.isNotEmpty) {
          tableName = match.first['table_name'].toString();
        }
      }

      final kotId = await _cds.acceptQrOrder(
        qrOrder: ord,
        staffName: widget.staffName,
        overridePhysicalTableId: tableId,
        overrideTableName: tableName,
        isTakeawayOverride: isTakeaway,
      );

      widget.onRemoveImmediately(idKey);
      unawaited(widget.onForceRefresh());
      _showInlineFeedback('QR #${ord['id']} Accepted → KOT #$kotId');
    } catch (e) {
      _showInlineFeedback('Accept failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busyIds.remove(idKey));
    }
  }

  Future<void> _handleAcceptTableGroup(String groupLabel, JsonList groupOrders) async {
    setState(() {
      _busyGroups.add(groupLabel);
      _confirmRejectId = null;
    });
    int acceptedCount = 0;
    try {
      for (final ord in groupOrders) {
        final idKey = ord['id'].toString();
        final target = _selectedTargets[idKey] ?? _initialTargetKey(ord);
        int? tableId;
        String? tableName;
        bool isTakeaway = target == 'TAKEAWAY';

        if (!isTakeaway && target.startsWith('T:')) {
          tableId = int.tryParse(target.substring(2));
          final match = _tables.where((t) => t['id'].toString() == tableId.toString()).toList();
          if (match.isNotEmpty) {
            tableName = match.first['table_name'].toString();
          }
        }

        await _cds.acceptQrOrder(
          qrOrder: ord,
          staffName: widget.staffName,
          overridePhysicalTableId: tableId,
          overrideTableName: tableName,
          isTakeawayOverride: isTakeaway,
        );
        widget.onRemoveImmediately(idKey);
        acceptedCount++;
      }

      unawaited(widget.onForceRefresh());
      if (acceptedCount > 0) {
        _showInlineFeedback('$groupLabel: $acceptedCount order${acceptedCount > 1 ? 's' : ''} → Kitchen');
      }
    } catch (e) {
      _showInlineFeedback('$groupLabel accept error: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busyGroups.remove(groupLabel));
    }
  }

  Future<void> _confirmReject(JsonMap ord) async {
    final idKey = ord['id'].toString();
    setState(() {
      _busyIds.add(idKey);
      _confirmRejectId = null;
    });
    try {
      await _cds.rejectQrOrder(qrOrderId: ord['id'], reason: _rejectReason);
      _rejectReason = '';
      widget.onRemoveImmediately(idKey);
      unawaited(widget.onForceRefresh());
      _showInlineFeedback('QR #${ord['id']} Rejected');
    } catch (e) {
      _showInlineFeedback('Reject failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busyIds.remove(idKey));
    }
  }

  Widget _buildCompactCard(JsonList orders) {
    final latest = orders.first;
    final idKey = latest['id'].toString();
    final busy = _busyIds.contains(idKey);
    final tableName = _groupLabelFor(latest);
    final total = latest['total_amount'] ?? 0;
    final items = List<dynamic>.from((latest['items_detail'] as List?) ?? const []);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$tableName • ₹$total (${items.length} item${items.length == 1 ? '' : 's'})',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13.5,
                        color: Color(0xFF1E293B),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (orders.length > 1)
                      Text(
                        '+${orders.length - 1} more pending QR order${orders.length > 2 ? 's' : ''}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFB45309),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Reject',
                onPressed: busy
                    ? null
                    : () {
                        widget.compactNotifier.value = false;
                        setState(() {
                          _confirmRejectId = idKey;
                          _rejectReason = '';
                        });
                      },
                icon: const Icon(Icons.close_rounded, color: Color(0xFFEF4444), size: 20),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF05CD99),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: busy ? null : () => _handleAccept(latest),
                child: Text(busy ? '...' : 'Accept', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildExpandedBody(JsonList orders) {
    final Map<String, JsonList> grouped = {};
    for (final o in orders) {
      final key = _groupLabelFor(o);
      grouped.putIfAbsent(key, () => []).add(o);
    }
    final groupKeys = grouped.keys.toList()..sort();

    final dropdownItems = <DropdownMenuItem<String>>[
      const DropdownMenuItem(value: 'TAKEAWAY', child: Text('Takeaway / Parcel')),
      ..._tables.map(
        (t) => DropdownMenuItem(
          value: 'T:${t['id']}',
          child: Text('${t['table_name']}'),
        ),
      ),
    ];

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 430),
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.all(10),
        itemCount: groupKeys.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, gIdx) {
          final groupLabel = groupKeys[gIdx];
          final groupOrders = grouped[groupLabel]!;
          final groupBusy = _busyGroups.contains(groupLabel);
          final int groupTotal = groupOrders.fold(
            0,
            (sum, o) => sum + (int.tryParse((o['total_amount'] ?? '0').toString()) ?? 0),
          );

          return Container(
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFF59E0B), width: 1.3),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: const BoxDecoration(
                    color: Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.vertical(top: Radius.circular(11)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.table_restaurant_rounded, size: 16, color: Color(0xFF92400E)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '$groupLabel • ₹$groupTotal',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                            color: Color(0xFF92400E),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (groupOrders.length > 1)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF059669),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: groupBusy
                              ? null
                              : () => _handleAcceptTableGroup(groupLabel, groupOrders),
                          icon: const Icon(Icons.done_all_rounded, size: 14),
                          label: Text(
                            groupBusy ? '...' : 'Accept All (${groupOrders.length})',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    children: groupOrders.map((ord) {
                      final idKey = ord['id'].toString();
                      final busy = groupBusy || _busyIds.contains(idKey);
                      final isConfirmingReject = _confirmRejectId == idKey;
                      final items = List<dynamic>.from((ord['items_detail'] as List?) ?? const []);
                      final custName = (ord['customer_name'] ?? '').toString().trim();
                      final custPhone = (ord['customer_phone'] ?? '').toString().trim();
                      final custNote = (ord['customer_note'] ?? '').toString().trim();
                      final total = ord['total_amount'] ?? 0;
                      final sourceBadge = custName.isNotEmpty
                          ? '$custName (Table QR)'
                          : 'By Customer (Table QR)';
                      final currentTarget = _selectedTargets[idKey] ?? _initialTargetKey(ord);
                      final safeValue = dropdownItems.any((d) => d.value == currentTarget)
                          ? currentTarget
                          : 'TAKEAWAY';

                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'QR #${ord['id']} • $sourceBadge',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11.5,
                                      color: Color(0xFF4338CA),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _formatTime(ord['created_at']),
                                  style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '₹$total',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14,
                                    color: Color(0xFF059669),
                                  ),
                                ),
                              ],
                            ),
                            if (_tables.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              SizedBox(
                                height: 34,
                                child: DropdownButtonFormField<String>(
                                  initialValue: safeValue,
                                  isDense: true,
                                  style: const TextStyle(fontSize: 12, color: Color(0xFF1E293B), fontWeight: FontWeight.w700),
                                  decoration: const InputDecoration(
                                    contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    border: OutlineInputBorder(),
                                    filled: true,
                                    fillColor: Color(0xFFF8FAFC),
                                  ),
                                  items: dropdownItems,
                                  onChanged: busy
                                      ? null
                                      : (val) {
                                          if (val != null) {
                                            setState(() => _selectedTargets[idKey] = val);
                                          }
                                        },
                                ),
                              ),
                            ],
                            if (custPhone.isNotEmpty || custNote.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              Text(
                                [
                                  if (custPhone.isNotEmpty) 'Phone: $custPhone',
                                  if (custNote.isNotEmpty) 'Note: $custNote',
                                ].join(' • '),
                                style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569), fontWeight: FontWeight.w600),
                              ),
                            ],
                            const Divider(height: 12),
                            ...items.map((raw) {
                              final it = JsonMap.from(raw as Map);
                              final q = it['qty'] ?? 1;
                              final p = int.tryParse((it['price'] ?? '0').toString()) ?? 0;
                              final note = (it['note'] ?? '').toString().trim();
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 3),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${q}x ', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('${it['item_name']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                                          if (note.isNotEmpty)
                                            Text(note, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      '₹${(int.tryParse(q.toString()) ?? 1) * p}',
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                                    ),
                                  ],
                                ),
                              );
                            }),
                            const SizedBox(height: 8),
                            if (isConfirmingReject) ...[
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF2F2),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFFFCA5A5)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Reject reason (optional):',
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF991B1B)),
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: ['Item unavailable', 'Table empty', 'Duplicate order'].map((r) {
                                        final selected = _rejectReason == r;
                                        return InkWell(
                                          onTap: () => setState(() => _rejectReason = selected ? '' : r),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: selected ? const Color(0xFFDC2626) : Colors.white,
                                              borderRadius: BorderRadius.circular(999),
                                              border: Border.all(color: const Color(0xFFF87171)),
                                            ),
                                            child: Text(
                                              r,
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                                color: selected ? Colors.white : const Color(0xFF991B1B),
                                              ),
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        TextButton(
                                          style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                                          onPressed: busy ? null : () => setState(() => _confirmRejectId = null),
                                          child: const Text('Cancel', style: TextStyle(fontSize: 12)),
                                        ),
                                        const SizedBox(width: 6),
                                        ElevatedButton(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: const Color(0xFFEF4444),
                                            foregroundColor: Colors.white,
                                            visualDensity: VisualDensity.compact,
                                          ),
                                          onPressed: busy ? null : () => _confirmReject(ord),
                                          child: const Text('Confirm Reject', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ] else
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(0xFFEF4444),
                                        side: const BorderSide(color: Color(0xFFEF4444)),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      onPressed: busy
                                          ? null
                                          : () => setState(() {
                                                _confirmRejectId = idKey;
                                                _rejectReason = '';
                                              }),
                                      icon: const Icon(Icons.close_rounded, size: 15),
                                      label: const Text('Reject', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    flex: 2,
                                    child: ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF05CD99),
                                        foregroundColor: Colors.white,
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      onPressed: busy ? null : () => _handleAccept(ord),
                                      icon: const Icon(Icons.check_rounded, size: 16),
                                      label: Text(
                                        busy ? 'Sending...' : 'Accept → Kitchen',
                                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<JsonList>(
      valueListenable: widget.pendingNotifier,
      builder: (context, orders, _) {
        if (orders.isEmpty) return const SizedBox.shrink();

        return ValueListenableBuilder<bool>(
          valueListenable: widget.compactNotifier,
          builder: (context, isCompact, _) {
            final size = MediaQuery.of(context).size;
            final double cardWidth = (isCompact ? 340.0 : 395.0).clamp(280.0, size.width - 16);
            final double defaultLeft = (size.width - cardWidth - 16).clamp(8.0, size.width);
            final double defaultTop = isCompact ? 14.0 : 62.0;

            final double maxLeft = (size.width - cardWidth - 8).clamp(8.0, size.width);
            final double maxTop = (size.height - 130).clamp(8.0, size.height);
            final double left = (_dragOffset?.dx ?? defaultLeft).clamp(8.0, maxLeft);
            final double top = (_dragOffset?.dy ?? defaultTop).clamp(8.0, maxTop);

            return Positioned(
              left: left,
              top: top,
              width: cardWidth,
              child: Material(
                elevation: 14,
                shadowColor: Colors.black.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(16),
                color: Colors.white,
                clipBehavior: Clip.antiAlias,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFF59E0B), width: 2),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Draggable Header Bar (Never steals keyboard focus)
                      GestureDetector(
                        onPanUpdate: (details) {
                          setState(() {
                            final curr = _dragOffset ?? Offset(defaultLeft, defaultTop);
                            _dragOffset = curr + details.delta;
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          color: const Color(0xFFD97706),
                          child: Row(
                            children: [
                              const Icon(Icons.notifications_active_rounded, color: Colors.white, size: 18),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'QR Order${orders.length > 1 ? 's' : ''} (${orders.length}) • Drag',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 13,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                tooltip: isCompact ? 'Expand Popup' : 'Minimize (Billing Mode)',
                                icon: Icon(
                                  isCompact ? Icons.open_in_full_rounded : Icons.minimize_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                                onPressed: () => widget.compactNotifier.value = !isCompact,
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                tooltip: 'Hide to Top Bar',
                                icon: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
                                onPressed: widget.onHide,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_inlineStatus != null)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          color: _inlineIsError ? const Color(0xFFFEE2E2) : const Color(0xFFDCFCE7),
                          child: Text(
                            _inlineStatus!,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: _inlineIsError ? const Color(0xFFB91C1C) : const Color(0xFF166534),
                            ),
                          ),
                        ),
                      if (isCompact) _buildCompactCard(orders) else _buildExpandedBody(orders),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
