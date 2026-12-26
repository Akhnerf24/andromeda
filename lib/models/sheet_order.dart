import '../utils/formatters.dart';
import 'product.dart';

class SheetOrderTerms {
  const SheetOrderTerms._();

  static const String title = 'Syarat Penjualan :';
  static const List<String> items = [
    'Pesanan tidak dapat dibatalkan setelah barang diterima.',
    'Barang tidak dapat dikembalikan tanpa persetujuan tertulis dari pihak penjual.',
  ];
}

enum PaymentMethod {
  cash('Tunai (Cash)', 'cash'),
  tempo('Tempo (Bayar Nanti)', 'tempo');

  const PaymentMethod(this.label, this.dbValue);

  final String label;
  final String dbValue;

  static PaymentMethod fromDb(String? value) {
    return PaymentMethod.values.firstWhere(
      (item) => item.dbValue == value?.toLowerCase().trim(),
      orElse: () => PaymentMethod.tempo,
    );
  }
}

class SheetOrderDiscount {
  const SheetOrderDiscount({
    required this.percent,
    required this.amount,
    required this.totalDus,
    required this.label,
  });

  final double percent;
  final int amount;
  final double totalDus;
  final String label;

  bool get hasDiscount => percent > 0 && amount > 0;
}

class SheetOrderItem {
  const SheetOrderItem({
    this.id,
    this.orderId,
    this.productId,
    required this.lineNo,
    required this.productName,
    this.productSku,
    this.unitsPerPack = 24,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
  });

  final String? id;
  final String? orderId;
  final String? productId;
  final int lineNo;
  final String productName;
  final String? productSku;
  final int unitsPerPack;
  final int quantity;
  final int unitPrice;
  final int lineTotal;

  double get dusCount => unitsPerPack > 0 ? quantity / unitsPerPack : 0.0;

  String get formattedUnitPrice => formatRupiah(unitPrice);
  String get formattedLineTotal => formatNumberId(lineTotal);

  SheetOrderItem copyWith({
    String? id,
    String? orderId,
    String? productId,
    int? lineNo,
    String? productName,
    String? productSku,
    int? unitsPerPack,
    int? quantity,
    int? unitPrice,
    int? lineTotal,
  }) {
    return SheetOrderItem(
      id: id ?? this.id,
      orderId: orderId ?? this.orderId,
      productId: productId ?? this.productId,
      lineNo: lineNo ?? this.lineNo,
      productName: productName ?? this.productName,
      productSku: productSku ?? this.productSku,
      unitsPerPack: unitsPerPack ?? this.unitsPerPack,
      quantity: quantity ?? this.quantity,
      unitPrice: unitPrice ?? this.unitPrice,
      lineTotal: lineTotal ?? this.lineTotal,
    );
  }

  Map<String, dynamic> toDbMap({required String orderId}) {
    return {
      'order_id': orderId,
      if (productId != null && productId!.isNotEmpty) 'product_id': productId,
      'line_no': lineNo,
      'product_name': productName,
      'product_sku': productSku,
      'units_per_pack': unitsPerPack > 0 ? unitsPerPack : 24,
      'quantity': quantity,
      'unit_price': unitPrice,
      'line_total': lineTotal,
    };
  }

  factory SheetOrderItem.fromDbMap(Map<String, dynamic> map) {
    final qty = (map['quantity'] as num?)?.toInt() ?? 0;
    final price = (map['unit_price'] as num?)?.toInt() ?? 0;
    final total = (map['line_total'] as num?)?.toInt() ?? (qty * price);
    final rawUnits = (map['units_per_pack'] as num?)?.toInt() ?? 24;

    return SheetOrderItem(
      id: map['id']?.toString(),
      orderId: map['order_id']?.toString(),
      productId: map['product_id']?.toString(),
      lineNo: (map['line_no'] as num?)?.toInt() ?? 1,
      productName: map['product_name'] as String? ?? '',
      productSku: map['product_sku'] as String?,
      unitsPerPack: rawUnits > 0 ? rawUnits : 24,
      quantity: qty,
      unitPrice: price,
      lineTotal: total,
    );
  }
}

