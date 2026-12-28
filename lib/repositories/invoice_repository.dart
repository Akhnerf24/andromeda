import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/invoice.dart';

abstract class InvoiceRepository {
  Future<List<Invoice>> fetchInvoices();
  Future<Invoice> createInvoice(Invoice invoice);
  Future<Invoice> updateInvoice(Invoice invoice);
  Future<Invoice> updateInvoiceStatus(
    String id,
    InvoiceStatus status, {
    DateTime? paidAt,
  });
  Future<void> deleteInvoice(String id);
}

class SupabaseInvoiceRepository implements InvoiceRepository {
  SupabaseInvoiceRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  static const String _invoicesTable = 'invoices';
  static const String _itemsTable = 'invoice_items';

  @override
  Future<List<Invoice>> fetchInvoices() async {
    final rows = await _client
        .from(_invoicesTable)
        .select()
        .order('ship_date', ascending: false)
        .order('created_at', ascending: false);

    if (rows.isEmpty) return [];

    final ids = rows.map<String>((r) => r['id'].toString()).toList();
    final itemRows = await _client
        .from(_itemsTable)
        .select()
        .inFilter('invoice_id', ids)
        .order('line_no', ascending: true);

    final itemsByInvoiceId = <String, List<InvoiceItem>>{};
    for (final raw in itemRows) {
      final item = InvoiceItem.fromDbMap(Map<String, dynamic>.from(raw));
      final invId = item.invoiceId;
      if (invId != null) {
        itemsByInvoiceId.putIfAbsent(invId, () => []).add(item);
      }
    }

    return rows.map<Invoice>((raw) {
      final map = Map<String, dynamic>.from(raw);
      final id = map['id']?.toString() ?? '';
      return Invoice.fromDbMap(
        map,
        items: itemsByInvoiceId[id] ?? const [],
      );
    }).toList();
  }

  @override
  Future<Invoice> createInvoice(Invoice invoice) async {
    final inserted = await _client
        .from(_invoicesTable)
        .insert(invoice.toDbMap(includeId: false))
        .select()
        .single();

    final map = Map<String, dynamic>.from(inserted);
    final invoiceId = map['id'].toString();

    final itemPayloads = [
      for (var i = 0; i < invoice.items.length; i++)
        invoice.items[i].copyWith(lineNo: i + 1).toDbMap(invoiceId: invoiceId),
    ];

    List<InvoiceItem> insertedItems = const [];
    if (itemPayloads.isNotEmpty) {
      final itemRows = await _client
          .from(_itemsTable)
          .insert(itemPayloads)
          .select()
          .order('line_no', ascending: true);
      insertedItems = itemRows
          .map<InvoiceItem>(
            (row) => InvoiceItem.fromDbMap(Map<String, dynamic>.from(row)),
          )
          .toList();
    }

    return Invoice.fromDbMap(map, items: insertedItems);
  }

  @override
  Future<Invoice> updateInvoice(Invoice invoice) async {
    final updated = await _client
        .from(_invoicesTable)
        .update(invoice.toDbMap(includeId: false))
        .eq('id', invoice.id)
        .select()
        .single();

    await _client.from(_itemsTable).delete().eq('invoice_id', invoice.id);

    final itemPayloads = [
      for (var i = 0; i < invoice.items.length; i++)
        invoice.items[i].copyWith(lineNo: i + 1).toDbMap(invoiceId: invoice.id),
    ];

    List<InvoiceItem> insertedItems = const [];
    if (itemPayloads.isNotEmpty) {
      final itemRows = await _client
          .from(_itemsTable)
          .insert(itemPayloads)
          .select()
          .order('line_no', ascending: true);
      insertedItems = itemRows
          .map<InvoiceItem>(
            (row) => InvoiceItem.fromDbMap(Map<String, dynamic>.from(row)),
          )
          .toList();
    }

    return Invoice.fromDbMap(
      Map<String, dynamic>.from(updated),
      items: insertedItems,
    );
  }

  @override
  Future<Invoice> updateInvoiceStatus(
    String id,
    InvoiceStatus status, {
    DateTime? paidAt,
  }) async {
    final effectivePaidAt =
        status == InvoiceStatus.paid ? (paidAt ?? DateTime.now()) : null;
    final updated = await _client
        .from(_invoicesTable)
        .update({
          'payment_status': status.dbValue,
          'paid_at': effectivePaidAt?.toUtc().toIso8601String(),
        })
        .eq('id', id)
        .select()
        .single();

    final itemRows = await _client
        .from(_itemsTable)
        .select()
        .eq('invoice_id', id)
        .order('line_no', ascending: true);

    final items = itemRows
        .map<InvoiceItem>(
          (row) => InvoiceItem.fromDbMap(Map<String, dynamic>.from(row)),
        )
        .toList();

    return Invoice.fromDbMap(
      Map<String, dynamic>.from(updated),
      items: items,
    );
  }

  @override
  Future<void> deleteInvoice(String id) async {
    await _client.from(_invoicesTable).delete().eq('id', id);
  }
}

class InMemoryInvoiceRepository implements InvoiceRepository {
  InMemoryInvoiceRepository([List<Invoice>? initial])
      : _items = List<Invoice>.from(initial ?? const []);

  final List<Invoice> _items;

  @override
  Future<List<Invoice>> fetchInvoices() async {
    final list = List<Invoice>.from(_items);
    list.sort((a, b) => b.shipDate.compareTo(a.shipDate));
    return list;
  }

  @override
  Future<Invoice> createInvoice(Invoice invoice) async {
    final created = invoice.copyWith(
      id: invoice.id.isEmpty
          ? 'inv-${DateTime.now().microsecondsSinceEpoch}'
          : invoice.id,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    _items.insert(0, created);
    return created;
  }

  @override
  Future<Invoice> updateInvoice(Invoice invoice) async {
    final index = _items.indexWhere((item) => item.id == invoice.id);
    final updated = invoice.copyWith(updatedAt: DateTime.now());
    if (index != -1) {
      _items[index] = updated;
    }
    return updated;
  }

  @override
  Future<Invoice> updateInvoiceStatus(
    String id,
    InvoiceStatus status, {
    DateTime? paidAt,
  }) async {
    final index = _items.indexWhere((item) => item.id == id);
    if (index == -1) {
      throw StateError('Invoice $id tidak ditemukan.');
    }
    final current = _items[index];
    final updated = current.copyWith(
      paymentStatus: status,
      paidAt: status == InvoiceStatus.paid ? (paidAt ?? DateTime.now()) : null,
      clearPaidAt: status != InvoiceStatus.paid,
      updatedAt: DateTime.now(),
    );
    _items[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteInvoice(String id) async {
    _items.removeWhere((item) => item.id == id);
  }
}
