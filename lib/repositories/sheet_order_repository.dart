import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/sheet_order.dart';

abstract class SheetOrderRepository {
  Future<List<SheetOrder>> fetchOrders();
  Future<SheetOrder> createOrder(SheetOrder order);
  Future<SheetOrder> updateOrder(SheetOrder order);
  Future<void> deleteOrder(String id);
}

class SupabaseSheetOrderRepository implements SheetOrderRepository {
  SupabaseSheetOrderRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  static const String _ordersTable = 'sheet_orders';
  static const String _itemsTable = 'sheet_order_items';

  @override
  Future<List<SheetOrder>> fetchOrders() async {
    final orderRows = await _client
        .from(_ordersTable)
        .select()
        .order('order_date', ascending: false)
        .order('created_at', ascending: false);

    if (orderRows.isEmpty) return [];

    final orderIds =
        orderRows.map<String>((row) => row['id'].toString()).toList();
    final itemRows = await _client
        .from(_itemsTable)
        .select()
        .inFilter('order_id', orderIds)
        .order('line_no', ascending: true);

    final itemsByOrderId = <String, List<SheetOrderItem>>{};
    for (final raw in itemRows) {
      final item = SheetOrderItem.fromDbMap(Map<String, dynamic>.from(raw));
      final orderId = item.orderId;
      if (orderId != null) {
        itemsByOrderId.putIfAbsent(orderId, () => []).add(item);
      }
    }

    return orderRows.map<SheetOrder>((raw) {
      final map = Map<String, dynamic>.from(raw);
      final id = map['id']?.toString() ?? '';
      return SheetOrder.fromDbMap(
        map,
        items: itemsByOrderId[id] ?? const [],
      );
    }).toList();
  }

  @override
  Future<SheetOrder> createOrder(SheetOrder order) async {
    final insertedOrder = await _client
        .from(_ordersTable)
        .insert(order.toDbMap(includeId: false))
        .select()
        .single();

    final orderMap = Map<String, dynamic>.from(insertedOrder);
    final orderId = orderMap['id'].toString();

    final itemPayloads = [
      for (var i = 0; i < order.items.length; i++)
        order.items[i].copyWith(lineNo: i + 1).toDbMap(orderId: orderId),
    ];

    List<SheetOrderItem> insertedItems = const [];
    if (itemPayloads.isNotEmpty) {
      final rows = await _client
          .from(_itemsTable)
          .insert(itemPayloads)
          .select()
          .order('line_no', ascending: true);
      insertedItems = rows
          .map<SheetOrderItem>(
            (row) => SheetOrderItem.fromDbMap(Map<String, dynamic>.from(row)),
          )
          .toList();
    }

    return SheetOrder.fromDbMap(orderMap, items: insertedItems);
  }

  @override
  Future<SheetOrder> updateOrder(SheetOrder order) async {
    final updatedOrder = await _client
        .from(_ordersTable)
        .update(order.toDbMap(includeId: false))
        .eq('id', order.id)
        .select()
        .single();

    await _client.from(_itemsTable).delete().eq('order_id', order.id);

    final itemPayloads = [
      for (var i = 0; i < order.items.length; i++)
        order.items[i].copyWith(lineNo: i + 1).toDbMap(orderId: order.id),
    ];

    List<SheetOrderItem> insertedItems = const [];
    if (itemPayloads.isNotEmpty) {
      final rows = await _client
          .from(_itemsTable)
          .insert(itemPayloads)
          .select()
          .order('line_no', ascending: true);
      insertedItems = rows
          .map<SheetOrderItem>(
            (row) => SheetOrderItem.fromDbMap(Map<String, dynamic>.from(row)),
          )
          .toList();
    }

    return SheetOrder.fromDbMap(
      Map<String, dynamic>.from(updatedOrder),
      items: insertedItems,
    );
  }

  @override
  Future<void> deleteOrder(String id) async {
    await _client.from(_ordersTable).delete().eq('id', id);
  }
}

class InMemorySheetOrderRepository implements SheetOrderRepository {
  InMemorySheetOrderRepository([List<SheetOrder>? initial])
      : _items = List<SheetOrder>.from(initial ?? const []);

  final List<SheetOrder> _items;

  @override
  Future<List<SheetOrder>> fetchOrders() async {
    final list = List<SheetOrder>.from(_items);
    list.sort((a, b) => b.orderDate.compareTo(a.orderDate));
    return list;
  }

  @override
  Future<SheetOrder> createOrder(SheetOrder order) async {
    final created = order.copyWith(
      id: order.id.isEmpty
          ? 'so-${DateTime.now().microsecondsSinceEpoch}'
          : order.id,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    _items.insert(0, created);
    return created;
  }

  @override
  Future<SheetOrder> updateOrder(SheetOrder order) async {
    final index = _items.indexWhere((item) => item.id == order.id);
    final updated = order.copyWith(updatedAt: DateTime.now());
    if (index != -1) {
      _items[index] = updated;
    }
    return updated;
  }

  @override
  Future<void> deleteOrder(String id) async {
    _items.removeWhere((item) => item.id == id);
  }
}
