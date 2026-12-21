// File: lib/screens/admin/advanced_graph_screen.dart
import 'package:flutter/material.dart';
import '../../services/database_service.dart';

enum _AnalyticsFilterMode { singleDate, dateRange, month }

class AdvancedGraphScreen extends StatefulWidget {
  const AdvancedGraphScreen({super.key});

  @override
  State<AdvancedGraphScreen> createState() => _AdvancedGraphScreenState();
}

class _AdvancedGraphScreenState extends State<AdvancedGraphScreen> {
  final CDSEngine _cds = CDSEngine.instance;

  _AnalyticsFilterMode _filterMode = _AnalyticsFilterMode.month;
  DateTime _selectedSingleDate = DateTime.now();
  DateTimeRange _selectedRange = DateTimeRange(
    start: DateTime.now().subtract(const Duration(days: 6)),
    end: DateTime.now(),
  );
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);

  bool _isLoading = true;
  bool _showingFallbackAll = false;
  int _totalSales = 0;
  int _totalExpenses = 0;
  int _cashSales = 0;
  int _onlineSales = 0;
  int _totalSoldQty = 0;
  List _historyList = [];
  List _expensesList = [];
  List _productBreakdown = [];
  List _categoryBreakdown = [];
  bool _sortByQty = false;

  void _applyBreakdownSort() {
    int readNum(dynamic v) => int.tryParse(v?.toString() ?? '0') ?? 0;
    _categoryBreakdown.sort((a, b) {
      final primary = _sortByQty
          ? readNum(b['qty']).compareTo(readNum(a['qty']))
          : readNum(b['revenue']).compareTo(readNum(a['revenue']));
      if (primary != 0) return primary;
      return readNum(b['revenue']).compareTo(readNum(a['revenue']));
    });
    for (final cat in _categoryBreakdown) {
      final items = cat['items'];
      if (items is List) {
        items.sort((a, b) {
          final primary = _sortByQty
              ? readNum(b['qty']).compareTo(readNum(a['qty']))
              : readNum(b['revenue']).compareTo(readNum(a['revenue']));
          if (primary != 0) return primary;
          return readNum(b['revenue']).compareTo(readNum(a['revenue']));
        });
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _fetchReport();
  }

  (DateTime, DateTime) _computeBounds() {
    switch (_filterMode) {
      case _AnalyticsFilterMode.singleDate:
        final d = _selectedSingleDate;
        return (
          DateTime(d.year, d.month, d.day, 0, 0, 0),
          DateTime(d.year, d.month, d.day, 23, 59, 59),
        );
      case _AnalyticsFilterMode.dateRange:
        final s = _selectedRange.start;
        final e = _selectedRange.end;
        return (
          DateTime(s.year, s.month, s.day, 0, 0, 0),
          DateTime(e.year, e.month, e.day, 23, 59, 59),
        );
      case _AnalyticsFilterMode.month:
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
      case _AnalyticsFilterMode.singleDate:
        final d = _selectedSingleDate;
        return '${d.day.toString().padLeft(2, '0')} ${months[d.month - 1]} ${d.year}';
      case _AnalyticsFilterMode.dateRange:
        final s = _selectedRange.start;
        final e = _selectedRange.end;
        return '${s.day} ${months[s.month - 1]} - ${e.day} ${months[e.month - 1]} ${e.year}';
      case _AnalyticsFilterMode.month:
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

  Future<void> _pickDateFilter() async {
    if (_filterMode == _AnalyticsFilterMode.singleDate) {
      final picked = await showDatePicker(
        context: context,
        initialDate: _selectedSingleDate,
        firstDate: DateTime(2023, 1, 1),
        lastDate: DateTime(2100, 12, 31),
      );
      if (picked != null && mounted) {
        setState(() => _selectedSingleDate = picked);
        _fetchReport();
      }
    } else if (_filterMode == _AnalyticsFilterMode.dateRange) {
      final picked = await showDateRangePicker(
        context: context,
        initialDateRange: _selectedRange,
        firstDate: DateTime(2023, 1, 1),
        lastDate: DateTime(2100, 12, 31),
      );
      if (picked != null && mounted) {
        setState(() => _selectedRange = picked);
        _fetchReport();
      }
    } else {
      final picked = await showDatePicker(
        context: context,
        initialDate: _selectedMonth,
        firstDate: DateTime(2023, 1, 1),
        lastDate: DateTime(2100, 12, 31),
        helpText: 'Select Any Date in Target Month',
      );
      if (picked != null && mounted) {
        setState(() => _selectedMonth = DateTime(picked.year, picked.month, 1));
        _fetchReport();
      }
    }
  }

  List _buildProductBreakdown(List history) {
    final Map<String, Map> map = {};
    for (final h in history) {
      final rawItems = h['items_detail'];
      if (rawItems is! List) continue;
      for (final raw in rawItems) {
        if (raw is! Map) continue;
        final status = (raw['status'] ?? '').toString().toUpperCase();
        if (status == 'CANCELLED') continue;

        final name = (raw['item_name'] ??
                raw['name'] ??
                raw['title'] ??
                raw['product_name'] ??
                raw['itemName'] ??
                '')
            .toString()
            .trim();
        if (name.isEmpty) continue;

        final qty = int.tryParse(
              (raw['qty'] ?? raw['quantity'] ?? raw['count'] ?? '1').toString(),
            ) ??
            1;
        final price = int.tryParse(
              (raw['price'] ?? raw['rate'] ?? raw['unit_price'] ?? '0').toString(),
            ) ??
            0;
        final rev = qty * price;

        final existing = map[name];
        if (existing == null) {
          map[name] = {
            'name': name,
            'qty': qty,
            'revenue': rev,
          };
        } else {
          existing['qty'] = (int.tryParse(existing['qty'].toString()) ?? 0) + qty;
          existing['revenue'] = (int.tryParse(existing['revenue'].toString()) ?? 0) + rev;
        }
      }
    }

    final list = map.values.toList();
    list.sort((a, b) {
      final qtyA = int.tryParse(a['qty'].toString()) ?? 0;
      final qtyB = int.tryParse(b['qty'].toString()) ?? 0;
      final qtyCmp = qtyB.compareTo(qtyA);
      if (qtyCmp != 0) return qtyCmp;
      final revA = int.tryParse(a['revenue'].toString()) ?? 0;
      final revB = int.tryParse(b['revenue'].toString()) ?? 0;
      return revB.compareTo(revA);
    });
    return list;
  }

  List _buildCategoryBreakdown(List history, Map<String, String> itemCategoryMap) {
    final Map<String, Map<String, dynamic>> catMap = {};
    for (final h in history) {
      final rawItems = h['items_detail'];
      if (rawItems is! List) continue;
      for (final raw in rawItems) {
        if (raw is! Map) continue;
        final status = (raw['status'] ?? '').toString().toUpperCase();
        if (status == 'CANCELLED') continue;

        final name = (raw['item_name'] ??
                raw['name'] ??
                raw['title'] ??
                raw['product_name'] ??
                raw['itemName'] ??
                '')
            .toString()
            .trim();
        if (name.isEmpty) continue;

        final qty = int.tryParse(
              (raw['qty'] ?? raw['quantity'] ?? raw['count'] ?? '1').toString(),
            ) ??
            1;
        final price = int.tryParse(
              (raw['price'] ?? raw['rate'] ?? raw['unit_price'] ?? '0').toString(),
            ) ??
            0;
        final rev = qty * price;

        String category = (raw['category'] ?? '').toString().trim();
        if (category.isEmpty) {
          category = itemCategoryMap[name.toLowerCase()] ?? '';
        }
        if (category.isEmpty) {
          category = name.toLowerCase().contains('water') ? 'Beverages' : 'Other';
        }

        final catEntry = catMap.putIfAbsent(category, () => {
              'category': category,
              'qty': 0,
              'revenue': 0,
              'itemsMap': <String, Map<String, dynamic>>{},
            });
        catEntry['qty'] = (catEntry['qty'] as int) + qty;
        catEntry['revenue'] = (catEntry['revenue'] as int) + rev;

        final itemsMap = catEntry['itemsMap'] as Map<String, Map<String, dynamic>>;
        final itemEntry = itemsMap.putIfAbsent(name, () => {
              'name': name,
              'qty': 0,
              'revenue': 0,
            });
        itemEntry['qty'] = (itemEntry['qty'] as int) + qty;
        itemEntry['revenue'] = (itemEntry['revenue'] as int) + rev;
      }
    }

    final result = catMap.values.map((c) {
      final items = (c['itemsMap'] as Map<String, Map<String, dynamic>>).values.toList();
      items.sort((a, b) {
        final revCmp = (b['revenue'] as int).compareTo(a['revenue'] as int);
        return revCmp != 0 ? revCmp : (b['qty'] as int).compareTo(a['qty'] as int);
      });
      return {
        'category': c['category'],
        'qty': c['qty'],
        'revenue': c['revenue'],
        'items': items,
      };
    }).toList();

    result.sort((a, b) {
      final revCmp = (b['revenue'] as int).compareTo(a['revenue'] as int);
      return revCmp != 0 ? revCmp : (b['qty'] as int).compareTo(a['qty'] as int);
    });
    return result;
  }

  void _showCategoryItemsDialog(Map cat) {
    final String categoryName = (cat['category'] ?? 'Category').toString();
    final int totalQty = int.tryParse(cat['qty'].toString()) ?? 0;
    final int totalRev = int.tryParse(cat['revenue'].toString()) ?? 0;
    final List items = List.from(cat['items'] ?? const []);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    categoryName,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${items.length} items  •  Qty: $totalQty  •  ₹$totalRev',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => Navigator.pop(ctx),
              icon: const Icon(Icons.close, size: 20),
            ),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 420),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: items.length,
              separatorBuilder: (_, _) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
              itemBuilder: (_, idx) {
                final item = items[idx];
                final qty = int.tryParse(item['qty'].toString()) ?? 0;
                final rev = int.tryParse(item['revenue'].toString()) ?? 0;
                final avgPrice = qty > 0 ? (rev / qty).round() : 0;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: idx == 0 ? const Color(0xFF4318FF) : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '#${idx + 1}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: idx == 0 ? Colors.white : const Color(0xFF475569),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item['name'].toString(),
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                            ),
                            Text(
                              'Qty: $qty  •  Avg: ₹$avgPrice',
                              style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '₹$rev',
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFF059669)),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _fetchReport() async {
    final (start, end) = _computeBounds();
    final hasCached = _cds.getCachedAnalytics(startDate: start, endDate: end) != null;
    if (!hasCached) {
      setState(() {
        _isLoading = true;
        _showingFallbackAll = false;
      });
    } else {
      _showingFallbackAll = false;
    }
    try {
      final data = await _cds.fetchAnalytics(
        startDate: start,
        endDate: end,
      );

      var history = List.from(data['history'] ?? const []);
      var expenses = List.from(data['expenses'] ?? const []);

      if (history.isEmpty && expenses.isEmpty) {
        final fallbackRows = await _cds.client
            .from('order_history')
            .select()
            .order('created_at', ascending: false)
            .limit(200);
        if (fallbackRows.isNotEmpty) {
          history = fallbackRows.whereType().toList();
          _showingFallbackAll = true;
        }
      }

      int sales = 0;
      int cash = 0;
      int online = 0;

      for (final h in history) {
        final amt = int.tryParse(h['total_amount']?.toString() ?? '0') ?? 0;
        final mode = (h['payment_mode'] ?? '').toString();
        sales += amt;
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
      for (final e in expenses) {
        exps += int.tryParse(e['amount']?.toString() ?? '0') ?? 0;
      }

      final Map<String, String> itemCategoryMap = {};
      try {
        final menuRows = await _cds.client.from('menu_item').select();
        for (final m in menuRows) {
          final mName = (m['name'] ?? m['item_name'] ?? '').toString().trim().toLowerCase();
          final mCat = (m['category'] ?? '').toString().trim();
          if (mName.isNotEmpty && mCat.isNotEmpty) {
            itemCategoryMap[mName] = mCat;
          }
        }
      } catch (_) {}

      final products = _buildProductBreakdown(history);
      final categories = _buildCategoryBreakdown(history, itemCategoryMap);
      int soldQtySum = 0;
      for (final p in products) {
        soldQtySum += int.tryParse(p['qty'].toString()) ?? 0;
      }

      if (!mounted) return;
      setState(() {
        _historyList = history;
        _expensesList = expenses;
        _totalSales = sales;
        _totalExpenses = exps;
        _cashSales = cash;
        _onlineSales = online;
        _totalSoldQty = soldQtySum;
        _productBreakdown = products;
        _categoryBreakdown = categories;
        _applyBreakdownSort();
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Analytics Error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _modeChip(String label, _AnalyticsFilterMode mode) {
    final selected = _filterMode == mode;
    return InkWell(
      onTap: () {
        setState(() => _filterMode = mode);
        _fetchReport();
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF4318FF) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? const Color(0xFF4318FF) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : const Color(0xFF334155),
          ),
        ),
      ),
    );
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
                                            _fetchReport();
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
                                              _fetchReport();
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
    final int netProfit = _totalSales - _totalExpenses;
    final topProduct = _productBreakdown.isNotEmpty ? _productBreakdown.first : null;

    return Container(
      color: const Color(0xFFF8FAFC),
      child: RefreshIndicator(
        onRefresh: _fetchReport,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Analytics',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                        letterSpacing: -0.4,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Sales, payment modes & item performance (highest to lowest)',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: IconButton(
                    icon: const Icon(Icons.refresh_rounded, color: Color(0xFF4318FF), size: 20),
                    onPressed: _fetchReport,
                    tooltip: 'Refresh',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Filter Toolbar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _modeChip('Single Date', _AnalyticsFilterMode.singleDate),
                  _modeChip('Date Range', _AnalyticsFilterMode.dateRange),
                  _modeChip('Month', _AnalyticsFilterMode.month),
                  const SizedBox(width: 4),
                  OutlinedButton.icon(
                    onPressed: _pickDateFilter,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF0F172A),
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.calendar_today_rounded, size: 15, color: Color(0xFF4318FF)),
                    label: Text(
                      _filterLabel(),
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),

            if (_showingFallbackAll)
              Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Text(
                  'Selected period (${_filterLabel()}) mein koi order nahi mila—recent orders dikhaye ja rahe hain.',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF92400E)),
                ),
              ),

            const SizedBox(height: 18),

            if (_isLoading)
              const Padding(
                padding: EdgeInsets.all(48),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth > 760;
                  return GridView.count(
                    crossAxisCount: isWide ? 3 : 1,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    childAspectRatio: isWide ? 2.8 : 3.4,
                    children: [
                      _summaryCard(
                        label: 'TOTAL SALES',
                        value: '₹$_totalSales',
                        sub: '${_historyList.length} bills • $_totalSoldQty qty',
                        accent: const Color(0xFF059669),
                        badgeBg: const Color(0xFFECFDF5),
                      ),
                      _summaryCard(
                        label: 'CASH / ONLINE',
                        value: '₹$_cashSales  /  ₹$_onlineSales',
                        sub: 'Payment mode split',
                        accent: const Color(0xFF4318FF),
                        badgeBg: const Color(0xFFEEF2FF),
                      ),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: _showExpensesDetailDialog,
                          child: _summaryCard(
                            label: 'NET BALANCE',
                            value: '₹$netProfit',
                            sub: 'Expenses: ₹$_totalExpenses • Tap details',
                            accent: netProfit >= 0 ? const Color(0xFF0F172A) : const Color(0xFFDC2626),
                            badgeBg: netProfit >= 0 ? const Color(0xFFF1F5F9) : const Color(0xFFFEF2F2),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),

              const SizedBox(height: 18),

              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: _showExpensesDetailDialog,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    margin: const EdgeInsets.only(bottom: 18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFFEE2E2)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.payments_outlined, color: Color(0xFFEF4444), size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Total Expenses (${_expensesList.length} entries)',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF1E293B)),
                              ),
                              const SizedBox(height: 2),
                              const Text(
                                'Tap for full expense details, category summary, merchant & staff',
                                style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '₹$_totalExpenses',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFFEF4444)),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8)),
                      ],
                    ),
                  ),
                ),
              ),

              if (topProduct != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFC7D2FE)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEEF2FF),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.emoji_events_rounded, color: Color(0xFF4318FF), size: 22),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'TOP SELLING ITEM',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF4318FF),
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              topProduct['name'].toString(),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '₹${topProduct['revenue']}',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF059669),
                            ),
                          ),
                          Text(
                            '${topProduct['qty']} qty sold',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Category-wise Sales Breakdown',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '(${_categoryBreakdown.length})',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: () {
                            if (!_sortByQty) return;
                            setState(() {
                              _sortByQty = false;
                              _applyBreakdownSort();
                            });
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: !_sortByQty ? Colors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '₹ Revenue',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: !_sortByQty
                                    ? const Color(0xFF059669)
                                    : const Color(0xFF475569),
                              ),
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () {
                            if (_sortByQty) return;
                            setState(() {
                              _sortByQty = true;
                              _applyBreakdownSort();
                            });
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: _sortByQty ? Colors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '# Quantity',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: _sortByQty
                                    ? const Color(0xFF4318FF)
                                    : const Color(0xFF475569),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              if (_categoryBreakdown.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: const Center(
                    child: Text(
                      'Is period ke orders mein category-wise detail nahi mili.',
                      style: TextStyle(color: Color(0xFF64748B)),
                    ),
                  ),
                )
              else
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _categoryBreakdown.length,
                    separatorBuilder: (_, _) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                    itemBuilder: (context, idx) {
                      final rank = idx + 1;
                      final cat = _categoryBreakdown[idx];
                      final qty = int.tryParse(cat['qty'].toString()) ?? 0;
                      final rev = int.tryParse(cat['revenue'].toString()) ?? 0;
                      final itemCount = (cat['items'] as List).length;

                      return InkWell(
                        onTap: () => _showCategoryItemsDialog(cat),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          child: Row(
                            children: [
                              Container(
                                width: 30,
                                height: 30,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: rank == 1 ? const Color(0xFF4318FF) : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '#$rank',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: rank == 1 ? Colors.white : const Color(0xFF475569),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      cat['category'].toString(),
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _sortByQty
                                          ? '$itemCount items   •   Sales: ₹$rev   •   Tap for details'
                                          : '$itemCount items   •   Qty Sold: $qty   •   Tap for details',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: _sortByQty
                                      ? const Color(0xFFEEF2FF)
                                      : const Color(0xFFECFDF5),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  _sortByQty ? '$qty qty' : '₹$rev',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: _sortByQty
                                        ? const Color(0xFF4318FF)
                                        : const Color(0xFF059669),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(Icons.chevron_right, size: 18, color: Color(0xFF94A3B8)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _summaryCard({
    required String label,
    required String value,
    required String sub,
    required Color accent,
    required Color badgeBg,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF64748B),
                  letterSpacing: 0.5,
                ),
              ),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
              ),
            ],
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: accent,
              letterSpacing: -0.3,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            sub,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Color(0xFF64748B),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
