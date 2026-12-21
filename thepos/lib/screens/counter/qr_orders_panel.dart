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
  late final Stream<JsonList> _qrStream;
  final ValueNotifier<Set<String>> _handledIds = ValueNotifier<Set<String>>({});
  final Set<String> _knownOrderIds = {};
  bool _seeded = false;

  @override
  void initState() {
    super.initState();
    _qrStream = _cds.streamPendingQrOrders();
  }

  @override
  void dispose() {
    _handledIds.dispose();
    super.dispose();
  }

  void _checkNewAlerts(JsonList orders) {
    final currentIds = orders
        .map((o) => (o['id'] ?? '').toString())
        .where((s) => s.isNotEmpty)
        .toSet();
    if (!_seeded) {
      _knownOrderIds.addAll(currentIds);
      _seeded = true;
      return;
    }

    final newlyArrived = orders
        .where((o) => !_knownOrderIds.contains((o['id'] ?? '').toString()))
        .toList();
    _knownOrderIds
      ..clear()
      ..addAll(currentIds);

    if (newlyArrived.isNotEmpty && mounted) {
      if (widget.onPlayAlert != null) {
        widget.onPlayAlert!();
      } else {
        SystemSound.play(SystemSoundType.alert);
      }
      final latest = newlyArrived.first;
      final tableLabel = (latest['order_type'] ?? latest['table_name'] ?? 'Table').toString();
      final custName = (latest['customer_name'] ?? '').toString().trim();
      final byLabel = custName.isNotEmpty ? '$custName (Table QR)' : 'By Customer (Table QR)';
      final total = latest['total_amount'] ?? 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('New QR Order: $tableLabel • $byLabel • ₹$total'),
            backgroundColor: const Color(0xFFD97706),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );
      });
    }
  }

  void _openQueueDialog() {
    showDialog<void>(
      context: context,
      builder: (_) => _QrOrdersQueueDialog(
        staffName: widget.staffName,
        shopName: widget.shopName,
        qrStream: _qrStream,
        handledIdsNotifier: _handledIds,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Set<String>>(
      valueListenable: _handledIds,
      builder: (context, handled, _) {
        return StreamBuilder<JsonList>(
          stream: _qrStream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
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
                        'QR Ordering: Supabase mein qr_orders table check karein',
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

            final rawPending = snapshot.data ?? const [];
            final pending = rawPending
                .where((o) => !handled.contains((o['id'] ?? '').toString()))
                .toList();

            _checkNewAlerts(pending);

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
                onTap: _openQueueDialog,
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
                        onPressed: _openQueueDialog,
                        icon: const Icon(Icons.fact_check_outlined, size: 16),
                        label: const Text('Review & Accept', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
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
      },
    );
  }
}

class _QrOrdersQueueDialog extends StatefulWidget {
  final String staffName;
  final String shopName;
  final Stream<JsonList> qrStream;
  final ValueNotifier<Set<String>> handledIdsNotifier;

  const _QrOrdersQueueDialog({
    required this.staffName,
    required this.shopName,
    required this.qrStream,
    required this.handledIdsNotifier,
  });

  @override
  State<_QrOrdersQueueDialog> createState() => _QrOrdersQueueDialogState();
}

class _QrOrdersQueueDialogState extends State<_QrOrdersQueueDialog> {
  final CDSEngine _cds = CDSEngine.instance;
  JsonList _tables = [];
  final Map<String, String> _selectedTargets = {};
  final Set<String> _busyIds = {};
  final Set<String> _busyGroups = {};

  @override
  void initState() {
    super.initState();
    _loadTables();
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

  void _markHandled(String idKey) {
    widget.handledIdsNotifier.value = {...widget.handledIdsNotifier.value, idKey};
  }

  Future<void> _handleAccept(JsonMap ord, {int remainingTotal = 0}) async {
    final idKey = ord['id'].toString();
    setState(() => _busyIds.add(idKey));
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

      _markHandled(idKey);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('QR #${ord['id']} Accepted → KOT #$kotId sent to Kitchen!'),
            backgroundColor: const Color(0xFF05CD99),
            behavior: SnackBarBehavior.floating,
          ),
        );
        if (remainingTotal <= 1) {
          Navigator.of(context).pop();
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Accept failed: $e'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(idKey));
    }
  }

  Future<void> _handleAcceptTableGroup(
    String groupLabel,
    JsonList groupOrders,
    int totalPendingCount,
  ) async {
    setState(() => _busyGroups.add(groupLabel));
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
        _markHandled(idKey);
        acceptedCount++;
      }

      if (mounted && acceptedCount > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$groupLabel: $acceptedCount QR order${acceptedCount > 1 ? 's' : ''} sent to Kitchen!'),
            backgroundColor: const Color(0xFF05CD99),
            behavior: SnackBarBehavior.floating,
          ),
        );
        if (acceptedCount >= totalPendingCount) {
          Navigator.of(context).pop();
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$groupLabel accept error: $e'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busyGroups.remove(groupLabel));
    }
  }

  Future<void> _handleReject(JsonMap ord, {int remainingTotal = 0}) async {
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text('Reject QR Order #${ord['id']}?', style: const TextStyle(fontWeight: FontWeight.w900)),
        content: TextField(
          controller: reasonCtrl,
          decoration: const InputDecoration(
            labelText: 'Reason (Optional)',
            hintText: 'e.g. Table empty / Item unavailable',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('Back')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Reject Order'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final idKey = ord['id'].toString();
    setState(() => _busyIds.add(idKey));
    try {
      await _cds.rejectQrOrder(qrOrderId: ord['id'], reason: reasonCtrl.text);
      _markHandled(idKey);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('QR #${ord['id']} rejected'),
            backgroundColor: const Color(0xFFEF4444),
            behavior: SnackBarBehavior.floating,
          ),
        );
        if (remainingTotal <= 1) {
          Navigator.of(context).pop();
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Reject failed: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(idKey));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        children: [
          const Icon(Icons.qr_code_scanner_rounded, color: Color(0xFFD97706)),
          const SizedBox(width: 8),
          const Expanded(
            child: Text('Incoming QR Orders (Table-wise)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
          ),
          TextButton.icon(
            onPressed: () => QrPosterDialog.show(context, shopName: widget.shopName),
            icon: const Icon(Icons.print_rounded, size: 16),
            label: const Text('QR Poster'),
          ),
        ],
      ),
      content: SizedBox(
        width: 620,
        child: ValueListenableBuilder<Set<String>>(
          valueListenable: widget.handledIdsNotifier,
          builder: (context, handled, _) {
            return StreamBuilder<JsonList>(
              stream: widget.qrStream,
              builder: (context, snapshot) {
                final rawOrders = snapshot.data ?? const [];
                final orders = rawOrders
                    .where((o) => !handled.contains((o['id'] ?? '').toString()))
                    .toList();

                if (orders.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Abhi koi pending QR order nahi hai.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                    ),
                  );
                }

                // Group pending QR orders table-wise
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

                return ListView.separated(
                  shrinkWrap: true,
                  itemCount: groupKeys.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 14),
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
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFF59E0B), width: 1.5),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Table Group Header with 1-click Table-wise Accept
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: const BoxDecoration(
                              color: Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.table_restaurant_rounded, size: 18, color: Color(0xFF92400E)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '$groupLabel  •  ${groupOrders.length} Order${groupOrders.length > 1 ? 's' : ''}  •  ₹$groupTotal',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 14,
                                      color: Color(0xFF92400E),
                                    ),
                                  ),
                                ),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF059669),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  onPressed: groupBusy
                                      ? null
                                      : () => _handleAcceptTableGroup(
                                            groupLabel,
                                            groupOrders,
                                            orders.length,
                                          ),
                                  icon: const Icon(Icons.done_all_rounded, size: 16),
                                  label: Text(
                                    groupBusy
                                        ? 'Accepting...'
                                        : (groupOrders.length > 1 ? 'Accept All (${groupOrders.length})' : 'Accept Table'),
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Individual orders inside this table
                          Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              children: groupOrders.map((ord) {
                                final idKey = ord['id'].toString();
                                final busy = groupBusy || _busyIds.contains(idKey);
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
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFEEF2FF),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              'QR #${ord['id']} • $sourceBadge',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 11.5,
                                                color: Color(0xFF4338CA),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            _formatTime(ord['created_at']),
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: Color(0xFF64748B),
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const Spacer(),
                                          Text(
                                            '₹$total',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w900,
                                              fontSize: 16,
                                              color: Color(0xFF059669),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          const Text('Table: ', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: DropdownButtonFormField<String>(
                                              initialValue: safeValue,
                                              isDense: true,
                                              decoration: const InputDecoration(
                                                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
                                      ),
                                      if (custPhone.isNotEmpty || custNote.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          [
                                            if (custPhone.isNotEmpty) 'Phone: $custPhone',
                                            if (custNote.isNotEmpty) 'Note: $custNote',
                                          ].join('  •  '),
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFF475569),
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                      const Divider(height: 14),
                                      ...items.map((raw) {
                                        final it = JsonMap.from(raw as Map);
                                        final q = it['qty'] ?? 1;
                                        final p = int.tryParse((it['price'] ?? '0').toString()) ?? 0;
                                        final note = (it['note'] ?? '').toString().trim();
                                        return Padding(
                                          padding: const EdgeInsets.only(bottom: 4),
                                          child: Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('${q}x ', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text('${it['item_name']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                                                    if (note.isNotEmpty)
                                                      Text(note, style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B))),
                                                  ],
                                                ),
                                              ),
                                              Text(
                                                '₹${(int.tryParse(q.toString()) ?? 1) * p}',
                                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                              ),
                                            ],
                                          ),
                                        );
                                      }),
                                      const SizedBox(height: 10),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.end,
                                        children: [
                                          OutlinedButton.icon(
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: const Color(0xFFEF4444),
                                              side: const BorderSide(color: Color(0xFFEF4444)),
                                              visualDensity: VisualDensity.compact,
                                            ),
                                            onPressed: busy ? null : () => _handleReject(ord, remainingTotal: orders.length),
                                            icon: const Icon(Icons.close_rounded, size: 16),
                                            label: const Text('Reject'),
                                          ),
                                          const SizedBox(width: 8),
                                          ElevatedButton.icon(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: const Color(0xFF05CD99),
                                              foregroundColor: Colors.white,
                                              visualDensity: VisualDensity.compact,
                                            ),
                                            onPressed: busy ? null : () => _handleAccept(ord, remainingTotal: orders.length),
                                            icon: const Icon(Icons.check_rounded, size: 16),
                                            label: Text(busy ? 'Sending...' : 'Accept → Kitchen'),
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
                );
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
      ],
    );
  }
}
