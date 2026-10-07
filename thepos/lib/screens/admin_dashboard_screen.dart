// File: lib/screens/admin_dashboard_screen.dart
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import '../services/database_service.dart';
import '../utils/helpers.dart';
import 'splash_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});
  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final CDSEngine _cds = CDSEngine.instance;
  int _selectedIndex = 0;
  
  String _menuSearchQuery = '';
  String _selectedMenuCategory = 'All';
  String? _activeZoneFilter;
  DateTime? _liveDateFilter;

  void _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('saved_role'); 
    await prefs.remove('saved_username'); 
    await prefs.remove('saved_section');
    if (!mounted) { return; }
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const StaffLoginScreen()));
  }

  void _showOrderDetailsDialog(Map<String, dynamic> order) {
    final items = order['items_detail'] ?? [];
    String time = order['completed_at'] != null ? formatToAMPM(order['completed_at']) : '--:--';
    String date = order['completed_at'] != null ? DateFormat('dd MMM yyyy').format(DateTime.parse(order['completed_at']).toLocal()) : '--/--/----';
    String payMode = order['payment_mode'] ?? 'Unknown';

    showDialog(
      context: context,
      builder: (c) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          width: 500, height: MediaQuery.of(context).size.height * 0.75,
          padding: const EdgeInsets.all(0),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(20), 
                decoration: const BoxDecoration(color: Color(0xFF1E293B), borderRadius: BorderRadius.vertical(top: Radius.circular(20))), 
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween, 
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start, 
                        children: [
                          Text('Order: ${order['order_type']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 20), overflow: TextOverflow.ellipsis), 
                          const SizedBox(height: 4), 
                          Text('$date • $time • Via $payMode', style: const TextStyle(color: Colors.grey, fontSize: 12))
                        ]
                      )
                    ), 
                    IconButton(icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.pop(c))
                  ]
                )
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.all(20), itemCount: items.length, separatorBuilder: (c, i) => Divider(color: Colors.grey.shade200, height: 24),
                  itemBuilder: (ctx, i) {
                    final item = items[i]; 
                    if (item['status'] == 'CANCELLED') { return const SizedBox(); }
                    int price = int.tryParse(item['price'].toString()) ?? 0; 
                    int qty = int.tryParse(item['qty'].toString()) ?? 0; 
                    int itemTotal = price * qty;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start, 
                      children: [
                        Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: const Color(0xFFEEF2FF), borderRadius: BorderRadius.circular(8)), child: Text('${qty}x', style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF4318FF)))), 
                        const SizedBox(width: 16), 
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start, 
                            children: [
                              Text(item['item_name'].toString(), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF1E293B))), 
                              if (item['note'] != null && item['note'].toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Note: ${item['note']}', style: const TextStyle(color: Colors.red, fontSize: 12, fontStyle: FontStyle.italic))), 
                              const SizedBox(height: 4), 
                              Text('₹$price per unit', style: const TextStyle(color: Color(0xFF64748B), fontSize: 12))
                            ]
                          )
                        ), 
                        Text('₹$itemTotal', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Color(0xFF1E293B)))
                      ]
                    );
                  }
                )
              ),
              Container(
                padding: const EdgeInsets.all(24), decoration: BoxDecoration(color: const Color(0xFFF8FAFC), border: Border(top: BorderSide(color: Colors.grey.shade200)), borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20))),
                child: Column(
                  mainAxisSize: MainAxisSize.min, 
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween, 
                      children: [
                        const Text('Total Amount Paid', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF64748B))), 
                        Text('₹${order['total_amount']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 28, color: Color(0xFF05CD99)))
                      ]
                    ), 
                    const SizedBox(height: 20), 
                    Row(
                      children: [
                        Expanded(child: OutlinedButton.icon(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close, color: Colors.grey), label: const Text('CLOSE', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)), style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))))), 
                        const SizedBox(width: 12), 
                        Expanded(flex: 2, child: ElevatedButton.icon(onPressed: () { Navigator.pop(c); showProfessionalTopNotification(context, 'Command Sent', 'Receipt sent to thermal printer.', Icons.print, Colors.green); }, icon: const Icon(Icons.print, color: Colors.white), label: const Text('REPRINT RECEIPT', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, letterSpacing: 1)), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E293B), padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)))))
                      ]
                    )
                  ]
                )
              )
            ]
          )
        )
      )
    );
  }

  void _showActiveOrdersDialog(List<Map<String, dynamic>> allActive, bool isTakeaway) {
    final orders = allActive.where((o) => o['order_type'].toString().startsWith('Takeaway') == isTakeaway).toList();
    showDialog(
      context: context, 
      builder: (c) => AlertDialog(
        backgroundColor: const Color(0xFFF8FAFC), 
        title: Text(isTakeaway ? 'Live Parcels (Takeaways)' : 'Live Dine-In Tables', style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1E293B))), 
        content: SizedBox(
          width: 600, height: 500, 
          child: orders.isEmpty 
            ? const Center(child: Text('No active orders right now.', style: TextStyle(color: Colors.grey, fontSize: 16))) 
            : ListView.builder(
                itemCount: orders.length, 
                itemBuilder: (ctx, i) { 
                  final order = orders[i]; 
                  final items = order['items_detail'] ?? []; 
                  return Card(
                    margin: const EdgeInsets.only(bottom: 12), elevation: 0, color: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)), 
                    child: ExpansionTile(
                      shape: const Border(), 
                      title: Text(order['order_type'].toString(), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF1E293B))), 
                      subtitle: Text('Current Bill: ₹${order['total_amount']} • Items: ${items.length}', style: const TextStyle(color: Colors.orange, fontWeight: FontWeight.bold)), 
                      children: items.map<Widget>((item) { 
                        if (item['status'] == 'CANCELLED') { return const SizedBox(); } 
                        return Container(
                          decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.grey.shade100))), 
                          child: ListTile(
                            leading: Text('${item['qty']}x', style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.grey)), 
                            title: Text(item['item_name'].toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)), 
                            trailing: Text('₹${int.parse(item['price'].toString()) * int.parse(item['qty'].toString())}', style: const TextStyle(fontWeight: FontWeight.bold))
                          )
                        ); 
                      }).toList()
                    )
                  ); 
                }
              )
        ), 
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close', style: TextStyle(fontWeight: FontWeight.bold)))]
      )
    );
  }

  void _showAdvancedDeleteDialog() {
    String deleteType = 'Wipe All'; DateTimeRange? rangeToDelete; DateTime? specificMonth;
    showDialog(
      context: context, 
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setStateSB) { 
          return AlertDialog(
            backgroundColor: Colors.white, title: const Text('⚠️ Advanced Data Deletion', style: TextStyle(color: Colors.red, fontWeight: FontWeight.w900)), 
            content: SizedBox(
              width: double.maxFinite, 
              child: Column(
                mainAxisSize: MainAxisSize.min, 
                children: [
                  const Text('Select what data you want to permanently delete from the cloud:', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.bold)), 
                  const SizedBox(height: 16), 
                  DropdownButtonFormField<String>(
                    isExpanded: true, initialValue: deleteType, 
                    decoration: InputDecoration(border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), 
                    items: ['Wipe All', 'Custom Date Range', 'Specific Month'].map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(fontWeight: FontWeight.bold)))).toList(), 
                    onChanged: (val) => setStateSB(() => deleteType = val!)
                  ), 
                  const SizedBox(height: 16), 
                  if (deleteType == 'Custom Date Range') 
                    ElevatedButton.icon(
                      onPressed: () async { 
                        final picked = await showDateRangePicker(context: context, firstDate: DateTime(2023), lastDate: DateTime.now()); 
                        if (picked != null) { setStateSB(() => rangeToDelete = picked); } 
                      }, 
                      icon: const Icon(Icons.date_range, color: Colors.white), 
                      label: Text(rangeToDelete == null ? 'Select Date Range' : '${rangeToDelete!.start.day}/${rangeToDelete!.start.month} - ${rangeToDelete!.end.day}/${rangeToDelete!.end.month}', style: const TextStyle(color: Colors.white)), 
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4318FF))
                    ), 
                  if (deleteType == 'Specific Month') 
                    ElevatedButton.icon(
                      onPressed: () async { 
                        final picked = await showDatePicker(context: context, initialDate: DateTime.now(), firstDate: DateTime(2023), lastDate: DateTime.now()); 
                        if (picked != null) { setStateSB(() => specificMonth = picked); } 
                      }, 
                      icon: const Icon(Icons.calendar_month, color: Colors.white), 
                      label: Text(specificMonth == null ? 'Select Any Day in Month' : '${specificMonth!.month}/${specificMonth!.year}', style: const TextStyle(color: Colors.white)), 
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4318FF))
                    )
                ]
              )
            ), 
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel', style: TextStyle(color: Colors.grey))), 
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white), 
                onPressed: () async { 
                  DateTime? start; DateTime? end; bool wipeAll = false; 
                  if (deleteType == 'Wipe All') { 
                    wipeAll = true; 
                  } else if (deleteType == 'Custom Date Range' && rangeToDelete != null) { 
                    start = rangeToDelete!.start; end = DateTime(rangeToDelete!.end.year, rangeToDelete!.end.month, rangeToDelete!.end.day, 23, 59, 59); 
                  } else if (deleteType == 'Specific Month' && specificMonth != null) { 
                    start = DateTime(specificMonth!.year, specificMonth!.month, 1); end = DateTime(specificMonth!.year, specificMonth!.month + 1, 0, 23, 59, 59); 
                  } else { 
                    if (!mounted) { return; } 
                    showProfessionalTopNotification(context, 'Error', 'Please select valid dates!', Icons.error, Colors.red); 
                    return; 
                  } 
                  Navigator.pop(dialogContext); 
                  try { 
                    await _cds.purgeData(start: start, end: end, wipeAll: wipeAll); 
                    if (!mounted) { return; } 
                    setState(() {}); 
                    showProfessionalTopNotification(context, 'Success', 'Data Deleted Successfully!', Icons.check_circle, Colors.green); 
                  } catch (e) { 
                    if (!mounted) { return; } 
                    showProfessionalTopNotification(context, 'Error', e.toString(), Icons.error, Colors.red); 
                  } 
                }, 
                child: const Text('CONFIRM DELETE', style: TextStyle(fontWeight: FontWeight.w900))
              )
            ]
          ); 
        }
      )
    );
  }

  void _showAddMenuItemDialog(List<Map<String, dynamic>> availableKitchens, {Map<String, dynamic>? itemToEdit}) {
    if (availableKitchens.isEmpty) { 
      showProfessionalTopNotification(context, 'Error', 'Please add a Kitchen Station first!', Icons.error, Colors.red); 
      return; 
    }
    String name = itemToEdit != null ? itemToEdit['item_name'] : ''; 
    String cat = itemToEdit != null ? itemToEdit['category'] ?? 'Main' : 'Main'; 
    String price = itemToEdit != null ? itemToEdit['price'].toString() : ''; 
    String selectedKitchen = itemToEdit != null && availableKitchens.any((k) => k['kitchen_name'] == itemToEdit['kitchen_name']) ? itemToEdit['kitchen_name'] : availableKitchens.first['kitchen_name'].toString();
    
    showDialog(
      context: context, 
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setStateSB) { 
          return AlertDialog(
            backgroundColor: Colors.white, 
            title: Text(itemToEdit != null ? 'Edit Menu Item' : 'Add Menu Item', style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1E293B))), 
            content: SizedBox(
              width: double.maxFinite, 
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min, 
                  children: [
                    TextFormField(initialValue: name, decoration: InputDecoration(labelText: 'Item Name', prefixIcon: const Icon(Icons.fastfood), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), onChanged: (val) => name = val), 
                    const SizedBox(height: 12), 
                    TextFormField(initialValue: cat, decoration: InputDecoration(labelText: 'Category', prefixIcon: const Icon(Icons.category), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), onChanged: (val) => cat = val), 
                    const SizedBox(height: 12), 
                    TextFormField(initialValue: price, decoration: InputDecoration(labelText: 'Price (₹)', prefixIcon: const Icon(Icons.currency_rupee), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), keyboardType: TextInputType.number, onChanged: (val) => price = val), 
                    const SizedBox(height: 16), 
                    DropdownButtonFormField<String>(
                      isExpanded: true, value: selectedKitchen, 
                      decoration: InputDecoration(labelText: 'Route to Kitchen', prefixIcon: const Icon(Icons.soup_kitchen), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), 
                      items: availableKitchens.map((k) => DropdownMenuItem(value: k['kitchen_name'].toString(), child: Text(k['kitchen_name'].toString(), overflow: TextOverflow.ellipsis))).toList(), 
                      onChanged: (val) => setStateSB(() => selectedKitchen = val!)
                    )
                  ]
                )
              )
            ), 
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel', style: TextStyle(color: Colors.grey))), 
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4318FF), foregroundColor: Colors.white), 
                onPressed: () async { 
                  if (name.isNotEmpty && price.isNotEmpty) { 
                    final nav = Navigator.of(dialogContext); nav.pop(); 
                    try { 
                      if (itemToEdit != null) { 
                        await _cds.updateMenuItem(itemToEdit['id'], name, cat, int.parse(price), selectedKitchen); 
                        if (!mounted) { return; } 
                        showProfessionalTopNotification(context, 'Success', 'Item Updated!', Icons.check_circle, Colors.green); 
                      } else { 
                        await _cds.addMenuItem(name, cat, int.parse(price), selectedKitchen); 
                        if (!mounted) { return; } 
                        showProfessionalTopNotification(context, 'Success', 'Item Added!', Icons.check_circle, Colors.green); 
                      } 
                    } catch (e) { 
                      if (!mounted) { return; } 
                      showProfessionalTopNotification(context, 'Error', e.toString(), Icons.error, Colors.red); 
                    } 
                  } 
                }, 
                child: Text(itemToEdit != null ? 'Update Item' : 'Save Item', style: const TextStyle(fontWeight: FontWeight.bold))
              )
            ]
          ); 
        }
      )
    );
  }

  void _showBulkPriceUpdateDialog() {
    bool isPercentage = false; bool isIncrease = true; String valueStr = '';
    showDialog(
      context: context, 
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setStateSB) { 
          return AlertDialog(
            backgroundColor: Colors.white, 
            title: const Text('Bulk Price Update', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1E293B))), 
            content: SizedBox(
              width: double.maxFinite, 
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min, 
                  children: [
                    Row(
                      children: [
                        Expanded(child: InkWell(onTap: () => setStateSB(() => isPercentage = false), child: Container(padding: const EdgeInsets.symmetric(vertical: 10), alignment: Alignment.center, decoration: BoxDecoration(color: !isPercentage ? const Color(0xFF4318FF) : const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(8)), child: Text('Amount (₹)', style: TextStyle(color: !isPercentage ? Colors.white : Colors.grey, fontWeight: FontWeight.bold))))), 
                        const SizedBox(width: 10), 
                        Expanded(child: InkWell(onTap: () => setStateSB(() => isPercentage = true), child: Container(padding: const EdgeInsets.symmetric(vertical: 10), alignment: Alignment.center, decoration: BoxDecoration(color: isPercentage ? const Color(0xFF4318FF) : const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(8)), child: Text('Percentage (%)', style: TextStyle(color: isPercentage ? Colors.white : Colors.grey, fontWeight: FontWeight.bold))))), 
                      ]
                    ), 
                    const SizedBox(height: 12), 
                    Row(
                      children: [
                        Expanded(child: InkWell(onTap: () => setStateSB(() => isIncrease = true), child: Container(padding: const EdgeInsets.symmetric(vertical: 10), alignment: Alignment.center, decoration: BoxDecoration(color: isIncrease ? Colors.green : const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(8)), child: Text('Increase (+)', style: TextStyle(color: isIncrease ? Colors.white : Colors.grey, fontWeight: FontWeight.bold))))), 
                        const SizedBox(width: 10), 
                        Expanded(child: InkWell(onTap: () => setStateSB(() => isIncrease = false), child: Container(padding: const EdgeInsets.symmetric(vertical: 10), alignment: Alignment.center, decoration: BoxDecoration(color: !isIncrease ? Colors.red : const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(8)), child: Text('Decrease (-)', style: TextStyle(color: !isIncrease ? Colors.white : Colors.grey, fontWeight: FontWeight.bold))))), 
                      ]
                    ), 
                    const SizedBox(height: 20), 
                    TextField(decoration: InputDecoration(labelText: isPercentage ? 'Value in % (e.g. 10)' : 'Value in ₹ (e.g. 10)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), keyboardType: TextInputType.number, onChanged: (val) => valueStr = val)
                  ]
                )
              )
            ), 
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel', style: TextStyle(color: Colors.grey))), 
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: isIncrease ? Colors.green : Colors.red, foregroundColor: Colors.white), 
                onPressed: () async { 
                  if (valueStr.isNotEmpty) { 
                    final nav = Navigator.of(dialogContext); nav.pop(); 
                    try { 
                      await _cds.bulkUpdatePrices(isPercentage: isPercentage, value: double.parse(valueStr), isIncrease: isIncrease); 
                      if (!mounted) { return; } 
                      showProfessionalTopNotification(context, 'Success', 'All Prices Updated!', Icons.check_circle, Colors.green); 
                    } catch (e) { 
                      if (!mounted) { return; } 
                      showProfessionalTopNotification(context, 'Error', e.toString(), Icons.error, Colors.red); 
                    } 
                  } 
                }, 
                child: const Text('APPLY TO ALL', style: TextStyle(fontWeight: FontWeight.bold))
              )
            ]
          ); 
        }
      )
    );
  }

  void _showAddDialog({required String title, required String fieldLabel, required Future<void> Function(String) onSave}) {
    String name = '';
    showDialog(
      context: context, 
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white, title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1E293B))), 
        content: SizedBox(width: double.maxFinite, child: TextField(autofocus: true, decoration: InputDecoration(labelText: fieldLabel, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), onChanged: (val) => name = val)), 
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')), 
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4318FF), foregroundColor: Colors.white), 
            onPressed: () async { 
              if (name.isNotEmpty) { 
                Navigator.pop(dialogContext); 
                try { 
                  await onSave(name); 
                  if (!mounted) { return; } 
                  showProfessionalTopNotification(context, 'Success', 'Saved Successfully!', Icons.check_circle, Colors.green); 
                } catch (e) { 
                  if (!mounted) { return; } 
                  showProfessionalTopNotification(context, 'Error', e.toString(), Icons.error, Colors.red); 
                } 
              } 
            }, 
            child: const Text('Save')
          )
        ]
      )
    );
  }
  
  void _showEditDialog({required String title, required String currentName, required Future<void> Function(String) onUpdate}) {
    String name = currentName;
    showDialog(
      context: context, 
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white, title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1E293B))), 
        content: SizedBox(width: double.maxFinite, child: TextFormField(initialValue: currentName, decoration: InputDecoration(labelText: 'New Name', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), onChanged: (val) => name = val)), 
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')), 
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4318FF), foregroundColor: Colors.white), 
            onPressed: () async { 
              if (name.isNotEmpty && name != currentName) { 
                Navigator.pop(dialogContext); 
                try { 
                  await onUpdate(name); 
                  if (!mounted) { return; } 
                  showProfessionalTopNotification(context, 'Success', 'Updated Successfully!', Icons.check_circle, Colors.green); 
                } catch (e) { 
                  if (!mounted) { return; } 
                  showProfessionalTopNotification(context, 'Error', e.toString(), Icons.error, Colors.red); 
                } 
              } else { 
                Navigator.pop(dialogContext); 
              } 
            }, 
            child: const Text('Update')
          )
        ]
      )
    );
  }

  void _showAddTableDialog(List<Map<String, dynamic>> availableZones) {
    if (availableZones.isEmpty) { 
      showProfessionalTopNotification(context, 'Error', 'Please add a Zone first!', Icons.error, Colors.red); 
      return; 
    }
    bool isBulk = false; String singleName = ''; String bulkPrefix = 'Table '; String startNumStr = '1'; String endNumStr = '10';
    String selectedZone = _activeZoneFilter != null && availableZones.any((z) => z['zone_name'] == _activeZoneFilter) ? _activeZoneFilter! : availableZones.first['zone_name'].toString();
    showDialog(
      context: context, 
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setStateSB) { 
          return AlertDialog(
            backgroundColor: Colors.white, title: const Text('Add Table(s)', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1E293B))), 
            content: SizedBox(
              width: double.maxFinite, 
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min, 
                  children: [
                    DropdownButtonFormField<String>(isExpanded: true, value: selectedZone, decoration: InputDecoration(labelText: 'Target Zone', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), items: availableZones.map((z) => DropdownMenuItem(value: z['zone_name'].toString(), child: Text(z['zone_name'].toString(), overflow: TextOverflow.ellipsis))).toList(), onChanged: (val) => setStateSB(() => selectedZone = val!)), 
                    const SizedBox(height: 20), 
                    Row(
                      children: [
                        Expanded(child: InkWell(onTap: () => setStateSB(() => isBulk = false), child: Container(padding: const EdgeInsets.symmetric(vertical: 12), alignment: Alignment.center, decoration: BoxDecoration(color: !isBulk ? const Color(0xFF4318FF) : const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(8)), child: Text('Single Table', style: TextStyle(color: !isBulk ? Colors.white : Colors.grey, fontWeight: FontWeight.bold))))), 
                        const SizedBox(width: 10), 
                        Expanded(child: InkWell(onTap: () => setStateSB(() => isBulk = true), child: Container(padding: const EdgeInsets.symmetric(vertical: 12), alignment: Alignment.center, decoration: BoxDecoration(color: isBulk ? const Color(0xFF4318FF) : const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(8)), child: Text('Bulk Generator', style: TextStyle(color: isBulk ? Colors.white : Colors.grey, fontWeight: FontWeight.bold))))) 
                      ] 
                    ), 
                    const SizedBox(height: 16), 
                    if (!isBulk) 
                      TextField(decoration: InputDecoration(labelText: 'Table Name (e.g. T1)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), onChanged: (val) => singleName = val) 
                    else 
                      Row(
                        children: [
                          Expanded(flex: 2, child: TextFormField(initialValue: bulkPrefix, decoration: InputDecoration(labelText: 'Prefix (e.g. Table)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), onChanged: (val) => bulkPrefix = val)), 
                          const SizedBox(width: 10), 
                          Expanded(flex: 1, child: TextFormField(initialValue: startNumStr, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Start', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), onChanged: (val) => startNumStr = val)), 
                          const SizedBox(width: 10), 
                          Expanded(flex: 1, child: TextFormField(initialValue: endNumStr, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'End', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), onChanged: (val) => endNumStr = val))
                        ] 
                      ) 
                  ] 
                )
              )
            ), 
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel', style: TextStyle(color: Colors.grey))), 
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF05CD99), foregroundColor: Colors.white), 
                onPressed: () async { 
                  final nav = Navigator.of(dialogContext); 
                  try { 
                    if (!isBulk && singleName.isNotEmpty) { 
                      nav.pop(); 
                      await _cds.addTable(singleName, selectedZone); 
                      if (!mounted) { return; } 
                      showProfessionalTopNotification(context, 'Success', 'Table Added!', Icons.check_circle, Colors.green); 
                    } else if (isBulk) { 
                      int start = int.tryParse(startNumStr) ?? 0; 
                      int end = int.tryParse(endNumStr) ?? 0; 
                      if (start > 0 && end >= start) { 
                        nav.pop(); 
                        await _cds.bulkAddTables(bulkPrefix, start, end, selectedZone); 
                        if (!mounted) { return; } 
                        showProfessionalTopNotification(context, 'Success', 'Tables Generated Successfully!', Icons.check_circle, Colors.green); 
                      } else { 
                        if (!mounted) { return; } 
                        showProfessionalTopNotification(context, 'Error', 'Invalid Numbers!', Icons.error, Colors.red); 
                      } 
                    } 
                  } catch (e) { 
                    if (!mounted) { return; } 
                    showProfessionalTopNotification(context, 'Error', e.toString(), Icons.error, Colors.red); 
                  } 
                }, 
                child: const Text('Generate Tables', style: TextStyle(fontWeight: FontWeight.bold))
              )
            ]
          ); 
        }
      )
    );
  }

  void _showAddInventoryDialog() {
    String name = ''; String qtyStr = ''; String unit = 'Kg';
    showDialog(
      context: context, 
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setStateSB) { 
          return AlertDialog(
            backgroundColor: Colors.white, title: const Text('Add Raw Material', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1E293B))), 
            content: SizedBox(
              width: double.maxFinite, 
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min, 
                  children: [
                    TextField(decoration: InputDecoration(labelText: 'Ingredient Name', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), onChanged: (val) => name = val), 
                    const SizedBox(height: 12), 
                    Row(
                      children: [
                        Expanded(flex: 2, child: TextField(decoration: InputDecoration(labelText: 'Current Qty', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), keyboardType: TextInputType.number, onChanged: (val) => qtyStr = val)), 
                        const SizedBox(width: 10), 
                        Expanded(flex: 1, child: DropdownButtonFormField<String>(isExpanded: true, value: unit, decoration: InputDecoration(border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), items: ['Kg', 'Ltr', 'Pkt', 'Pcs', 'Gm'].map((u) => DropdownMenuItem(value: u, child: Text(u, overflow: TextOverflow.ellipsis))).toList(), onChanged: (val) => setStateSB(() => unit = val!)))
                      ]
                    )
                  ]
                )
              )
            ), 
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel', style: TextStyle(color: Colors.grey))), 
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4318FF), foregroundColor: Colors.white), 
                onPressed: () async { 
                  if (name.isNotEmpty && qtyStr.isNotEmpty) { 
                    final nav = Navigator.of(dialogContext); nav.pop(); 
                    try { 
                      await _cds.addInventoryItem(name, double.parse(qtyStr), unit); 
                      if (!mounted) { return; } 
                      showProfessionalTopNotification(context, 'Success', 'Stock Added!', Icons.check_circle, Colors.green); 
                    } catch (e) { 
                      if (!mounted) { return; } 
                      showProfessionalTopNotification(context, 'Error', e.toString(), Icons.error, Colors.red); 
                    } 
                  } 
                }, 
                child: const Text('Save Stock', style: TextStyle(fontWeight: FontWeight.bold))
              )
            ]
          ); 
        }
      )
    );
  }
  
  void _showUpdateStockDialog(int id, String name, double currentQty, String unit) {
    String qtyStr = currentQty.toString();
    showDialog(
      context: context, 
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white, title: Text('Update Stock: $name', style: const TextStyle(fontWeight: FontWeight.bold)), 
        content: SizedBox(width: double.maxFinite, child: TextField(autofocus: true, decoration: InputDecoration(labelText: 'New Quantity ($unit)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), keyboardType: TextInputType.number, controller: TextEditingController(text: qtyStr), onChanged: (val) => qtyStr = val)), 
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')), 
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF97316), foregroundColor: Colors.white), 
            onPressed: () async { 
              if (qtyStr.isNotEmpty) { 
                final nav = Navigator.of(dialogContext); nav.pop(); 
                try { 
                  await _cds.updateInventoryQty(id, double.parse(qtyStr)); 
                  if (!mounted) { return; } 
                  showProfessionalTopNotification(context, 'Success', 'Stock Updated!', Icons.check_circle, Colors.green); 
                } catch (e) { 
                  if (!mounted) { return; } 
                  showProfessionalTopNotification(context, 'Error', e.toString(), Icons.error, Colors.red); 
                } 
              } 
            }, 
            child: const Text('Update Qty')
          )
        ]
      )
    );
  }

  void _showAddStaffDialog(List<Map<String, dynamic>> availableKitchens) {
    String username = ''; String pin = ''; String role = 'WAITER'; String assignedSection = 'ALL_STATIONS';
    List<String> sectionOptions = ['ALL_STATIONS']; 
    for (Map<String, dynamic> k in availableKitchens) { 
      sectionOptions.add(k['kitchen_name'].toString()); 
    }
    
    List<String> roleOptions = ['WAITER', 'COUNTER', 'KITCHEN'];

    showDialog(
      context: context, 
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setStateSB) { 
          return AlertDialog(
            backgroundColor: Colors.white, title: const Text('Add Staff', style: TextStyle(fontWeight: FontWeight.w900)), 
            content: SizedBox(
              width: double.maxFinite, 
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min, 
                  children: [
                    TextField(decoration: InputDecoration(labelText: 'Username', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), onChanged: (val) => username = val), 
                    const SizedBox(height: 12), 
                    TextField(decoration: InputDecoration(labelText: 'PIN', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), onChanged: (val) => pin = val), 
                    const SizedBox(height: 16), 
                    DropdownButtonFormField<String>(isExpanded: true, value: role, decoration: InputDecoration(labelText: 'Assign Role', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), items: roleOptions.map((r) => DropdownMenuItem(value: r, child: Text(r, overflow: TextOverflow.ellipsis))).toList(), onChanged: (val) => setStateSB(() { role = val!; })), 
                    const SizedBox(height: 12), 
                    if (role == 'KITCHEN') 
                      DropdownButtonFormField<String>(isExpanded: true, value: assignedSection, decoration: InputDecoration(labelText: 'Assign Station', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), items: sectionOptions.map((s) => DropdownMenuItem(value: s, child: Text(s, overflow: TextOverflow.ellipsis))).toList(), onChanged: (val) => setStateSB(() { assignedSection = val!; }))
                  ] 
                ) 
              )
            ), 
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')), 
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4318FF), foregroundColor: Colors.white), 
                onPressed: () async { 
                  if (username.trim().isNotEmpty && pin.trim().isNotEmpty) { 
                    Navigator.pop(dialogContext); 
                    try { 
                      await _cds.addStaffAccount(username, pin, role, role == 'KITCHEN' ? assignedSection : 'ALL_STATIONS'); 
                      if (!mounted) { return; } 
                      showProfessionalTopNotification(context, 'Success', 'Staff Added!', Icons.check_circle, Colors.green); 
                    } catch (e) { 
                      if (!mounted) { return; } 
                      showProfessionalTopNotification(context, 'Error', 'Error adding staff.', Icons.error, Colors.red); 
                    } 
                  } 
                }, 
                child: const Text('Create')
              )
            ]
          ); 
        }
      )
    );
  }

  void _showEditPinDialog(int staffId, String username) {
    String newPin = '';
    showDialog(
      context: context, 
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white, title: Text('Change PIN: $username', style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1E293B))), 
        content: SizedBox(width: double.maxFinite, child: TextField(autofocus: true, decoration: InputDecoration(labelText: 'New PIN / Password', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), onChanged: (val) => newPin = val)), 
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel', style: TextStyle(color: Colors.grey))), 
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange.shade600, foregroundColor: Colors.white), 
            onPressed: () async { 
              if (newPin.trim().isNotEmpty) { 
                Navigator.pop(dialogContext); 
                try { 
                  await _cds.updateStaffPin(staffId, newPin); 
                  if (!mounted) { return; } 
                  showProfessionalTopNotification(context, 'Success', 'PIN Updated Successfully!', Icons.check_circle, Colors.green); 
                } catch (e) { 
                  if (!mounted) { return; } 
                  showProfessionalTopNotification(context, 'Error', e.toString(), Icons.error, Colors.red); 
                } 
              } 
            }, 
            child: const Text('Update PIN', style: TextStyle(fontWeight: FontWeight.bold))
          )
        ]
      )
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = MediaQuery.of(context).size.width >= 900;
    
    Widget content;
    switch (_selectedIndex) {
      case 0: content = _buildLiveOperationalTab(); break;
      case 1: content = _buildEnhancedMenuTab(); break; 
      case 2: content = _buildKitchensTab(); break;
      case 3: content = _buildFloorPlanTab(); break;
      case 4: content = _buildInventoryTab(); break;
      case 5: content = _buildStaffTab(); break;
      case 6: content = const ShopSettingsTab(); break; 
      default: content = const Center(child: Text("Under Construction"));
    }

    final navigationDestinations = [
      const NavigationRailDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: Text('Live Dashboard')),
      const NavigationRailDestination(icon: Icon(Icons.restaurant_menu), selectedIcon: Icon(Icons.restaurant_menu), label: Text('Menu Manager')),
      const NavigationRailDestination(icon: Icon(Icons.soup_kitchen_outlined), selectedIcon: Icon(Icons.soup_kitchen), label: Text('Kitchen Stations')),
      const NavigationRailDestination(icon: Icon(Icons.table_bar_outlined), selectedIcon: Icon(Icons.table_bar), label: Text('Floor & Tables')),
      const NavigationRailDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2), label: Text('Inventory')),
      const NavigationRailDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: Text('Staff Accounts')),
      const NavigationRailDestination(icon: Icon(Icons.print_outlined), selectedIcon: Icon(Icons.print), label: Text('Receipt Settings')),
    ];

    if (isDesktop) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: Row(
          children: [
            NavigationRail(
              backgroundColor: Colors.white, elevation: 5, extended: true, minExtendedWidth: 240,
              selectedIndex: _selectedIndex,
              onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: TextButton.icon(
                  onPressed: () => Navigator.pop(context), 
                  icon: const Icon(Icons.arrow_back, color: Color(0xFF4318FF)), 
                  label: const Text('Back to POS', style: TextStyle(color: Color(0xFF4318FF), fontWeight: FontWeight.w900))
                ),
              ),
              selectedIconTheme: const IconThemeData(color: Color(0xFF4318FF)),
              selectedLabelTextStyle: const TextStyle(color: Color(0xFF4318FF), fontWeight: FontWeight.w900),
              unselectedLabelTextStyle: const TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.bold),
              destinations: navigationDestinations,
            ),
            Expanded(child: content)
          ]
        )
      );
    } else {
      return Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          backgroundColor: Colors.white, elevation: 1,
          leadingWidth: 130,
          leading: TextButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back, color: Color(0xFF4318FF), size: 16),
            label: const Text('Back', style: TextStyle(color: Color(0xFF4318FF), fontWeight: FontWeight.bold, fontSize: 13)),
          ),
          title: const Text('Admin Panel', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1E293B), fontSize: 18)),
          actions: [
            Builder(
              builder: (c) => IconButton(
                icon: const Icon(Icons.menu, color: Color(0xFF1E293B), size: 28),
                onPressed: () => Scaffold.of(c).openEndDrawer(),
              ),
            )
          ],
        ),
        endDrawer: Drawer(
          backgroundColor: Colors.white,
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.only(top: 60, bottom: 20, left: 20),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(colors: [Color(0xFF4318FF), Color(0xFF868CFF)], begin: Alignment.topLeft, end: Alignment.bottomRight)
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.admin_panel_settings, color: Colors.white, size: 40),
                    SizedBox(height: 12),
                    Text('Admin Menu', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  itemCount: navigationDestinations.length,
                  itemBuilder: (c, i) {
                    bool isSel = _selectedIndex == i;
                    return ListTile(
                      leading: Icon(isSel ? (navigationDestinations[i].selectedIcon as Icon).icon : (navigationDestinations[i].icon as Icon).icon, color: isSel ? const Color(0xFF4318FF) : Colors.grey.shade600),
                      title: Text((navigationDestinations[i].label as Text).data!, style: TextStyle(color: isSel ? const Color(0xFF4318FF) : Colors.grey.shade800, fontWeight: isSel ? FontWeight.w900 : FontWeight.bold)),
                      selected: isSel,
                      selectedTileColor: const Color(0xFFEEF2FF),
                      onTap: () {
                        setState(() => _selectedIndex = i);
                        Navigator.pop(context); 
                      },
                    );
                  }
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444), minimumSize: const Size(double.infinity, 50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  onPressed: _logout,
                  icon: const Icon(Icons.power_settings_new, color: Colors.white),
                  label: const Text('LOGOUT ADMIN', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              )
            ],
          ),
        ),
        body: content,
      );
    }
  }

  // ============================================================================
  // 🔥 TAB 1: LIVE OPERATIONAL DASHBOARD
  // ============================================================================
  Widget _buildLiveOperationalTab() {
    final DateTime targetDate = _liveDateFilter ?? DateTime.now();
    final String startOfDay = DateTime(targetDate.year, targetDate.month, targetDate.day).toIso8601String();
    final String endOfDay = DateTime(targetDate.year, targetDate.month, targetDate.day, 23, 59, 59).toIso8601String();
    
    bool isMobile = MediaQuery.of(context).size.width < 750;

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _cds.streamActiveOrders(),
      builder: (c, activeSnap) {
        if (activeSnap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        final activeOrders = activeSnap.data ?? [];
        int activeTables = activeOrders.where((o) => !o['order_type'].toString().startsWith('Takeaway')).length;
        int activeTakeaways = activeOrders.where((o) => o['order_type'].toString().startsWith('Takeaway')).length;

        return FutureBuilder<List<Map<String, dynamic>>>(
          future: _cds.fetchAll(_cds.client.from('order_history').select().gte('completed_at', startOfDay).lte('completed_at', endOfDay).order('completed_at', ascending: false)),
          builder: (c, historySnap) {
            if (historySnap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
            final todayHistory = historySnap.data ?? [];
            
            int totalRev = 0; 
            int totalCash = 0;
            int totalOnline = 0;
            int takeawayRev = 0; 
            int takeawayCount = 0;
            
            for (var o in todayHistory) { 
              int amt = int.tryParse(o['total_amount'].toString()) ?? 0;
              String mode = o['payment_mode']?.toString().toLowerCase() ?? '';
              
              totalRev += amt;
              
              if (mode == 'online' || mode == 'upi') {
                totalOnline += amt;
              } else {
                totalCash += amt;
              }
              
              if (o['order_type'].toString().startsWith('Takeaway')) {
                takeawayRev += amt;
                takeawayCount++;
              }
            }
            int completedCount = todayHistory.length;

            return SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  isMobile 
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Overall Business', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF1E293B))),
                        Text(DateFormat('EEEE, MMM d, yyyy').format(targetDate), style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.bold)),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8, runSpacing: 8,
                          children: [
                            ElevatedButton.icon(
                              onPressed: () async {
                                final picked = await showDatePicker(context: context, initialDate: targetDate, firstDate: DateTime(2023), lastDate: DateTime.now());
                                if (picked != null) { setState(() => _liveDateFilter = picked); }
                              }, 
                              icon: const Icon(Icons.date_range, color: Colors.white, size: 16), label: const Text('Filter Date', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4318FF))
                            ),
                            if (_liveDateFilter != null) IconButton(icon: const Icon(Icons.clear, color: Colors.red), onPressed: () => setState(() => _liveDateFilter = null)),
                            ElevatedButton.icon(onPressed: _showAdvancedDeleteDialog, icon: const Icon(Icons.delete_sweep, color: Colors.white, size: 16), label: const Text('FACTORY RESET', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444))),
                          ]
                        )
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Overall Business', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF1E293B))),
                            Text(DateFormat('EEEE, MMM d, yyyy').format(targetDate), style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.bold)),
                          ],
                        ),
                        Wrap(
                          spacing: 8, runSpacing: 8,
                          children: [
                            ElevatedButton.icon(
                              onPressed: () async {
                                final picked = await showDatePicker(context: context, initialDate: targetDate, firstDate: DateTime(2023), lastDate: DateTime.now());
                                if (picked != null) { setState(() => _liveDateFilter = picked); }
                              }, 
                              icon: const Icon(Icons.date_range, color: Colors.white, size: 16), label: const Text('Filter Date', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4318FF))
                            ),
                            if (_liveDateFilter != null) IconButton(icon: const Icon(Icons.clear, color: Colors.red), onPressed: () => setState(() => _liveDateFilter = null)),
                            ElevatedButton.icon(onPressed: _showAdvancedDeleteDialog, icon: const Icon(Icons.delete_sweep, color: Colors.white, size: 16), label: const Text('FACTORY RESET', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444))),
                          ]
                        )
                      ]
                    ),
                  const SizedBox(height: 16),
                  
                  Wrap(
                    spacing: 20, runSpacing: 20,
                    children: [
                      _buildDashboardCard('Total Revenue', '₹$totalRev', Icons.account_balance_wallet, const Color(0xFF05CD99), isMobile, false),
                      _buildDashboardCard('Cash Revenue', '₹$totalCash', Icons.payments, Colors.green.shade600, isMobile, false),
                      _buildDashboardCard('Online Revenue', '₹$totalOnline', Icons.qr_code_scanner, Colors.blue.shade600, isMobile, false),
                      _buildDashboardCard('Completed Bills', '$completedCount', Icons.receipt_long, const Color(0xFF4318FF), isMobile, false),
                      _buildDashboardCard('Active Tables', '$activeTables', Icons.table_restaurant, Colors.orange, isMobile, true, onTap: () => _showActiveOrdersDialog(activeOrders, false)),
                    ]
                  ),
                  const SizedBox(height: 32),

                  const Text('🥡 Takeaway Performance', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.orange)),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 20, runSpacing: 20,
                    children: [
                      _buildDashboardCard('Takeaway Revenue', '₹$takeawayRev', Icons.fastfood, Colors.orange, isMobile, false),
                      _buildDashboardCard('Takeaways Done', '$takeawayCount', Icons.shopping_bag, Colors.blue, isMobile, false),
                      _buildDashboardCard('Active Parcels', '$activeTakeaways', Icons.takeout_dining, Colors.redAccent, isMobile, true, onTap: () => _showActiveOrdersDialog(activeOrders, true)),
                    ]
                  ),
                  
                  const SizedBox(height: 40),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, runSpacing: 16,
                    children: [
                      const Text('Recent Completed Orders Feed', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF1E293B))),
                      ElevatedButton.icon(
                        onPressed: () {
                          Navigator.push(context, MaterialPageRoute(builder: (context) => const AdvancedGraphScreen()));
                        },
                        icon: const Icon(Icons.insights, color: Colors.white),
                        label: Text(isMobile ? 'Graph' : 'Advanced Analytics', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4318FF), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)))
                      )
                    ]
                  ),
                  const SizedBox(height: 16),
                  
                  if (todayHistory.isEmpty)
                    const Text("No completed orders for selected date.", style: TextStyle(color: Colors.grey, fontSize: 16))
                  else
                    ListView.builder(
                      shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), itemCount: todayHistory.length,
                      itemBuilder: (context, index) {
                        final order = todayHistory[index];
                        String time = order['completed_at'] != null ? formatToAMPM(order['completed_at']) : '--:--';
                        String date = order['completed_at'] != null ? DateFormat('dd/MM/yyyy').format(DateTime.parse(order['completed_at']).toLocal()) : '--/--/----';
                        bool isTakeaway = order['order_type'].toString().startsWith('Takeaway');
                        
                        return Card(
                          margin: const EdgeInsets.only(bottom: 12), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)), color: Colors.white,
                          child: ListTile(
                            onTap: () => _showOrderDetailsDialog(order),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                            leading: Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.orange.shade50, shape: BoxShape.circle), child: Icon(isTakeaway ? Icons.shopping_bag : Icons.table_restaurant, color: Colors.orange)),
                            title: Text(order['order_type'].toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF1E293B))),
                            subtitle: Padding(padding: const EdgeInsets.only(top: 4.0), child: Text('Date: $date - $time\nTap to view items', style: const TextStyle(color: Color(0xFF64748B), fontSize: 12))),
                            trailing: Text('₹${order['total_amount']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Colors.orange)),
                            isThreeLine: true,
                          )
                        );
                      }
                    )
                ]
              )
            );
          }
        );
      }
    );
  }

  Widget _buildDashboardCard(String title, String value, IconData icon, Color color, bool isMobile, bool showViewBadge, {VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: isMobile ? double.infinity : 280, padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: color.withValues(alpha: 0.2)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))]),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)), child: Icon(icon, color: color, size: 20)),
                if (showViewBadge) Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: Colors.orange, borderRadius: BorderRadius.circular(8)), child: const Text('VIEW', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)))
              ]
            ),
            const SizedBox(height: 20),
            Text(value, style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: color)),
            const SizedBox(height: 4),
            Text(title, style: const TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.bold, fontSize: 13)),
          ]
        )
      ),
    );
  }

  // ============================================================================
  // 🔥 TAB 2: ENHANCED MENU MANAGER
  // ============================================================================
  Widget _buildEnhancedMenuTab() {
    bool isMobile = MediaQuery.of(context).size.width < 700;
    int gridCols = isMobile ? 1 : (MediaQuery.of(context).size.width < 1100 ? 2 : 3);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.all(24.0),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, runSpacing: 16,
            children: [
              const Text('Menu Configuration', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 24, color: Color(0xFF1E293B))),
              Wrap(
                spacing: 12, runSpacing: 12,
                children: [
                  ElevatedButton.icon(onPressed: _showBulkPriceUpdateDialog, icon: const Icon(Icons.price_change, size: 16), label: const Text('Bulk Price', style: TextStyle(fontWeight: FontWeight.bold)), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF59E0B), foregroundColor: Colors.white)),
                  StreamBuilder<List<Map<String, dynamic>>>(stream: _cds.streamKitchens(), builder: (c, kSnap) => ElevatedButton.icon(onPressed: () => _showAddMenuItemDialog(kSnap.data ?? []), icon: const Icon(Icons.add, size: 16), label: const Text('Add Food', style: TextStyle(fontWeight: FontWeight.bold)), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4318FF), foregroundColor: Colors.white)))
                ]
              )
            ]
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: TextField(onChanged: (val) => setState(() => _menuSearchQuery = val.toLowerCase()), decoration: InputDecoration(hintText: 'Search food name or category...', prefixIcon: const Icon(Icons.search, color: Color(0xFF94A3B8)), fillColor: Colors.white, filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none))),
        ),
        const SizedBox(height: 20),
        
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: _cds.streamMenu(),
            builder: (c, snapshot) {
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
              final allItems = snapshot.data!;
              
              Set<String> cats = {'All'};
              for (var i in allItems) { cats.add(i['category']?.toString() ?? 'Main'); }
              List<String> categories = cats.toList();

              final filteredItems = allItems.where((item) {
                bool matchesCat = _selectedMenuCategory == 'All' || item['category'] == _selectedMenuCategory;
                bool matchesSearch = item['item_name'].toString().toLowerCase().contains(_menuSearchQuery) || (item['category'] ?? '').toString().toLowerCase().contains(_menuSearchQuery);
                return matchesCat && matchesSearch;
              }).toList();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 50,
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      scrollDirection: Axis.horizontal, itemCount: categories.length,
                      itemBuilder: (c, i) {
                        String cat = categories[i]; bool isSel = cat == _selectedMenuCategory;
                        return GestureDetector(
                          onTap: () => setState(() => _selectedMenuCategory = cat),
                          child: Container(
                            margin: const EdgeInsets.only(right: 12, bottom: 4), padding: const EdgeInsets.symmetric(horizontal: 20), alignment: Alignment.center,
                            decoration: BoxDecoration(color: isSel ? const Color(0xFF1E293B) : Colors.white, borderRadius: BorderRadius.circular(25), border: Border.all(color: isSel ? Colors.transparent : Colors.grey.shade300), boxShadow: isSel ? [BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 8)] : []),
                            child: Text(cat, style: TextStyle(color: isSel ? Colors.white : const Color(0xFF64748B), fontWeight: isSel ? FontWeight.w900 : FontWeight.bold))
                          )
                        );
                      }
                    )
                  ),
                  const SizedBox(height: 16),
                  
                  Expanded(
                    child: filteredItems.isEmpty 
                      ? const Center(child: Text("No items found.", style: TextStyle(color: Colors.grey, fontSize: 16)))
                      : GridView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: gridCols, crossAxisSpacing: 16, mainAxisSpacing: 16, childAspectRatio: isMobile ? 2.5 : 3.0),
                          itemCount: filteredItems.length,
                          itemBuilder: (c, i) {
                            final item = filteredItems[i]; bool isAvail = item['is_available'] == true;
                            return Container(
                              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: isAvail ? Colors.grey.shade200 : Colors.red.shade200), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 8, offset: const Offset(0, 4))]),
                              child: Row(
                                children: [
                                  Container(width: 8, decoration: BoxDecoration(color: isAvail ? const Color(0xFF05CD99) : Colors.redAccent, borderRadius: const BorderRadius.horizontal(left: Radius.circular(16)))),
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.all(16.0),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center,
                                              children: [
                                                Text(item['item_name'].toString(), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: isAvail ? const Color(0xFF1E293B) : Colors.grey, decoration: isAvail ? null : TextDecoration.lineThrough), overflow: TextOverflow.ellipsis),
                                                const SizedBox(height: 4),
                                                Text('₹${item['price']} • ${item['kitchen_name']}', style: const TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.bold, fontSize: 13)),
                                                if (!isAvail) Padding(padding: const EdgeInsets.only(top: 4), child: Text('OUT OF STOCK', style: TextStyle(color: Colors.red.shade700, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1)))
                                              ]
                                            )
                                          ),
                                          Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              Switch(value: isAvail, activeThumbColor: const Color(0xFF05CD99), inactiveThumbColor: Colors.redAccent, inactiveTrackColor: Colors.red.shade100, onChanged: (v) => _cds.toggleItemAvailability(item['id'], v)),
                                              Row(
                                                children: [
                                                  StreamBuilder<List<Map<String, dynamic>>>(stream: _cds.streamKitchens(), builder: (c, kSnap) => InkWell(onTap: () => _showAddMenuItemDialog(kSnap.data ?? [], itemToEdit: item), child: const Padding(padding: EdgeInsets.all(4.0), child: Icon(Icons.edit, color: Colors.blue, size: 18)))),
                                                  const SizedBox(width: 8),
                                                  InkWell(onTap: () => _cds.deleteMenuItem(item['id']), child: const Padding(padding: EdgeInsets.all(4.0), child: Icon(Icons.delete, color: Colors.redAccent, size: 18)))
                                                ]
                                              )
                                            ]
                                          )
                                        ]
                                      )
                                    )
                                  )
                                ]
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

  Widget _buildKitchensTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: double.infinity, child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, runSpacing: 16, children: [const Text('Kitchen Departments', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 24, color: Color(0xFF1E293B))), ElevatedButton.icon(onPressed: () => _showAddDialog(title: 'Add New Kitchen', fieldLabel: 'Kitchen Station Name', onSave: (val) => _cds.addKitchen(val)), icon: const Icon(Icons.add, size: 16), label: const Text('Add Station', style: TextStyle(fontWeight: FontWeight.bold)), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4318FF), foregroundColor: Colors.white))])),
          const SizedBox(height: 24),
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: _cds.streamKitchens(),
            builder: (c, snapshot) {
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator(color: Color(0xFF4318FF)));
              final items = snapshot.data!;
              if (items.isEmpty) return const Text("No stations added yet.", style: TextStyle(color: Colors.grey, fontSize: 16));
              return GridView.builder(
                shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: MediaQuery.of(context).size.width < 600 ? 1 : (MediaQuery.of(context).size.width < 1000 ? 2 : 3), crossAxisSpacing: 16, mainAxisSpacing: 16, childAspectRatio: 2.5),
                itemCount: items.length,
                itemBuilder: (c, i) {
                  final Map<String, dynamic> item = items[i];
                  return Card(elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Colors.grey.shade200)), color: Colors.white, child: Center(child: ListTile(leading: Container(padding: const EdgeInsets.all(12), decoration: const BoxDecoration(color: Color(0xFFEEF2FF), shape: BoxShape.circle), child: const Icon(Icons.soup_kitchen, color: Color(0xFF4318FF))), title: Text(item['kitchen_name'].toString(), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Color(0xFF1E293B))), trailing: IconButton(icon: const Icon(Icons.delete, color: Colors.redAccent), tooltip: 'Delete Station', onPressed: () => _cds.deleteKitchen(item['id'])))));
                }
              );
            }
          )
        ]
      )
    );
  }

  Widget _buildFloorPlanTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: double.infinity, child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, runSpacing: 16, children: [const Text('Floor Plan & Zones', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 24, color: Color(0xFF1E293B))), ElevatedButton.icon(onPressed: () => _showAddDialog(title: 'Add Floor/Zone', fieldLabel: 'Zone Name (e.g. AC Room)', onSave: (val) => _cds.addZone(val)), icon: const Icon(Icons.add, size: 16), label: const Text('Add Zone', style: TextStyle(fontWeight: FontWeight.bold)), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF05CD99), foregroundColor: Colors.white))])),
          const SizedBox(height: 24),
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: _cds.streamZones(),
            builder: (c, snapshot) {
              if (!snapshot.hasData) return const SizedBox();
              final zones = snapshot.data!;
              if (zones.isEmpty) return const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Text("No Zones added yet. Start by adding a zone.", style: TextStyle(color: Colors.grey, fontSize: 16)));
              if (_activeZoneFilter == null && zones.isNotEmpty) { WidgetsBinding.instance.addPostFrameCallback((_) { setState(() { _activeZoneFilter = zones.first['zone_name'].toString(); }); }); }
              return SizedBox(
                height: 60,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal, itemCount: zones.length,
                  itemBuilder: (c, i) {
                    final Map<String, dynamic> item = zones[i]; final zName = item['zone_name'].toString(); final isSel = _activeZoneFilter == zName;
                    return Container(
                      margin: const EdgeInsets.only(right: 12, bottom: 8),
                      child: InkWell(
                        onTap: () => setState(() => _activeZoneFilter = zName), borderRadius: BorderRadius.circular(30),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20), alignment: Alignment.center,
                          decoration: BoxDecoration(color: isSel ? const Color(0xFF1E293B) : Colors.white, borderRadius: BorderRadius.circular(30), border: Border.all(color: isSel ? Colors.transparent : Colors.grey.shade300), boxShadow: isSel ? [BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 8, offset: const Offset(0, 4))] : []),
                          child: Row(
                            children: [
                              Text(zName, style: TextStyle(color: isSel ? Colors.white : Colors.black87, fontWeight: isSel ? FontWeight.w900 : FontWeight.bold, fontSize: 15)),
                              const SizedBox(width: 12), InkWell(onTap: () => _showEditDialog(title: 'Edit Zone', currentName: zName, onUpdate: (newN) => _cds.updateZone(item['id'], zName, newN)), child: Icon(Icons.edit, size: 16, color: isSel ? Colors.white70 : Colors.grey)),
                              const SizedBox(width: 8), InkWell(onTap: () => _cds.deleteZone(item['id']), child: Icon(Icons.delete, size: 16, color: isSel ? Colors.redAccent : Colors.red.shade300))
                            ]
                          )
                        )
                      )
                    );
                  }
                )
              );
            }
          ),
          const SizedBox(height: 30), const Divider(color: Color(0xFFE2E8F0)), const SizedBox(height: 24),
          SizedBox(width: double.infinity, child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, runSpacing: 16, children: [Text('Tables in ${_activeZoneFilter ?? "Zone"}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20, color: Color(0xFF1E293B))), StreamBuilder<List<Map<String, dynamic>>>(stream: _cds.streamZones(), builder: (c, zSnap) => ElevatedButton.icon(onPressed: () => _showAddTableDialog(zSnap.data ?? []), icon: const Icon(Icons.add_box, size: 16), label: const Text('Add Tables', style: TextStyle(fontWeight: FontWeight.bold)), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4318FF), foregroundColor: Colors.white)))])),
          const SizedBox(height: 24),
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: _cds.streamTables(),
            builder: (c, snapshot) {
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
              final allTables = snapshot.data!; final filteredTables = allTables.where((t) => t['zone_name'] == _activeZoneFilter).toList();
              if (filteredTables.isEmpty) return Container(width: double.infinity, padding: const EdgeInsets.all(40), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.grey.shade200)), child: const Column(children: [Icon(Icons.table_bar, size: 60, color: Color(0xFFCBD5E1)), SizedBox(height: 16), Text("No Tables in this zone.", style: TextStyle(color: Color(0xFF64748B), fontSize: 18, fontWeight: FontWeight.bold))]));
              
              return GridView.builder(
                shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: MediaQuery.of(context).size.width < 600 ? 2 : (MediaQuery.of(context).size.width < 1000 ? 4 : 6), crossAxisSpacing: 20, mainAxisSpacing: 20, childAspectRatio: 1.1),
                itemCount: filteredTables.length,
                itemBuilder: (c, i) {
                  final Map<String, dynamic> item = filteredTables[i]; final tName = item['table_name'].toString();
                  return Container(
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade200)),
                    child: Stack(
                      children: [
                        Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.table_restaurant, color: Color(0xFF94A3B8), size: 36), const SizedBox(height: 12), Text(tName, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Color(0xFF1E293B)))])),
                        Positioned(top: 4, right: 4, child: Row(children: [InkWell(onTap: () => _showEditDialog(title: 'Edit Table Name', currentName: tName, onUpdate: (n) => _cds.updateTable(item['id'], n)), child: const Padding(padding: EdgeInsets.all(8.0), child: Icon(Icons.edit, size: 18, color: Colors.grey))), InkWell(onTap: () => _cds.deleteTable(item['id']), child: const Padding(padding: EdgeInsets.all(8.0), child: Icon(Icons.delete, size: 18, color: Colors.redAccent)))]))
                      ]
                    )
                  );
                }
              );
            }
          )
        ]
      )
    );
  }

  Widget _buildInventoryTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, runSpacing: 16, children: [const Text('Inventory Tracking', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 24, color: Color(0xFF1E293B))), ElevatedButton.icon(onPressed: _showAddInventoryDialog, icon: const Icon(Icons.add, size: 16), label: const Text('Add Raw Material', style: TextStyle(fontWeight: FontWeight.bold)), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4318FF), foregroundColor: Colors.white))]),
          const SizedBox(height: 24),
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: _cds.streamInventory(),
            builder: (c, snapshot) {
              if (snapshot.hasError) return const Center(child: Text('Error in inventory.', style: TextStyle(color: Colors.red)));
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator(color: Color(0xFF4318FF)));
              final items = snapshot.data!;
              if (items.isEmpty) return const Text("No inventory items added yet.", style: TextStyle(color: Colors.grey, fontSize: 16));
              
              return ListView.builder(
                shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), itemCount: items.length,
                itemBuilder: (c, i) {
                  final Map<String, dynamic> item = items[i]; double qty = double.tryParse(item['quantity'].toString()) ?? 0.0; String unit = item['unit'].toString(); bool isLowStock = qty <= 2;
                  
                  return Card(
                    elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: isLowStock ? Colors.red.shade200 : Colors.grey.shade200)), color: isLowStock ? Colors.red.shade50 : Colors.white, margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: isLowStock ? Colors.white : const Color(0xFFEEF2FF), shape: BoxShape.circle), child: Icon(Icons.inventory_2, color: isLowStock ? Colors.red : const Color(0xFF4318FF))),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item['item_name'].toString(), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: isLowStock ? Colors.red.shade900 : const Color(0xFF1E293B))),
                                    const SizedBox(height: 4),
                                    Text(isLowStock ? '⚠️ Low Stock Warning!' : 'In Stock', style: TextStyle(color: isLowStock ? Colors.red : const Color(0xFF05CD99), fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.only(top: 12),
                            decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.grey.shade200))),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), decoration: BoxDecoration(color: isLowStock ? Colors.white : const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(8)), child: Text('$qty $unit', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF1E293B)))),
                                Row(
                                  children: [
                                    IconButton(icon: const Icon(Icons.edit, color: Colors.blue), tooltip: 'Update Stock', onPressed: () => _showUpdateStockDialog(item['id'], item['item_name'], qty, unit)),
                                    IconButton(icon: const Icon(Icons.delete, color: Colors.redAccent), tooltip: 'Delete', onPressed: () => _cds.deleteInventoryItem(item['id']))
                                  ],
                                )
                              ],
                            ),
                          )
                        ],
                      ),
                    ),
                  );
                }
              );
            }
          )
        ]
      )
    );
  }

  Widget _buildStaffTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, runSpacing: 16, children: [const Text('Staff & Security', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 24, color: Color(0xFF1E293B))), StreamBuilder<List<Map<String, dynamic>>>(stream: _cds.streamKitchens(), builder: (c, kSnap) => ElevatedButton.icon(onPressed: () => _showAddStaffDialog(kSnap.data ?? []), icon: const Icon(Icons.person_add, size: 16), label: const Text('Add Staff'), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4318FF), foregroundColor: Colors.white)))]),
          const SizedBox(height: 24),
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: _cds.streamStaffAccounts(),
            builder: (c, snapshot) {
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
              final accounts = snapshot.data!;
              if (accounts.isEmpty) return const Text("No staff accounts found.", style: TextStyle(color: Colors.grey));
              
              return ListView.builder(
                shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), itemCount: accounts.length,
                itemBuilder: (c, i) {
                  final account = accounts[i]; bool isActive = account['is_active'] == true; bool isAdmin = account['role'] == 'ADMIN';
                  
                  return Card(
                    elevation: 0, margin: const EdgeInsets.only(bottom: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Colors.grey.shade200)), color: isActive ? Colors.white : const Color(0xFFFEF2F2),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: isAdmin ? Colors.orange.shade50 : const Color(0xFFF1F5F9), shape: BoxShape.circle), child: Icon(isAdmin ? Icons.admin_panel_settings : Icons.person, color: isAdmin ? Colors.orange : const Color(0xFF4318FF))),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${account['username']} (${account['role']})', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: isActive ? const Color(0xFF1E293B) : Colors.red)),
                                    const SizedBox(height: 4),
                                    Text('PIN: ${account['pin']}', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                                  ]
                                )
                              )
                            ]
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end, 
                            children: isAdmin 
                              ? [IconButton(icon: const Icon(Icons.password, color: Colors.blue), tooltip: 'Change PIN', onPressed: () => _showEditPinDialog(account['id'], account['username'])), const SizedBox(width: 8), const Text("MASTER ADMIN", style: TextStyle(color: Colors.orange, fontWeight: FontWeight.w900, fontSize: 12))] 
                              : [IconButton(icon: const Icon(Icons.password, color: Colors.blue), tooltip: 'Change PIN', onPressed: () => _showEditPinDialog(account['id'], account['username'])), Switch(value: isActive, activeThumbColor: const Color(0xFF05CD99), inactiveThumbColor: Colors.red, inactiveTrackColor: Colors.red.shade100, onChanged: (val) => _cds.toggleStaffStatus(account['id'], val)), IconButton(icon: const Icon(Icons.delete, color: Colors.redAccent), tooltip: 'Delete Account', onPressed: () => _cds.deleteStaffAccount(account['id']))]
                          )
                        ]
                      )
                    )
                  );
                }
              );
            }
          )
        ]
      )
    );
  }
}