class SheetOrder {
  const SheetOrder({
    required this.id,
    required this.orderNumber,
    required this.workshopName,
    this.ownerName = '',
    required this.orderDate,
    required this.address,
    required this.phone,
    this.productCategory,
    this.paymentMethod = PaymentMethod.tempo,
    this.latitude,
    this.longitude,
    this.locationLabel,
    this.notes,
    this.buyerName = '',
    this.sellerSignature,
    this.buyerSignature,
    this.subtotalAmount,
    this.discountPercent = 0,
    this.discountAmount = 0,
    required this.totalAmount,
    required this.items,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String orderNumber;
  final String workshopName;
  final String ownerName;
  final DateTime orderDate;
  final String address;
  final String phone;
  final ProductCategory? productCategory;
  final PaymentMethod paymentMethod;
  final double? latitude;
  final double? longitude;
  final String? locationLabel;
  final String? notes;
  final String buyerName;
  final String? sellerSignature;
  final String? buyerSignature;
  final int? subtotalAmount;
  final double discountPercent;
  final int discountAmount;
  final int totalAmount;
  final List<SheetOrderItem> items;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Ringkasan diskon dipindahkan ke menu Invoice.
  /// Pada Sheet Order tidak ada diskon/cashback otomatis.
  static SheetOrderDiscount calculateDiscount({
    required PaymentMethod paymentMethod,
    required int subtotalAmount,
    required double totalDus,
  }) {
    return SheetOrderDiscount(
      percent: 0,
      amount: 0,
      totalDus: totalDus,
      label: 'Diskon dihitung pada Invoice',
    );
  }

  /// Nama tanda tangan pembeli selalu mengikuti nama pemilik.
  String get displayBuyerName =>
      ownerName.trim().isNotEmpty ? ownerName.trim() : buyerName.trim();

  String get displayProductCategory => productCategory?.label ?? 'Semua Jenis';

  int get effectiveSubtotal => subtotalAmount ?? totalAmount + discountAmount;

  bool get hasDiscount => discountPercent > 0 && discountAmount > 0;

  double get totalDus => items.fold(0.0, (sum, item) => sum + item.dusCount);

  String get formattedTotalDus => formatDus(totalDus);

  bool get hasSellerSignature =>
      sellerSignature != null && sellerSignature!.trim().isNotEmpty;

  bool get hasBuyerSignature =>
      buyerSignature != null && buyerSignature!.trim().isNotEmpty;

  String get formattedOrderDate => formatTanggalIndonesia(orderDate);
  String get formattedSubtotalAmount => formatNumberId(effectiveSubtotal);
  String get formattedSubtotalRupiah => formatRupiah(effectiveSubtotal);
  String get formattedDiscountAmount => formatNumberId(discountAmount);
  String get formattedDiscountRupiah => formatRupiah(discountAmount);
  String get formattedTotalAmount => formatNumberId(totalAmount);
  String get formattedTotalRupiah => formatRupiah(totalAmount);
  String get formattedDiscountPercent => formatPercent(discountPercent);

  bool get hasLocation => latitude != null && longitude != null;

  String? get formattedCoordinates {
    if (!hasLocation) return null;
    return '${latitude!.toStringAsFixed(6)}, ${longitude!.toStringAsFixed(6)}';
  }

  String? get openStreetMapUrl {
    if (!hasLocation) return null;
    return 'https://www.openstreetmap.org/?mlat=${latitude!.toStringAsFixed(6)}&mlon=${longitude!.toStringAsFixed(6)}#map=16/${latitude!.toStringAsFixed(6)}/${longitude!.toStringAsFixed(6)}';
  }

  String? get whatsAppUrl => buildWhatsAppUrl(phone);

  String get displayLocation {
    final label = locationLabel?.trim() ?? '';
    if (label.isNotEmpty) return label;
    return formattedCoordinates ?? '-';
  }

  int get totalQuantity => items.fold(0, (sum, item) => sum + item.quantity);

  SheetOrder copyWith({
    String? id,
    String? orderNumber,
    String? workshopName,
    String? ownerName,
    DateTime? orderDate,
    String? address,
    String? phone,
    ProductCategory? productCategory,
    bool clearProductCategory = false,
    PaymentMethod? paymentMethod,
    double? latitude,
    double? longitude,
    String? locationLabel,
    bool clearLocation = false,
    String? notes,
    bool clearNotes = false,
    String? buyerName,
    String? sellerSignature,
    bool clearSellerSignature = false,
    String? buyerSignature,
    bool clearBuyerSignature = false,
    int? subtotalAmount,
    double? discountPercent,
    int? discountAmount,
    int? totalAmount,
    List<SheetOrderItem>? items,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return SheetOrder(
      id: id ?? this.id,
      orderNumber: orderNumber ?? this.orderNumber,
      workshopName: workshopName ?? this.workshopName,
      ownerName: ownerName ?? this.ownerName,
      orderDate: orderDate ?? this.orderDate,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      productCategory: clearProductCategory
          ? null
          : (productCategory ?? this.productCategory),
      paymentMethod: paymentMethod ?? this.paymentMethod,
      latitude: clearLocation ? null : (latitude ?? this.latitude),
      longitude: clearLocation ? null : (longitude ?? this.longitude),
      locationLabel:
          clearLocation ? null : (locationLabel ?? this.locationLabel),
      notes: clearNotes ? null : (notes ?? this.notes),
      buyerName: buyerName ?? this.buyerName,
      sellerSignature: clearSellerSignature
          ? null
          : (sellerSignature ?? this.sellerSignature),
      buyerSignature: clearBuyerSignature
          ? null
          : (buyerSignature ?? this.buyerSignature),
      subtotalAmount: subtotalAmount ?? this.subtotalAmount,
      discountPercent: discountPercent ?? this.discountPercent,
      discountAmount: discountAmount ?? this.discountAmount,
      totalAmount: totalAmount ?? this.totalAmount,
      items: items ?? this.items,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toDbMap({bool includeId = false}) {
    final syncedBuyerName =
        ownerName.trim().isNotEmpty ? ownerName.trim() : buyerName.trim();
    return {
      if (includeId && id.isNotEmpty) 'id': id,
      'order_number': orderNumber,
      'workshop_name': workshopName,
      'owner_name': ownerName,
      'order_date': formatIsoDate(orderDate),
      'address': address,
      'phone': phone,
      'product_category': productCategory?.name,
      'payment_method': paymentMethod.dbValue,
      'latitude': latitude,
      'longitude': longitude,
      'location_label': locationLabel,
      'notes': notes,
      'buyer_name': syncedBuyerName,
      'seller_signature': sellerSignature,
      'buyer_signature': buyerSignature,
      'subtotal_amount': totalAmount,
      'discount_percent': 0,
      'discount_amount': 0,
      'total_amount': totalAmount,
    };
  }

  factory SheetOrder.fromDbMap(
    Map<String, dynamic> map, {
    List<SheetOrderItem> items = const [],
  }) {
    final parsedDate = DateTime.tryParse(map['order_date']?.toString() ?? '') ??
        DateTime.now();
    final rawCategory = map['product_category'] as String?;
    ProductCategory? category;
    if (rawCategory != null && rawCategory.trim().isNotEmpty) {
      for (final item in ProductCategory.values) {
        if (item.name == rawCategory.trim()) {
          category = item;
          break;
        }
      }
    }
    final total = (map['total_amount'] as num?)?.toInt() ?? 0;
    final discountAmt = (map['discount_amount'] as num?)?.toInt() ?? 0;
    final rawSubtotal = (map['subtotal_amount'] as num?)?.toInt();
    final subtotal =
        (rawSubtotal != null && rawSubtotal > 0) ? rawSubtotal : total + discountAmt;

    return SheetOrder(
      id: map['id']?.toString() ?? '',
      orderNumber: map['order_number'] as String? ?? '',
      workshopName: map['workshop_name'] as String? ?? '',
      ownerName: map['owner_name'] as String? ?? '',
      orderDate: parsedDate,
      address: map['address'] as String? ?? '',
      phone: map['phone'] as String? ?? '',
      productCategory: category,
      paymentMethod: PaymentMethod.fromDb(map['payment_method'] as String?),
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      locationLabel: map['location_label'] as String?,
      notes: map['notes'] as String?,
      buyerName: map['buyer_name'] as String? ?? '',
      sellerSignature: map['seller_signature'] as String?,
      buyerSignature: map['buyer_signature'] as String?,
      subtotalAmount: subtotal,
      discountPercent: (map['discount_percent'] as num?)?.toDouble() ?? 0,
      discountAmount: discountAmt,
      totalAmount: total,
      items: items,
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? ''),
      updatedAt: DateTime.tryParse(map['updated_at']?.toString() ?? ''),
    );
  }

  /// Menghasilkan ringkasan teks siap salin/bagikan (mis. ke WhatsApp).
  String buildSummaryText() {
    final buffer = StringBuffer()
      ..writeln('CASTELUBE - SHEET ORDER')
      ..writeln('No. Order     : $orderNumber')
      ..writeln('Nama Bengkel  : $workshopName')
      ..writeln('Nama Pemilik  : ${ownerName.isEmpty ? '-' : ownerName}')
      ..writeln('Tanggal Order : $formattedOrderDate')
      ..writeln('Alamat        : ${address.isEmpty ? '-' : address}')
      ..writeln('No. Tlp       : ${phone.isEmpty ? '-' : phone}')
      ..writeln('Jenis Produk  : $displayProductCategory');

    if (hasLocation) {
      buffer.writeln('Titik Lokasi  : $displayLocation');
      buffer.writeln('Koordinat     : $formattedCoordinates');
      buffer.writeln('Peta (OSM)    : $openStreetMapUrl');
    }

    if (notes != null && notes!.trim().isNotEmpty) {
      buffer.writeln('Catatan       : ${notes!.trim()}');
    }

    buffer
      ..writeln('')
      ..writeln('Daftar Produk:');

    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      buffer.writeln(
        '${i + 1}. ${item.productName} | Qty: ${item.quantity} x ${item.formattedUnitPrice} = Rp ${item.formattedLineTotal}',
      );
    }

    buffer
      ..writeln('')
      ..writeln('TOTAL : Rp $formattedTotalAmount')
      ..writeln('')
      ..writeln(SheetOrderTerms.title);

    for (var i = 0; i < SheetOrderTerms.items.length; i++) {
      buffer.writeln('${i + 1}. ${SheetOrderTerms.items[i]}');
    }

    return buffer.toString();
  }
}
