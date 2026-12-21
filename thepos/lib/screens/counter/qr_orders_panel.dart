import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/database_service.dart';
import '../shared/qr_poster_dialog.dart';

class QrOrdersLiveStrip extends StatefulWidget {
  final String staffName;
  final String shopName;

  const QrOrdersLiveStrip({
    super.key,
    required this.staffName,
    required this.shopName,
  });

  @override
  State<QrOrdersLiveStrip> createState() => _QrOrdersLiveStripState();
}

class _QrOrdersLiveStripState extends State<QrOrdersLiveStrip> {
  final CDSEngine _cds = CDSEngine.instance;
  late final Stream<List<Map<String, dynamic>>> _qrStream;
  final Set<String> _knownOrderIds = {};
  bool _seeded = false;

  @override
  void initState() {
    super.initState();
    _qrStream = _cds.streamPendingQrOrders();
  }

  void _checkNewAlerts(List<Map<String, dynamic>> orders) {
    final currentIds = orders.map((o) => (o['id'] ?? '').toString()).where((s) => s.isNotEmpty).toSet();
    if (!_seeded) {
      _knownOrderIds.addAll(currentIds);
      _seeded = true;
      return;
    }

    final newlyArrived = orders.where((o) => !_knownOrderIds.contains((o['id'] ?? '').toString())).toList();
    _knownOrderIds
      ..clear()
      ..addAll(currentIds);

    if (newlyArrived.isNotEmpty && mounted) {
      SystemSound.play(SystemSoundType.alert);
      final latest = newlyArrived.first;
      final label = (latest['order_type'] ?? latest['table_name'] ?? 'Table').toString();
      final total = latest['total_amount'] ?? 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('New QR Order: $label • ₹$total — Tap QR Orders to Accept'),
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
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
                    'QR Ordering: Supabase mein qr_orders table run karein',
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

        final pending = snapshot.data ?? const [];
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
                      '${pending.length} New QR Order${pending.length > 1 ? 's' : ''} Waiting for Counter Approval',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13.5,
                        color: Color(0xFF92400E),
                      ),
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
  }
}

class _QrOrdersQueueDialog extends StatefulWidget {
  final String staffName;
  final String shopName;
  final Stream<List<Map<String, dynamic>>> qrStream;

  const _QrOrdersQueueDialog({
    required this.staffName,
    required this.shopName,
    required this.qrStream,
  });

  @override
  State<_QrOrdersQueueDialog> createState() => _QrOrdersQueueDialogState();
}

class _QrOrdersQueueDialogState extends State<_QrOrdersQueueDialog> {
  final CDSEngine _cds = CDSEngine.instance;
  List<Map<String, dynamic>> _tables = [];
  final Map<String, String> _selectedTargets = {};
  final Set<String> _busyIds = {};

  @override
  void initState() {
    super.initState();
    _loadTables();
  }

  Future<void> _loadTables() async {
    try {
      final rows = await _cds.client.from('tables').select('id, table_name, zone_name').order('id', ascending: true);
      if (mounted) {
        setState(() {
          _tables = (rows as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        });
      }
    } catch (_) {}
  }

  String _initialTargetKey(Map<String, dynamic> ord) {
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

  String _formatTime(dynamic raw) {
    final dt = DateTime.tryParse((raw ?? '').toString())?.toLocal();
    if (dt == null) return '';
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final ap = dt.hour >= 12 ? 'PM' : 'AM';
    return '$h:$m $ap';
  }

  Future<void> _handleAccept(Map<String, dynamic> ord) async {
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

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('QR #${ord['id']} Accepted → KOT #$kotId sent to Kitchen!'),
            backgroundColor: const Color(0xFF05CD99),
            behavior: SnackBarBehavior.floating,
          ),
        );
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

  Future<void> _handleReject(Map<String, dynamic> ord) async {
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('QR #${ord['id']} rejected'),
            backgroundColor: const Color(0xFFEF4444),
            behavior: SnackBarBehavior.floating,
          ),
        );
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
            child: Text('Incoming QR Orders', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
          ),
          TextButton.icon(
            onPressed: () => QrPosterDialog.show(context, shopName: widget.shopName),
            icon: const Icon(Icons.print_rounded, size: 16),
            label: const Text('QR Poster'),
          ),
        ],
      ),
      content: SizedBox(
        width: 580,
        child: StreamBuilder<List<Map<String, dynamic>>>(
          stream: widget.qrStream,
          builder: (context, snapshot) {
            final orders = snapshot.data ?? const [];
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

            return ListView.separated(
              shrinkWrap: true,
              itemCount: orders.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (_, idx) {
                final ord = orders[idx];
                final idKey = ord['id'].toString();
                final busy = _busyIds.contains(idKey);
                final items = List<dynamic>.from((ord['items_detail'] as List?) ?? const []);
                final custName = (ord['customer_name'] ?? '').toString().trim();
                final custPhone = (ord['customer_phone'] ?? '').toString().trim();
                final custNote = (ord['customer_note'] ?? '').toString().trim();
                final total = ord['total_amount'] ?? 0;
                final currentTarget = _selectedTargets[idKey] ?? _initialTargetKey(ord);

                final dropdownItems = <DropdownMenuItem<String>>[
                  const DropdownMenuItem(value: 'TAKEAWAY', child: Text('Takeaway / Parcel')),
                  ..._tables.map(
                    (t) => DropdownMenuItem(
                      value: 'T:${t['id']}',
                      child: Text('${t['table_name']} (${t['zone_name'] ?? 'Hall'})'),
                    ),
                  ),
                ];

                final safeValue = dropdownItems.any((d) => d.value == currentTarget) ? currentTarget : 'TAKEAWAY';

                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF9F5),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFFDE68A), width: 1.5),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'QR #${ord['id']}',
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Color(0xFF92400E)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _formatTime(ord['created_at']),
                            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                          ),
                          const Spacer(),
                          Text(
                            '₹$total',
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: Color(0xFF059669)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Text('Assign Table: ', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: safeValue,
                              isDense: true,
                              decoration: const InputDecoration(
                                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                border: OutlineInputBorder(),
                                filled: true,
                                fillColor: Colors.white,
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
                      if (custName.isNotEmpty || custPhone.isNotEmpty || custNote.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          [
                            if (custName.isNotEmpty) 'Customer: $custName',
                            if (custPhone.isNotEmpty) custPhone,
                            if (custNote.isNotEmpty) 'Note: $custNote',
                          ].join('  •  '),
                          style: const TextStyle(fontSize: 12, color: Color(0xFF475569), fontWeight: FontWeight.w600),
                        ),
                      ],
                      const Divider(height: 16),
                      ...items.map((raw) {
                        final it = Map<String, dynamic>.from(raw as Map);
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
                              Text('₹${(int.tryParse(q.toString()) ?? 1) * p}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                            ],
                          ),
                        );
                      }),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFEF4444),
                              side: const BorderSide(color: Color(0xFFEF4444)),
                            ),
                            onPressed: busy ? null : () => _handleReject(ord),
                            icon: const Icon(Icons.close_rounded, size: 17),
                            label: const Text('Reject'),
                          ),
                          const SizedBox(width: 10),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF05CD99),
                              foregroundColor: Colors.white,
                            ),
                            onPressed: busy ? null : () => _handleAccept(ord),
                            icon: const Icon(Icons.check_rounded, size: 17),
                            label: Text(busy ? 'Sending...' : 'Accept → Kitchen'),
                          ),
                        ],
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
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
      ],
    );
  }
}