class ShopSettingsTab extends StatefulWidget {
  const ShopSettingsTab({super.key});
  @override
  State<ShopSettingsTab> createState() => _ShopSettingsTabState();
}
class _ShopSettingsTabState extends State<ShopSettingsTab> {
  final CDSEngine _cds = CDSEngine.instance;
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _addressCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _upiCtrl = TextEditingController(); // 🔥 NEW UPI CONTROLLER

  bool _isLoading = true;
  
  @override
  void initState() { super.initState(); _loadSettings(); }
  
  Future<void> _loadSettings() async { 
    try { 
      final settings = await _cds.getShopSettings(); 
      final prefs = await SharedPreferences.getInstance(); // 🔥 LOAD LOCAL UPI
      
      _nameCtrl.text = settings['shop_name'] ?? ''; 
      _addressCtrl.text = settings['address'] ?? ''; 
      _phoneCtrl.text = settings['phone'] ?? ''; 
      _upiCtrl.text = prefs.getString('shop_upi_id') ?? ''; // 🔥 SET UPI IN UI

    } catch (e) { 
      debugPrint("Settings error: $e"); 
    } finally { 
      if (mounted) { setState(() { _isLoading = false; }); } 
    } 
  }
  
  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator(color: Color(0xFF4318FF)));
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Restaurant Receipt Settings', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 24, color: Color(0xFF1E293B))), 
          const SizedBox(height: 10), 
          const Text('These details will be printed on the customer receipt and used for fast payments.', style: TextStyle(color: Color(0xFF64748B), fontSize: 16)), 
          const SizedBox(height: 30),
          Container(
            padding: const EdgeInsets.all(32), 
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.grey.shade200)),
            child: Column(
              children: [
                TextField(controller: _nameCtrl, decoration: InputDecoration(labelText: 'Restaurant Name', prefixIcon: const Icon(Icons.storefront, color: Color(0xFF4318FF)), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC))), 
                const SizedBox(height: 20),
                TextField(controller: _addressCtrl, decoration: InputDecoration(labelText: 'Address', prefixIcon: const Icon(Icons.location_on, color: Color(0xFF4318FF)), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), maxLines: 3), 
                const SizedBox(height: 20),
                TextField(controller: _phoneCtrl, decoration: InputDecoration(labelText: 'Contact Number', prefixIcon: const Icon(Icons.phone, color: Color(0xFF4318FF)), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), keyboardType: TextInputType.phone), 
                const SizedBox(height: 20),
                // 🔥 UPI ID INPUT FIELD 🔥
                TextField(controller: _upiCtrl, decoration: InputDecoration(labelText: 'Merchant UPI ID (Optional for QR)', prefixIcon: const Icon(Icons.qr_code_scanner, color: Color(0xFF4318FF)), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC))), 
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity, height: 55, 
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF05CD99), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))), 
                    onPressed: () async { 
                      try { 
                        await _cds.updateShopSettings(_nameCtrl.text, _addressCtrl.text, _phoneCtrl.text); 
                        
                        // 🔥 SAVE UPI ID LOCALLY FOR FAST ACCESS 🔥
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setString('shop_upi_id', _upiCtrl.text.trim());

                        if (!mounted) { return; } 
                        showProfessionalTopNotification(context, 'Success', 'Settings Saved Successfully!', Icons.check_circle, Colors.green); 
                      } catch (e) { 
                        if (!mounted) { return; } 
                        showProfessionalTopNotification(context, 'Error', e.toString(), Icons.error, Colors.red); 
                      } 
                    }, 
                    icon: const Icon(Icons.save), 
                    label: const Text('SAVE SETTINGS', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, letterSpacing: 1.5))
                  )
                )
              ]
            )
          )
        ]
      )
    );
  }
}

