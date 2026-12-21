// File: lib/screens/admin/live_operational_tab.dart
import 'package:flutter/material.dart';
import '../../services/database_service.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

enum _FilterMode { singleDate, dateRange, month }

class LiveOperationalTab extends StatefulWidget {
  const LiveOperationalTab({super.key});

  @override
  State<LiveOperationalTab> createState() => _LiveOperationalTabState();
}

class _LiveOperationalTabState extends State<LiveOperationalTab> {
  final CDSEngine _cds = CDSEngine.instance;
  late Stream<List<dynamic>> _activeOrdersStream;

  _FilterMode _filterMode = _FilterMode.singleDate;
  DateTime _selectedSingleDate = DateTime.now();
  DateTimeRange _selectedRange = DateTimeRange(
    start: DateTime.now().subtract(const Duration(days: 6)),
    end: DateTime.now(),
  );
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);

  List _historyOrders = [];
  List _expensesList = [];
  int _completedSales = 0;
  int _cashTotal = 0;
  int _onlineTotal = 0;
  int _expensesTotal = 0;
  bool _loadingStats = true;

  @override
  void initState() {
    super.initState();
    _activeOrdersStream = _cds.streamActiveOrders();
    _loadFilteredStats();
  }

  (DateTime, DateTime) _computeBounds() {
    switch (_filterMode) {
      case _FilterMode.singleDate:
        final d = _selectedSingleDate;
        return (
          DateTime(d.year, d.month, d.day, 0, 0, 0),
          DateTime(d.year, d.month, d.day, 23, 59, 59),
        );
      case _FilterMode.dateRange:
        final s = _selectedRange.start;
        final e = _selectedRange.end;
        return (
          DateTime(s.year, s.month, s.day, 0, 0, 0),
          DateTime(e.year, e.month, e.day, 23, 59, 59),
        );
      case _FilterMode.month:
        final y = _selectedMonth.year;
        final m = _selectedMonth.month;
        final lastDay = DateTime(y, m + 1, 0).day;
        return (
          DateTime(y, m, 1, 0, 0, 0),
          DateTime(y, m, lastDay, 23, 59, 59),
        );
    }
  }

  String _filterLabel() {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    switch (_filterMode) {
      case _FilterMode.singleDate:
        final d = _selectedSingleDate;
        return '${d.day.toString().padLeft(2, '0')} ${months[d.month - 1]} ${d.year}';
      case _FilterMode.dateRange:
        final s = _selectedRange.start;
        final e = _selectedRange.end;
        return '${s.day} ${months[s.month - 1]} - ${e.day} ${months[e.month - 1]} ${e.year}';
      case _FilterMode.month:
        return '${months[_selectedMonth.month - 1]} ${_selectedMonth.year}';
    }
  }

  bool _isOnlineMode(String mode) {
    final m = mode.toLowerCase();
    return m.contains('online') ||
        m.contains('upi') ||
        m.contains('gpay') ||
        m.contains('phonepe') ||
        m.contains('paytm') ||
        m.contains('card');
  }

  Future<void> _loadFilteredStats() async {
    final (start, end) = _computeBounds();
    final hasCached = _cds.getCachedAnalytics(startDate: start, endDate: end) != null;
    if (!hasCached && mounted) {
      setState(() => _loadingStats = true);
    }
    final data = await _cds.fetchAnalytics(startDate: start, endDate: end);
    if (!mounted) return;

    final rawHistory = List.from(data['history'] ?? const []);
    final rawExpenses = List.from(data['expenses'] ?? const []);

    int sales = 0;
    int cash = 0;
    int online = 0;

    for (final h in rawHistory) {
      final amt = int.tryParse(h['total_amount']?.toString() ?? '0') ?? 0;
      sales += amt;
      final mode = (h['payment_mode'] ?? '').toString();
      final cashMatch =
          RegExp(r'cash\s*:\s*₹?\s*(\d+)', caseSensitive: false).firstMatch(mode);
      final onlineMatch =
          RegExp(r'online\s*:\s*₹?\s*(\d+)', caseSensitive: false).firstMatch(mode);
      if (mode.toLowerCase().contains('split') &&
          (cashMatch != null || onlineMatch != null)) {
        cash += int.tryParse(cashMatch?.group(1) ?? '0') ?? 0;
        online += int.tryParse(onlineMatch?.group(1) ?? '0') ?? 0;
      } else if (_isOnlineMode(mode)) {
        online += amt;
      } else {
        cash += amt;
      }
    }

    int exps = 0;
    for (final e in rawExpenses) {
      exps += int.tryParse(e['amount']?.toString() ?? '0') ?? 0;
    }

    setState(() {
      _historyOrders = rawHistory;
      _expensesList = rawExpenses;
      _completedSales = sales;
      _cashTotal = cash;
      _onlineTotal = online;
      _expensesTotal = exps;
      _loadingStats = false;
    });
  }

  Future<void> _pickDateFilter() async {
    if (_filterMode == _FilterMode.singleDate) {
      final picked = await showDatePicker(
        context: context,
        initialDate: _selectedSingleDate,
        firstDate: DateTime(2023),
        lastDate: DateTime(2100),
      );
      if (picked != null && mounted) {
        setState(() => _selectedSingleDate = picked);
        _loadFilteredStats();
      }
    } else if (_filterMode == _FilterMode.dateRange) {
      final picked = await showDateRangePicker(
        context: context,
        initialDateRange: _selectedRange,
        firstDate: DateTime(2023),
        lastDate: DateTime(2100),
      );
      if (picked != null && mounted) {
        setState(() => _selectedRange = picked);
        _loadFilteredStats();
      }
    } else {
      final picked = await showDatePicker(
        context: context,
        initialDate: _selectedMonth,
        firstDate: DateTime(2023),
        lastDate: DateTime(2100),
        helpText: 'Select Any Date in Target Month',
      );
      if (picked != null && mounted) {
        setState(() => _selectedMonth = DateTime(picked.year, picked.month, 1));
        _loadFilteredStats();
      }
    }
  }

  List _extractItems(Map order) {
    final raw = order['items_detail'];
    if (raw is List) {
      return raw.whereType().toList();
    }
    return [];
  }

  int _orderComputedTotal(Map order) {
    final stored = int.tryParse(order['total_amount']?.toString() ?? '');
    if (stored != null && stored > 0) return stored;
    int sum = 0;
    for (final it in _extractItems(order)) {
      if (it['status'] == 'CANCELLED') continue;
      final p = int.tryParse(it['price']?.toString() ?? '0') ?? 0;
      final q = int.tryParse(it['qty']?.toString() ?? '0') ?? 0;
      sum += p * q;
    }
    return sum;
  }

  String _formatOrderDateTime(dynamic raw) {
    final s = (raw ?? '').toString().trim();
    if (s.isEmpty) return '--';
    try {
      final hasTz = RegExp(r'(Z|z|[+-]\d{2}:?\d{2}|[+-]\d{2})$').hasMatch(s);
      final normalized = hasTz ? s : '${s.replaceFirst(' ', 'T')}Z';
      final dtUtc = DateTime.parse(normalized).toUtc();
      final dtIst = dtUtc.add(const Duration(hours: 5, minutes: 30));
      return DateFormat('dd MMM yyyy, hh:mm a').format(dtIst);
    } catch (_) {
      return s;
    }
  }

  Future<void> _printAdminReceipt(Map order, {bool isActiveSession = false}) async {
    try {
      final settingsRaw = await _cds.getShopSettings();
      final Map settings = settingsRaw is Map
          ? settingsRaw
          : {'shop_name': 'MY RESTAURANT', 'address': '', 'phone': ''};

      final String shopName =
          (settings['shop_name'] ?? 'MY RESTAURANT').toString().toUpperCase();
      final String shopAddress = (settings['address'] ?? '').toString().trim();
      final String shopPhone = (settings['phone'] ?? '').toString().trim();

      final items = _extractItems(order).where((it) {
        final name = (it['item_name'] ?? '').toString().trim();
        final st = (it['status'] ?? '').toString().toUpperCase();
        final isService =
            name.startsWith('SERVICE:') || name.startsWith('URGENT:');
        return name.isNotEmpty && st != 'CANCELLED' && !isService;
      }).toList();

      final int total = _orderComputedTotal(order);
      final String orderType = (order['order_type'] ?? 'Order').toString();
      final String orderId = (order['id'] ?? '').toString();
      final String paymentMode =
          (order['payment_mode'] ?? (isActiveSession ? 'Running' : 'Cash'))
              .toString();
      final String formattedTime = _formatOrderDateTime(order['created_at']);

      final doc = pw.Document();
      final regularFont = pw.Font.courier();
      final boldFont = pw.Font.courierBold();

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
                        orderId.isEmpty ? orderType : '$orderType (#$orderId)',
                        style: pw.TextStyle(font: boldFont, fontSize: 9),
                      ),
                    ),
                    pw.Text(
                      paymentMode,
                      style: pw.TextStyle(font: boldFont, fontSize: 8),
                    ),
                  ],
                ),
                pw.SizedBox(height: 2),
                pw.Align(
                  alignment: pw.Alignment.centerLeft,
                  child: pw.Text(
                    formattedTime,
                    style: pw.TextStyle(font: regularFont, fontSize: 8),
                  ),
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
                ...items.map((it) {
                  final name = (it['item_name'] ?? 'Item').toString();
                  final qty =
                      (num.tryParse((it['qty'] ?? 1).toString()) ?? 1).round();
                  final price =
                      (num.tryParse((it['price'] ?? 0).toString()) ?? 0).round();
                  final isCounter =
                      (it['kitchen_name'] ?? '').toString() == 'Counter';
                  final packTag =
                      (it['is_parcel'] == true && !isCounter) ? ' (Pack)' : '';
                  return pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 3),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Expanded(
                          child: pw.Text(
                            '${qty}x $name$packTag',
                            style: pw.TextStyle(font: regularFont, fontSize: 9),
                          ),
                        ),
                        pw.SizedBox(width: 6),
                        pw.Text(
                          'Rs.${qty * price}',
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
                    pw.Text('Rs.$total',
                        style: pw.TextStyle(font: boldFont, fontSize: 11)),
                  ],
                ),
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

      final safeName =
          '${orderType}_$orderId'.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      await Printing.layoutPdf(
        name: 'Receipt_$safeName',
        usePrinterSettings: true,
        onLayout: (PdfPageFormat format) async => doc.save(),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Print error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _showEditPaymentModeDialog(Map order) async {
    final dynamic histId = order['id'];
    if (histId == null) return;
    final int total = _orderComputedTotal(order);
    final String curr = (order['payment_mode'] ?? 'Cash').toString();
    String selected = curr.toLowerCase().contains('split')
        ? 'Split'
        : (_isOnlineMode(curr) ? 'Online' : 'Cash');
    final cashCtrl = TextEditingController(
      text: total > 1 ? '${(total / 2).round()}' : '0',
    );
    String? err;

    await showDialog(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final int cashVal = int.tryParse(cashCtrl.text.trim()) ?? 0;
          final int onlineVal = total - cashVal;
          return AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(
              'Fix Payment Mode (#$histId • ₹$total)',
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
            ),
            content: SizedBox(
              width: 340,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: ['Cash', 'Online', 'Split'].map((m) {
                      final active = selected == m;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: ChoiceChip(
                            label: Text(
                              m,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: active ? Colors.white : const Color(0xFF334155),
                              ),
                            ),
                            selected: active,
                            selectedColor: const Color(0xFF4318FF),
                            onSelected: (_) => setDlg(() {
                              selected = m;
                              err = null;
                            }),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  if (selected == 'Split') ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: cashCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setDlg(() => err = null),
                      decoration: InputDecoration(
                        labelText: 'Cash Amount (₹)',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Cash: ₹$cashVal  +  Online: ₹${onlineVal < 0 ? 0 : onlineVal}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF4318FF),
                      ),
                    ),
                  ],
                  if (err != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      err!,
                      style: const TextStyle(color: Colors.red, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dCtx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4318FF),
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  String newMode = selected;
                  if (selected == 'Split') {
                    if (cashVal <= 0 || onlineVal <= 0) {
                      setDlg(() => err = 'Cash ₹1 se ₹${total - 1} ke beech dalein');
                      return;
                    }
                    newMode = 'Split (Cash: ₹$cashVal, Online: ₹$onlineVal)';
                  }
                  Navigator.pop(dCtx);
                  await _cds.client
                      .from('order_history')
                      .update({'payment_mode': newMode})
                      .eq('id', histId);
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Order #$histId updated to $newMode ✅'),
                      backgroundColor: Colors.green.shade700,
                    ),
                  );
                  await _loadFilteredStats();
                },
                child: const Text('Save Mode'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmAndReopenOrder(Map order) async {
    final oType = (order['order_type'] ?? 'Order').toString();
    final amt = _orderComputedTotal(order);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Reopen Settled Order?',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        content: Text(
          'Kya aap "$oType (₹$amt)" ko wapis Running order mein lana chahte hain?\n\nYeh settled sales se hat kar Counter aur Waiter par dobara active ho jayega.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dCtx, true),
            icon: const Icon(Icons.restore_rounded, size: 18),
            label: const Text('Yes, Reopen'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    try {
      await _cds.reopenSettledOrder(order);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$oType wapis Running list mein aa gaya!'),
          backgroundColor: Colors.green.shade700,
        ),
      );
      await _loadFilteredStats();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Reopen error: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _showReceiptDialog(Map order, {bool isActiveSession = false}) {
    final items = _extractItems(order);
    final total = _orderComputedTotal(order);
    final orderType = (order['order_type'] ?? 'Order').toString();
    final paymentMode =
        (order['payment_mode'] ?? (isActiveSession ? 'Running' : 'Cash'))
            .toString();
    final formattedTime = _formatOrderDateTime(order['created_at']);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                '$orderType  •  #${order['id'] ?? ''}',
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(ctx),
            ),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Mode: $paymentMode  |  $formattedTime',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
                const Divider(height: 20),
                if (items.isEmpty)
                  const Text('No items recorded.',
                      style: TextStyle(color: Color(0xFF64748B)))
                else
                  ...items.map((it) {
                    final name = (it['item_name'] ?? 'Item').toString();
                    final qty = int.tryParse(it['qty']?.toString() ?? '1') ?? 1;
                    final price =
                        int.tryParse(it['price']?.toString() ?? '0') ?? 0;
                    final status = (it['status'] ?? 'SERVED').toString();
                    final isCancelled = status == 'CANCELLED';
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$name  ×$qty',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    decoration: isCancelled
                                        ? TextDecoration.lineThrough
                                        : null,
                                    color: isCancelled
                                        ? Colors.red
                                        : const Color(0xFF1E293B),
                                  ),
                                ),
                                Text(
                                  'Status: $status',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isCancelled
                                        ? Colors.red
                                        : const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            isCancelled ? '₹0' : '₹${qty * price}',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    );
                  }),
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Bill Total',
                        style: TextStyle(
                            fontWeight: FontWeight.w900, fontSize: 15)),
                    Text(
                      '₹$total',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: Color(0xFF4318FF),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          if (!isActiveSession)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.orange.shade800,
                side: BorderSide(color: Colors.orange.shade400),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                _confirmAndReopenOrder(order);
              },
              icon: const Icon(Icons.restore_rounded, size: 18),
              label: const Text('Reopen'),
            ),
          if (!isActiveSession)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF4318FF),
                side: const BorderSide(color: Color(0xFFC7D2FE)),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                _showEditPaymentModeDialog(order);
              },
              icon: const Icon(Icons.edit_note_rounded, size: 18),
              label: const Text('Fix Mode'),
            ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4318FF),
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await _printAdminReceipt(order, isActiveSession: isActiveSession);
            },
            icon: const Icon(Icons.print, size: 18),
            label: const Text('Print Receipt'),
          ),
        ],
      ),
    );
  }

  void _showActiveDrilldownDialog({
    required String title,
    required List orders,
  }) {
    final Map<String, List> byGroup = {};
    for (final o in orders) {
      final sId = (o['session_id'] ?? '').toString();
      final oType = (o['order_type'] ?? 'Order').toString();
      final key = sId.isNotEmpty ? sId : oType;
      byGroup.putIfAbsent(key, () => []).add(o);
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('$title (${byGroup.length})', style: const TextStyle(fontWeight: FontWeight.w900)),
          content: SizedBox(
            width: 520,
            child: byGroup.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Koi active order nahi chal raha.'),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: byGroup.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, idx) {
                      final groupKey = byGroup.keys.elementAt(idx);
                      final groupOrders = byGroup[groupKey]!;
                      final first = groupOrders.first;
                      final label = (first['order_type'] ?? 'Table').toString();
                      int bill = 0;
                      int itemCount = 0;
                      String latestStatus = 'PENDING';
                      for (final o in groupOrders) {
                        for (final it in _extractItems(o)) {
                          if (it['status'] != 'CANCELLED') {
                            final q = int.tryParse(it['qty']?.toString() ?? '0') ?? 0;
                            final p = int.tryParse(it['price']?.toString() ?? '0') ?? 0;
                            bill += q * p;
                            itemCount += q;
                            latestStatus = (it['status'] ?? latestStatus).toString();
                          }
                        }
                      }
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                        leading: CircleAvatar(
                          backgroundColor: const Color(0xFFEEF2FF),
                          child: Text(
                            label.length >= 2 ? label.substring(0, 2).toUpperCase() : label.toUpperCase(),
                            style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF4318FF)),
                          ),
                        ),
                        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text('Items: $itemCount  •  Status: $latestStatus'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '₹$bill',
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: Color(0xFF05CD99)),
                            ),
                            const SizedBox(width: 8),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFFEF4444),
                                backgroundColor: const Color(0xFFFEE2E2),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              icon: const Icon(Icons.close_rounded, size: 16),
                              label: const Text('Close', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                              onPressed: () async {
                                final sId = (first['session_id'] ?? '').toString();
                                final closed = await _confirmAdminForceClose(
                                  label: label,
                                  sessionId: sId.isEmpty ? null : sId,
                                  groupOrders: groupOrders,
                                  bill: bill,
                                );
                                if (closed && ctx.mounted) {
                                  setModalState(() {
                                    byGroup.remove(groupKey);
                                  });
                                }
                              },
                            ),
                          ],
                        ),
                        onTap: () {
                          Navigator.pop(ctx);
                          final mergedOrder = Map.from(first);
                          final combinedItems = [];
                          for (final o in groupOrders) {
                            combinedItems.addAll(_extractItems(o));
                          }
                          mergedOrder['items_detail'] = combinedItems;
                          mergedOrder['total_amount'] = bill;
                          _showReceiptDialog(mergedOrder, isActiveSession: true);
                        },
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ],
        ),
      ),
    );
  }

  Future<bool> _confirmAdminForceClose({
    required String label,
    required String? sessionId,
    required List groupOrders,
    required int bill,
  }) async {
    String selectedMode = 'Cash';
    final action = await showDialog<String>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            'Close Stuck Order: $label',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Bill Amount: ₹$bill',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Select how to close this stuck table or takeaway:',
                style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  ChoiceChip(
                    label: const Text('Cash'),
                    selected: selectedMode == 'Cash',
                    onSelected: (_) => setDialogState(() => selectedMode = 'Cash'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Online'),
                    selected: selectedMode == 'Online',
                    onSelected: (_) => setDialogState(() => selectedMode = 'Online'),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx),
              child: const Text('Back'),
            ),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFEF4444),
                side: const BorderSide(color: Color(0xFFEF4444)),
              ),
              onPressed: () => Navigator.pop(dCtx, 'CANCEL'),
              child: const Text('Cancel / Clear'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF05CD99),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(dCtx, 'SETTLE'),
              child: Text('Settle ($selectedMode)'),
            ),
          ],
        ),
      ),
    );

    if (action == null) return false;

    try {
      if (action == 'CANCEL') {
        await _cds.forceCancelSessionOrOrders(
          sessionId: sessionId,
          activeOrders: groupOrders,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('$label cancelled and cleared'),
              backgroundColor: const Color(0xFFEF4444),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } else if (action == 'SETTLE') {
        await _cds.settleOrderSession(
          sessionId: sessionId,
          orderType: label,
          activeOrders: groupOrders,
          totalAmount: bill,
          paymentMode: selectedMode,
          settledBy: 'Admin',
        );
        _loadFilteredStats();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('$label settled ($selectedMode • ₹$bill)'),
              backgroundColor: const Color(0xFF05CD99),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Close failed: $e'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return false;
    }
  }

  String _formatExpenseDateTime(dynamic raw) {
    final dt = DateTime.tryParse((raw ?? '').toString())?.toLocal();
    if (dt == null) return '-';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final min = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}, $hour12:$min $ampm';
  }

  Future<Map<String, dynamic>?> _showEditExpenseDialog(Map<String, dynamic> exp) async {
    String title = (exp['title'] ?? '').toString();
    String amountStr = (exp['amount'] ?? '').toString();
    String category = (exp['category'] ?? 'General').toString();
    String merchant = (exp['merchant_name'] ?? '').toString();
    bool saving = false;

    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Edit Expense', style: TextStyle(fontWeight: FontWeight.w900)),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    initialValue: title,
                    decoration: const InputDecoration(
                      labelText: 'Expense Title',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) => title = v,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: amountStr,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Amount (₹)',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) => amountStr = v,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: category,
                    decoration: const InputDecoration(
                      labelText: 'Category',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) => category = v,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: merchant,
                    decoration: const InputDecoration(
                      labelText: 'Merchant Name',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) => merchant = v,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dCtx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4318FF),
                foregroundColor: Colors.white,
              ),
              onPressed: saving
                  ? null
                  : () async {
                      final cleanTitle = title.trim();
                      final parsedAmount = double.tryParse(amountStr.trim())?.round() ?? 0;
                      final cleanCat = category.trim().isEmpty ? 'General' : category.trim();
                      final cleanMerchant = merchant.trim().isEmpty ? 'General' : merchant.trim();

                      if (cleanTitle.isEmpty || parsedAmount <= 0) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Valid title aur amount daalein'),
                            backgroundColor: Colors.orange,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                        return;
                      }

                      setDialogState(() => saving = true);
                      try {
                        await _cds.updateExpense(
                          id: exp['id'],
                          title: cleanTitle,
                          amount: parsedAmount,
                          category: cleanCat,
                          merchantName: cleanMerchant,
                        );
                        final updated = Map<String, dynamic>.from(exp);
                        updated['title'] = cleanTitle;
                        updated['amount'] = parsedAmount;
                        updated['category'] = cleanCat;
                        updated['merchant_name'] = cleanMerchant;
                        if (dCtx.mounted) Navigator.pop(dCtx, updated);
                      } catch (e) {
                        if (dCtx.mounted) setDialogState(() => saving = false);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Update failed: $e'),
                              backgroundColor: Colors.redAccent,
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Save Changes'),
            ),
          ],
        ),
      ),
    );
  }

  void _showExpensesDetailDialog() {
    final List items = List.from(_expensesList);
    items.sort((a, b) => (b['created_at'] ?? '').toString().compareTo((a['created_at'] ?? '').toString()));

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          int totalAmt = 0;
          final Map<String, int> byCategory = {};
          for (final e in items) {
            final amt = int.tryParse(e['amount']?.toString() ?? '0') ?? 0;
            totalAmt += amt;
            final cat = (e['category'] ?? 'General').toString().trim();
            final key = cat.isEmpty ? 'General' : cat;
            byCategory[key] = (byCategory[key] ?? 0) + amt;
          }
          final sortedCats = byCategory.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value));

          return AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Expenses (${items.length})',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '₹$totalAmt',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                      color: Color(0xFFEF4444),
                    ),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 560,
              child: items.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Is selected period mein koi expense entry nahi mili.'),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (sortedCats.isNotEmpty) ...[
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: sortedCats.map((entry) => Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Text(
                                '${entry.key}: ₹${entry.value}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF334155),
                                ),
                              ),
                            )).toList(),
                          ),
                          const SizedBox(height: 12),
                          const Divider(height: 1),
                        ],
                        Flexible(
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: items.length,
                            separatorBuilder: (_, _) => const Divider(height: 1),
                            itemBuilder: (_, idx) {
                              final exp = items[idx];
                              final title = (exp['title'] ?? 'Expense').toString();
                              final amt = int.tryParse(exp['amount']?.toString() ?? '0') ?? 0;
                              final cat = (exp['category'] ?? 'General').toString().trim();
                              final merchant = (exp['merchant_name'] ?? '').toString().trim();
                              final addedBy = (exp['added_by'] ?? 'Counter').toString().trim();
                              final dtText = _formatExpenseDateTime(exp['created_at']);
                              final expId = exp['id'];

                              final metaParts = <String>[
                                if (cat.isNotEmpty) cat,
                                if (merchant.isNotEmpty) 'Merchant: $merchant',
                                if (addedBy.isNotEmpty) 'By: $addedBy',
                              ];

                              return ListTile(
                                contentPadding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                                leading: const CircleAvatar(
                                  backgroundColor: Color(0xFFFEF2F2),
                                  child: Icon(Icons.payments_outlined, color: Color(0xFFEF4444), size: 20),
                                ),
                                title: Text(
                                  title,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const SizedBox(height: 2),
                                    Text(
                                      metaParts.join('  •  '),
                                      style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      dtText,
                                      style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                                    ),
                                  ],
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '₹$amt',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 15,
                                        color: Color(0xFFEF4444),
                                      ),
                                    ),
                                    if (expId != null) ...[
                                      const SizedBox(width: 4),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.all(6),
                                        constraints: const BoxConstraints(),
                                        icon: const Icon(Icons.edit_outlined, size: 18, color: Color(0xFF4318FF)),
                                        tooltip: 'Edit Expense',
                                        onPressed: () async {
                                          final updated = await _showEditExpenseDialog(
                                            Map<String, dynamic>.from(exp as Map),
                                          );
                                          if (updated != null) {
                                            if (ctx.mounted) {
                                              setModalState(() {
                                                items[idx] = updated;
                                              });
                                            }
                                            _loadFilteredStats();
                                            if (mounted) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(
                                                  content: Text('Updated "${updated['title']}" (₹${updated['amount']})'),
                                                  backgroundColor: const Color(0xFF05CD99),
                                                  behavior: SnackBarBehavior.floating,
                                                ),
                                              );
                                            }
                                          }
                                        },
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.all(6),
                                        constraints: const BoxConstraints(),
                                        icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Color(0xFFEF4444)),
                                        tooltip: 'Delete Expense',
                                        onPressed: () async {
                                          final ok = await showDialog<bool>(
                                            context: context,
                                            builder: (dCtx) => AlertDialog(
                                              backgroundColor: Colors.white,
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                              title: const Text('Delete Expense?', style: TextStyle(fontWeight: FontWeight.w900)),
                                              content: Text('"$title" (₹$amt) ko permanently delete karna hai?'),
                                              actions: [
                                                TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('Cancel')),
                                                ElevatedButton(
                                                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444), foregroundColor: Colors.white),
                                                  onPressed: () => Navigator.pop(dCtx, true),
                                                  child: const Text('Delete'),
                                                ),
                                              ],
                                            ),
                                          );
                                          if (ok == true) {
                                            try {
                                              await _cds.deleteExpense(expId);
                                              if (ctx.mounted) {
                                                setModalState(() {
                                                  items.removeAt(idx);
                                                });
                                              }
                                              _loadFilteredStats();
                                              if (mounted) {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  SnackBar(
                                                    content: Text('Deleted "$title" (₹$amt)'),
                                                    backgroundColor: const Color(0xFFEF4444),
                                                    behavior: SnackBarBehavior.floating,
                                                  ),
                                                );
                                              }
                                            } catch (e) {
                                              if (mounted) {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  SnackBar(
                                                    content: Text('Delete failed: $e'),
                                                    backgroundColor: Colors.redAccent,
                                                    behavior: SnackBarBehavior.floating,
                                                  ),
                                                );
                                              }
                                            }
                                          }
                                        },
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _loadFilteredStats,
      child: StreamBuilder<List<dynamic>>(
        stream: _activeOrdersStream,
        builder: (context, orderSnap) {
          final activeOrders = (orderSnap.data ?? const []).whereType().toList();

          final List takeawayOrders = [];
          final List tableOrders = [];
          final Set<String> activeTableKeys = {};
          final Set<String> activeTakeawayKeys = {};
          int runningBillTotal = 0;

          for (final order in activeOrders) {
            final oType = (order['order_type'] ?? 'Table').toString();
            final sId = (order['session_id'] ?? '').toString();
            final key = sId.isNotEmpty ? sId : oType;
            final isTakeaway = oType.toLowerCase().contains('takeaway') ||
                oType.toLowerCase().contains('parcel') ||
                oType.toLowerCase().contains('delivery');

            if (isTakeaway) {
              takeawayOrders.add(order);
              activeTakeawayKeys.add(key);
            } else {
              tableOrders.add(order);
              activeTableKeys.add(key);
            }

            for (final it in _extractItems(order)) {
              if (it['status'] != 'CANCELLED') {
                final p = int.tryParse(it['price']?.toString() ?? '0') ?? 0;
                final q = int.tryParse(it['qty']?.toString() ?? '0') ?? 0;
                runningBillTotal += p * q;
              }
            }
          }

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Live Operations',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF1E293B)),
                      ),
                      Text(
                        'Active tables, takeaway drill-down, revenue & receipts',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded, color: Color(0xFF4318FF)),
                    onPressed: _loadFilteredStats,
                  ),
                ],
              ),
              const SizedBox(height: 12),

              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChoiceChip(
                    label: const Text('Single Date'),
                    selected: _filterMode == _FilterMode.singleDate,
                    onSelected: (_) {
                      setState(() => _filterMode = _FilterMode.singleDate);
                      _loadFilteredStats();
                    },
                  ),
                  ChoiceChip(
                    label: const Text('Date Range'),
                    selected: _filterMode == _FilterMode.dateRange,
                    onSelected: (_) {
                      setState(() => _filterMode = _FilterMode.dateRange);
                      _loadFilteredStats();
                    },
                  ),
                  ChoiceChip(
                    label: const Text('Month'),
                    selected: _filterMode == _FilterMode.month,
                    onSelected: (_) {
                      setState(() => _filterMode = _FilterMode.month);
                      _loadFilteredStats();
                    },
                  ),
                  OutlinedButton.icon(
                    onPressed: _pickDateFilter,
                    icon: const Icon(Icons.calendar_month, size: 18),
                    label: Text(_filterLabel(), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              LayoutBuilder(
                builder: (context, constraints) {
                  final int cols = constraints.maxWidth > 900 ? 4 : 2;
                  return GridView.count(
                    crossAxisCount: cols,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 1.55,
                    children: [
                      _StatCard(
                        title: 'Active Tables',
                        value: '${activeTableKeys.length}',
                        subtitle: 'Tap for items & bill',
                        color: const Color(0xFF4318FF),
                        onTap: () => _showActiveDrilldownDialog(
                          title: 'Active Tables',
                          orders: tableOrders,
                        ),
                      ),
                      _StatCard(
                        title: 'Active Takeaway',
                        value: '${activeTakeawayKeys.length}',
                        subtitle: 'Tap for items & bill',
                        color: Colors.orange.shade700,
                        onTap: () => _showActiveDrilldownDialog(
                          title: 'Active Takeaway',
                          orders: takeawayOrders,
                        ),
                      ),
                      _StatCard(
                        title: 'Total Revenue',
                        value: _loadingStats ? '...' : '₹$_completedSales',
                        subtitle: 'Cash ₹$_cashTotal • Online ₹$_onlineTotal',
                        color: const Color(0xFF05CD99),
                        onTap: _loadFilteredStats,
                      ),
                      _StatCard(
                        title: 'Expenses & Running',
                        value: _loadingStats ? '...' : '₹$_expensesTotal',
                        subtitle: 'Tap for ${_expensesList.length} expenses • Floor: ₹$runningBillTotal',
                        color: const Color(0xFF1E293B),
                        onTap: _showExpensesDetailDialog,
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Orders & Receipts (${_historyOrders.length})',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF1E293B)),
                  ),
                  Text(
                    'Cash: ₹$_cashTotal  |  Online: ₹$_onlineTotal',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              if (_loadingStats)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_historyOrders.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Text('Is selected period mein koi settled order nahi mila.'),
                )
              else
                ..._historyOrders.map((ord) {
                  final amt = _orderComputedTotal(ord);
                  final oType = (ord['order_type'] ?? 'Order').toString();
                  final mode = (ord['payment_mode'] ?? 'Cash').toString();
                  final created = _formatOrderDateTime(ord['created_at']);
                  return Card(
                    color: Colors.white,
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    child: ListTile(
                      title: Text('$oType  •  ₹$amt', style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text('Mode: $mode  •  $created', maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.receipt_long, color: Color(0xFF4318FF)),
                            tooltip: 'View Receipt',
                            onPressed: () => _showReceiptDialog(ord),
                          ),
                          IconButton(
                            icon: const Icon(Icons.print, color: Color(0xFF05CD99)),
                            tooltip: 'Print Receipt',
                            onPressed: () => _printAdminReceipt(ord),
                          ),
                          IconButton(
                            icon: Icon(Icons.restore_rounded, color: Colors.orange.shade700),
                            tooltip: 'Reopen to Running',
                            onPressed: () => _confirmAndReopenOrder(ord),
                          ),
                        ],
                      ),
                      onTap: () => _showReceiptDialog(ord),
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _StatCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF64748B))),
            Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: color)),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
