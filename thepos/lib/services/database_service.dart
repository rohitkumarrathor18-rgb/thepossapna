// File: lib/services/database_service.dart
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CDSEngine {
  static final CDSEngine instance = CDSEngine._internal();
  CDSEngine._internal();

  final SupabaseClient client = Supabase.instance.client;

  Future<List<Map<String, dynamic>>> fetchAll(dynamic queryBuilder) async {
    List<Map<String, dynamic>> allData = [];
    int offset = 0;
    const int limit = 1000;
    while (true) {
      final response = await queryBuilder.range(offset, offset + limit - 1);
      allData.addAll(List<Map<String, dynamic>>.from(response));
      if ((response as List).length < limit) break;
      offset += limit;
    }
    return allData;
  }

  // --- STREAMS ---
  Stream<List<Map<String, dynamic>>> streamMenu() => client.from('menu_item').stream(primaryKey: ['id']).order('category').order('price', ascending: true);
  
  Stream<List<Map<String, dynamic>>> streamActiveOrders() {
    return client.from('orders').stream(primaryKey: ['id']).order('created_at').map((orders) => orders.where((o) => o['status'] != 'COMPLETED').toList());
  }

  Stream<List<Map<String, dynamic>>> streamKitchens() => client.from('kitchens').stream(primaryKey: ['id']).order('kitchen_name');
  Stream<List<Map<String, dynamic>>> streamZones() => client.from('zones').stream(primaryKey: ['id']).order('zone_name');
  Stream<List<Map<String, dynamic>>> streamInventory() => client.from('inventory').stream(primaryKey: ['id']).order('item_name');
  Stream<List<Map<String, dynamic>>> streamStaffAccounts() => client.from('staff_accounts').stream(primaryKey: ['id']).order('role');

  Stream<List<Map<String, dynamic>>> streamTables() {
    return client.from('tables').stream(primaryKey: ['id']).map((tables) {
      final sortedTables = List<Map<String, dynamic>>.from(tables);
      sortedTables.sort((a, b) {
        String nameA = a['table_name'].toString();
        String nameB = b['table_name'].toString();
        int numA = int.tryParse(nameA.replaceAll(RegExp(r'[^0-9]'), '')) ?? 999999;
        int numB = int.tryParse(nameB.replaceAll(RegExp(r'[^0-9]'), '')) ?? 999999;
        if (numA != numB) return numA.compareTo(numB);
        return nameA.compareTo(nameB);
      });
      return sortedTables;
    });
  }

  // --- ORDER MANAGEMENT (POS) ---
  Future<void> sendKOT({required String orderType, required List<Map<String, dynamic>> items, required int totalAmount, String staffName = ''}) async {
    final existing = await client.from('orders').select().eq('order_type', orderType).neq('status', 'COMPLETED').maybeSingle();

    if (existing != null) {
      List<dynamic> currentItems = existing['items_detail'] ?? [];
      currentItems.addAll(items);
      int newTotal = (existing['total_amount'] as int) + totalAmount;
      await client.from('orders').update({'items_detail': currentItems, 'total_amount': newTotal, 'status': 'KOT_SENT'}).eq('id', existing['id']);
    } else {
      await client.from('orders').insert({
        'order_type': orderType, 'status': 'KOT_SENT', 'total_amount': totalAmount,
        'items_detail': items, 'is_paid': false, 'paid_amount': 0, 'payment_mode': 'None', 'staff_name': staffName, 'created_at': DateTime.now().toUtc().toIso8601String()
      });
    }
  }

  Future<void> finalizeAndSaveOrder({required String orderType}) async {
    final order = await client.from('orders').select().eq('order_type', orderType).neq('status', 'COMPLETED').maybeSingle();
    if (order != null) {
      // 🔥 Yahan hum payment details ko order_history mein bhej rahe hain
      await client.from('order_history').insert({
        'order_type': order['order_type'], 
        'items_detail': order['items_detail'], 
        'total_amount': order['total_amount'],
        'paid_amount': order['paid_amount'] ?? order['total_amount'], 
        'payment_mode': order['payment_mode'] ?? 'Cash', 
        'staff_name': order['staff_name'], 
        'created_at': order['created_at'], 
        'completed_at': DateTime.now().toIso8601String()
      });
      await client.from('orders').update({'status': 'COMPLETED', 'is_paid': true}).eq('id', order['id']);
    }
  }

  Future<void> markOrderPaid(int orderId) async => await client.from('orders').update({'is_paid': true}).eq('id', orderId);
  Future<void> markTableDone(String orderType) async => await client.from('orders').update({'status': 'BILL_REQUESTED'}).eq('order_type', orderType).neq('status', 'COMPLETED');
  Future<void> transferTable(String currentTable, String newTable) async => await client.from('orders').update({'order_type': newTable.trim()}).eq('order_type', currentTable).neq('status', 'COMPLETED');

  Future<void> cancelOrderItem(int orderId, List<dynamic> currentItems, int index, int currentTotal) async {
    currentItems[index]['status'] = 'CANCELLED';
    bool allCancelled = true;
    for (var item in currentItems) {
      if (item['status'] != 'CANCELLED') {
        allCancelled = false;
      }
    }
    if (allCancelled) {
      await client.from('orders').delete().eq('id', orderId);
    } else {
      await client.from('orders').update({'items_detail': currentItems, 'total_amount': currentTotal}).eq('id', orderId);
    }
  }

  Future<void> updateOrderItemQuantity(int orderId, List<dynamic> currentItems, int index, int newQty) async {
    if (newQty <= 0) {
      currentItems[index]['status'] = 'CANCELLED';
    } else {
      currentItems[index]['qty'] = newQty;
    }
    
    int newTotal = 0; 
    bool allCancelled = true;
    
    for (var item in currentItems) {
      if (item['status'] != 'CANCELLED') {
        allCancelled = false;
        newTotal += (int.parse(item['price'].toString()) * int.parse(item['qty'].toString()));
      }
    }
    
    if (allCancelled) {
      await client.from('orders').delete().eq('id', orderId);
    } else {
      await client.from('orders').update({'items_detail': currentItems, 'total_amount': newTotal}).eq('id', orderId);
    }
  }

  Future<void> updateKitchenItemStatus(int orderId, List<dynamic> allItems, int itemIndex, String newStatus, int currentTotal, String currentOrderStatus) async {
    allItems[itemIndex]['status'] = newStatus;
    int newTotal = currentTotal;
    if (newStatus == 'CANCELLED') {
      int price = int.parse(allItems[itemIndex]['price'].toString());
      int qty = int.parse(allItems[itemIndex]['qty'].toString());
      newTotal -= (price * qty);
    }
    await _evaluateOrderStatusAndSave(orderId, allItems, newTotal, currentOrderStatus);
  }

  Future<void> _evaluateOrderStatusAndSave(int orderId, List<dynamic> items, int totalAmount, String currentOrderStatus) async {
    bool allDone = true; 
    bool allCancelled = true;
    for (var item in items) {
      if (item['status'] != 'CANCELLED') {
        allCancelled = false;
      }
      if (item['status'] != 'READY' && item['status'] != 'CANCELLED') {
        allDone = false;
      }
    }
    String orderStatus = currentOrderStatus;
    if (orderStatus != 'BILL_REQUESTED') {
      if (allCancelled) {
        orderStatus = 'COMPLETED';
      } else if (allDone) {
        orderStatus = 'FOOD_READY';
      } else {
        orderStatus = 'KOT_SENT';
      }
    }
    await client.from('orders').update({'items_detail': items, 'total_amount': totalAmount, 'status': orderStatus}).eq('id', orderId);
  }
  
  // --- ADMIN & EDITOR ---
  Future<void> toggleItemAvailability(int id, bool isAvail) async => await client.from('menu_item').update({'is_available': isAvail}).eq('id', id);
  Future<void> addMenuItem(String name, String category, int price, String kitchenName) async => await client.from('menu_item').insert({'item_name': name.trim(), 'category': category.trim(), 'price': price, 'kitchen_name': kitchenName.trim(), 'is_available': true});
  Future<void> updateMenuItem(int id, String name, String category, int price, String kitchenName) async => await client.from('menu_item').update({'item_name': name.trim(), 'category': category.trim(), 'price': price, 'kitchen_name': kitchenName.trim()}).eq('id', id);
  Future<void> deleteMenuItem(int id) async => await client.from('menu_item').delete().eq('id', id);
  
  Future<void> bulkUpdatePrices({required bool isPercentage, required double value, required bool isIncrease}) async {
    final items = await client.from('menu_item').select();
    for(var item in items) {
      double currentPrice = double.parse(item['price'].toString());
      double change = isPercentage ? (currentPrice * (value / 100)) : value;
      double newPrice = isIncrease ? (currentPrice + change) : (currentPrice - change);
      if(newPrice < 0) newPrice = 0;
      await client.from('menu_item').update({'price': newPrice.round()}).eq('id', item['id']);
    }
  }

  Future<void> addKitchen(String name) async => await client.from('kitchens').insert({'kitchen_name': name.trim()});
  Future<void> deleteKitchen(int id) async => await client.from('kitchens').delete().eq('id', id);
  Future<void> addZone(String name) async => await client.from('zones').insert({'zone_name': name.trim()});
  Future<void> deleteZone(int id) async => await client.from('zones').delete().eq('id', id);
  Future<void> updateZone(int id, String oldName, String newName) async {
    await client.from('zones').update({'zone_name': newName.trim()}).eq('id', id);
    await client.from('tables').update({'zone_name': newName.trim()}).eq('zone_name', oldName);
  }

  Future<void> addTable(String name, String zoneName) async => await client.from('tables').insert({'table_name': name.trim(), 'zone_name': zoneName.trim()});
  
  Future<void> bulkAddTables(String prefix, int startNum, int endNum, String zoneName) async {
    List<Map<String, dynamic>> tablesToInsert = [];
    for (int i = startNum; i <= endNum; i++) {
      tablesToInsert.add({'table_name': '$prefix$i'.trim(), 'zone_name': zoneName.trim()});
    }
    await client.from('tables').insert(tablesToInsert);
  }

  Future<void> updateTable(int id, String newName) async => await client.from('tables').update({'table_name': newName.trim()}).eq('id', id);
  Future<void> deleteTable(int id) async => await client.from('tables').delete().eq('id', id);

  Future<void> addInventoryItem(String name, double qty, String unit) async => await client.from('inventory').insert({'item_name': name.trim(), 'quantity': qty, 'unit': unit.trim()});
  Future<void> updateInventoryQty(int id, double newQty) async => await client.from('inventory').update({'quantity': newQty}).eq('id', id);
  Future<void> deleteInventoryItem(int id) async => await client.from('inventory').delete().eq('id', id);

  Future<void> addStaffAccount(String username, String pin, String role, String assignedSection) async {
    await client.from('staff_accounts').insert({'username': username.trim().toUpperCase(), 'pin': pin.trim(), 'role': role.trim(), 'assigned_section': assignedSection.trim(), 'is_active': true});
  }
  Future<void> updateStaffPin(int id, String newPin) async => await client.from('staff_accounts').update({'pin': newPin.trim()}).eq('id', id);
  Future<void> toggleStaffStatus(int id, bool isActive) async => await client.from('staff_accounts').update({'is_active': isActive}).eq('id', id);
  Future<void> deleteStaffAccount(int id) async => await client.from('staff_accounts').delete().eq('id', id);

  Future<void> addCustomer(String name, String phone) async {
    if (phone.isEmpty) return;
    try { await client.from('customers').upsert({'phone': phone.trim(), 'name': name.trim(), 'last_visit': DateTime.now().toUtc().toIso8601String()}, onConflict: 'phone'); } catch (e) { debugPrint("Customer save error: $e"); }
  }

  Future<Map<String, dynamic>> getShopSettings() async {
    try {
      final response = await client.from('shop_settings').select().limit(1).maybeSingle();
      return response ?? {'shop_name': 'MY RESTAURANT', 'address': 'Update in Settings', 'phone': ''};
    } catch (e) {
      return {'shop_name': 'MY RESTAURANT', 'address': 'Update in Settings', 'phone': ''};
    }
  }

  Future<void> updateShopSettings(String name, String address, String phone) async {
    final existing = await client.from('shop_settings').select().limit(1).maybeSingle();
    if (existing != null) {
      await client.from('shop_settings').update({'shop_name': name, 'address': address, 'phone': phone}).eq('id', existing['id']);
    } else {
      await client.from('shop_settings').insert({'shop_name': name, 'address': address, 'phone': phone});
    }
  }

  Future<Map<String, dynamic>> fetchAnalytics({DateTime? startDate, DateTime? endDate}) async {
    var query = client.from('order_history').select();
    var expQuery = client.from('merchant_ledger').select();

    if (startDate != null && endDate != null) {
      query = query.gte('completed_at', startDate.toIso8601String()).lte('completed_at', endDate.toIso8601String());
      expQuery = expQuery.gte('created_at', startDate.toIso8601String()).lte('created_at', endDate.toIso8601String());
    } else {
      DateTime now = DateTime.now();
      DateTime firstDayOfMonth = DateTime(now.year, now.month, 1);
      query = query.gte('completed_at', firstDayOfMonth.toIso8601String());
      expQuery = expQuery.gte('created_at', firstDayOfMonth.toIso8601String());
    }

    final history = await fetchAll(query.order('completed_at', ascending: false));
    final active = await client.from('orders').select().neq('status', 'COMPLETED');
    final expenses = await fetchAll(expQuery.order('created_at', ascending: false));

    return { 'history': history, 'active_history': active, 'expenses': expenses };
  }

  Future<void> addExpense(String title, String category, int amount, String merchantName) async {
    try {
      await client.from('merchant_ledger').insert({
        'title': title.trim(),
        'category': category.trim(),
        'amount': amount,
        'type': 'EXPENSE',
        'merchant_name': merchantName.trim(), 
        'created_at': DateTime.now().toIso8601String()
      });
    } catch (e) {
      debugPrint("Expense Add Error: $e");
      rethrow; 
    }
  }

  Future<void> purgeData({DateTime? start, DateTime? end, bool wipeAll = false}) async {
    if (wipeAll) {
      await client.from('orders').delete().neq('id', -1);
      await client.from('order_history').delete().neq('id', -1);
      await client.from('merchant_ledger').delete().neq('id', -1);
    } else if (start != null && end != null) {
      String startTime = start.toIso8601String();
      String endTime = end.toIso8601String();
      await client.from('orders').delete().gte('created_at', startTime).lte('created_at', endTime);
      await client.from('order_history').delete().gte('completed_at', startTime).lte('completed_at', endTime);
      await client.from('merchant_ledger').delete().gte('created_at', startTime).lte('created_at', endTime);
    }
  }
}