class AdvancedGraphScreen extends StatefulWidget {
  const AdvancedGraphScreen({super.key});
  @override
  State<AdvancedGraphScreen> createState() => _AdvancedGraphScreenState();
}

class _AdvancedGraphScreenState extends State<AdvancedGraphScreen> {
  final CDSEngine _cds = CDSEngine.instance;
  DateTimeRange? _selectedDateRange;
  int _refreshKey = 0; 

  String _formatDateTime(String isoTime) {
    try {
      DateTime dt = DateTime.parse(isoTime).toLocal();
      return '${dt.day.toString().padLeft(2,'0')}/${dt.month.toString().padLeft(2,'0')}/${dt.year} - ${formatToAMPM(isoTime)}';
    } catch (e) { return '--/--/----'; }
  }

  void _showAddExpenseDialog() {
    String title = ''; 
    String category = 'Inventory / Raw Material'; 
    String amountStr = '';
    String merchantName = '';

    showDialog(
      context: context, 
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setStateSB) { 
          return AlertDialog(
            backgroundColor: Colors.white, 
            title: const Text('Add Business Expense', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1E293B))), 
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min, 
                  children: [
                    TextField(autofocus: true, decoration: InputDecoration(labelText: 'Expense Detail (e.g. Milk, Bill)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), onChanged: (val) => title = val), 
                    const SizedBox(height: 12), 
                    TextField(decoration: InputDecoration(labelText: 'Merchant / Vendor Name', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), onChanged: (val) => merchantName = val), 
                    const SizedBox(height: 12), 
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: category, 
                      decoration: InputDecoration(labelText: 'Category', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), 
                      items: ['Inventory / Raw Material', 'Staff Salary', 'Electricity / Rent', 'Maintenance', 'Other'].map((c) => DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis))).toList(), 
                      onChanged: (val) => setStateSB(() => category = val!)
                    ), 
                    const SizedBox(height: 12), 
                    TextField(keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Amount (₹)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8FAFC)), onChanged: (val) => amountStr = val)
                  ]
                ),
              ),
            ), 
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel', style: TextStyle(color: Colors.grey))), 
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444), foregroundColor: Colors.white), 
                onPressed: () async { 
                  if (title.isNotEmpty && amountStr.isNotEmpty && merchantName.isNotEmpty) { 
                    Navigator.pop(dialogContext); 
                    try {
                      await _cds.addExpense(title, category, int.parse(amountStr), merchantName); 
                      setState((){ _refreshKey++; }); 
                      if (!mounted) { return; } 
                      showProfessionalTopNotification(context, 'Success', 'Expense Added Successfully!', Icons.check_circle, Colors.green); 
                    } catch (e) {
                      if (!mounted) { return; } 
                      showProfessionalTopNotification(context, 'Error', e.toString(), Icons.error, Colors.red);
                    }
                  } else {
                    if (!mounted) { return; } 
                    showProfessionalTopNotification(context, 'Incomplete', 'Please fill all fields including Merchant Name!', Icons.warning, Colors.orange);
                  }
                }, 
                child: const Text('Add Expense', style: TextStyle(fontWeight: FontWeight.bold))
              )
            ]
          ); 
        }
      )
    ); 
  }

  Widget _buildSalesGraph(List<dynamic> historyData, bool isMobile) {
    if (historyData.isEmpty) return const Center(child: Text('No data for graph', style: TextStyle(color: Colors.grey)));
    
    Map<String, int> dailyRevenue = {};
    for (var o in historyData) {
      if (o['completed_at'] != null) {
        DateTime dt = DateTime.parse(o['completed_at']).toLocal();
        String dayKey = '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
        dailyRevenue[dayKey] = (dailyRevenue[dayKey] ?? 0) + (int.tryParse(o['total_amount'].toString()) ?? 0);
      }
    }

    if (dailyRevenue.isEmpty) return const Center(child: Text('Not enough data to draw graph.'));

    var sortedKeys = dailyRevenue.keys.toList()..sort();
    if (sortedKeys.length > 7) {
      sortedKeys = sortedKeys.sublist(sortedKeys.length - 7);
    }

    int maxRev = 0;
    for (var k in sortedKeys) { 
      if (dailyRevenue[k]! > maxRev) {
        maxRev = dailyRevenue[k]!; 
      }
    }
    if (maxRev == 0) { maxRev = 1; }

    double graphHeight = isMobile ? 150 : 250;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.grey.shade200), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 15, offset: const Offset(0, 5))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Revenue Trend (Last 7 Days)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1E293B))),
          const SizedBox(height: 24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: sortedKeys.map((dayKey) {
              int rev = dailyRevenue[dayKey]!;
              double barHeight = (rev / maxRev) * graphHeight;
              if (barHeight < 10 && rev > 0) { barHeight = 10; }
              
              return Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text('₹$rev', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF05CD99))),
                  const SizedBox(height: 4),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 500),
                    curve: Curves.easeOut,
                    width: isMobile ? 25 : 45,
                    height: barHeight,
                    decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF4318FF), Color(0xFF868CFF)], begin: Alignment.bottomCenter, end: Alignment.topCenter), borderRadius: BorderRadius.circular(6)),
                  ),
                  const SizedBox(height: 8),
                  Text(dayKey, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B)))
                ]
              );
            }).toList()
          )
        ]
      )
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isMobile = MediaQuery.of(context).size.width < 750;
    String dateLabel = _selectedDateRange == null ? 'All Time (Current Month)' : '${_selectedDateRange!.start.day}/${_selectedDateRange!.start.month} to ${_selectedDateRange!.end.day}/${_selectedDateRange!.end.month}';

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white, elevation: 1,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF4318FF)),
          onPressed: () => Navigator.pop(context), 
        ),
        title: const Text('Dashboard & Ledger', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1E293B))),
        actions: [
          TextButton.icon(onPressed: () async { final picked = await showDateRangePicker(context: context, firstDate: DateTime(2023), lastDate: DateTime.now()); if (picked != null) { setState(() => _selectedDateRange = picked); } }, icon: const Icon(Icons.date_range, color: Color(0xFF4318FF)), label: Text(dateLabel, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF4318FF)))),
          if (_selectedDateRange != null) IconButton(icon: const Icon(Icons.clear, color: Colors.red), onPressed: () => setState(() => _selectedDateRange = null)),
          const SizedBox(width: 10)
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        key: ValueKey(_refreshKey), 
        future: _cds.fetchAnalytics(startDate: _selectedDateRange?.start, endDate: _selectedDateRange?.end),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: Color(0xFF4318FF)));
          
          final Map<String, dynamic> data = snapshot.data ?? {};
          final List<dynamic> history = data['history'] ?? [];
          final List<dynamic> expensesList = data['expenses'] ?? [];

          int totalRevenue = 0;
          Map<String, int> itemQtyCount = {};
          Map<String, int> itemRevenueCount = {};

          for (var o in history) {
            totalRevenue += (int.tryParse(o['total_amount'].toString()) ?? 0);
            List<dynamic> items = o['items_detail'] ?? [];
            for (var item in items) {
              if (item['status'] != 'CANCELLED') {
                String name = item['item_name'].toString();
                int qty = int.tryParse(item['qty'].toString()) ?? 0;
                int price = int.tryParse(item['price'].toString()) ?? 0;
                itemQtyCount[name] = (itemQtyCount[name] ?? 0) + qty;
                itemRevenueCount[name] = (itemRevenueCount[name] ?? 0) + (price * qty);
              }
            }
          }

          int totalExpense = 0;
          for (var e in expensesList) {
            totalExpense += (int.tryParse(e['amount'].toString()) ?? 0);
          }
          int netProfit = totalRevenue - totalExpense;

          var sortedItems = itemQtyCount.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
          var topItems = sortedItems.take(5).toList();

          return SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 20, runSpacing: 20,
                  children: [
                    _buildStatCard('Gross Revenue', '₹$totalRevenue', const Color(0xFF05CD99), Icons.account_balance_wallet, isMobile),
                    _buildStatCard('Total Expenses', '₹$totalExpense', const Color(0xFFEF4444), Icons.money_off, isMobile),
                    _buildStatCard(netProfit >= 0 ? 'Net Profit' : 'Net Loss', '₹${netProfit.abs()}', netProfit >= 0 ? const Color(0xFF4318FF) : Colors.red, Icons.insights, isMobile),
                  ]
                ),
                const SizedBox(height: 40),
                
                _buildSalesGraph(history, isMobile),

                const SizedBox(height: 40),
                Wrap(
                  spacing: 20, runSpacing: 20,
                  children: [
                    SizedBox(
                      width: isMobile ? double.infinity : 400,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('🏆 Top Selling Products', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF1E293B))),
                          const SizedBox(height: 16),
                          if (topItems.isEmpty) const Text("No sales data available.", style: TextStyle(color: Colors.grey))
                          else Container(decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade200)), child: Column(children: List.generate(topItems.length, (index) { String itemName = topItems[index].key; int qtySold = topItems[index].value; int revGenerated = itemRevenueCount[itemName] ?? 0; Color medalColor = index == 0 ? Colors.amber : (index == 1 ? Colors.grey.shade400 : (index == 2 ? Colors.brown.shade400 : Colors.blue.shade100)); return ListTile(leading: CircleAvatar(backgroundColor: medalColor.withValues(alpha: 0.2), child: Text('#${index + 1}', style: TextStyle(color: medalColor == Colors.blue.shade100 ? Colors.blue : medalColor, fontWeight: FontWeight.w900))), title: Text(itemName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)), subtitle: Text('Sold: $qtySold units', style: const TextStyle(color: Color(0xFF64748B))), trailing: Text('₹$revGenerated', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: Color(0xFF05CD99)))); })))
                        ]
                      )
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('📉 Expense Ledger', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF1E293B))), ElevatedButton.icon(onPressed: _showAddExpenseDialog, icon: const Icon(Icons.add, size: 14), label: const Text('Add'), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444), foregroundColor: Colors.white))]),
                          const SizedBox(height: 16),
                          if (expensesList.isEmpty) const Text("No expenses recorded.", style: TextStyle(color: Colors.grey))
                          else ListView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), itemCount: expensesList.length, itemBuilder: (c, i) { final e = expensesList[i]; return Card(elevation: 0, color: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.red.shade100)), margin: const EdgeInsets.only(bottom: 8), child: ListTile(leading: const Icon(Icons.arrow_downward, color: Colors.redAccent), title: Text(e['title'].toString(), style: const TextStyle(fontWeight: FontWeight.bold)), subtitle: Text('${e['category']} • ${_formatDateTime(e['created_at'])}', style: const TextStyle(fontSize: 12)), trailing: Text('-₹${e['amount']}', style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w900, fontSize: 16)))); })
                        ]
                      )
                    )
                  ]
                )
              ]
            )
          );
        }
      )
    );
  }

  Widget _buildStatCard(String title, String value, Color iconColor, IconData icon, bool isMobile) {
    return Container(
      width: isMobile ? double.infinity : 280, padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.grey.shade200), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 15, offset: const Offset(0, 5))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: iconColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: iconColor, size: 24)),
          const SizedBox(height: 20),
          Text(value, style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: iconColor)),
          const SizedBox(height: 4),
          Text(title, style: const TextStyle(color: Color(0xFF1E293B), fontWeight: FontWeight.bold, fontSize: 15)),
        ]
      )
    );
  }
}