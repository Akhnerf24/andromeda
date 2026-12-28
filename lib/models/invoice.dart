import '../utils/formatters.dart';

class InvoiceDefaults {
  const InvoiceDefaults._();

  static const String companyName = 'PT. HAKA TAMA KHARISMA';
  static const String companyAddress =
      'Jl. Kelapa Dua Wetan No. 5, Ciracas\nJakarta Timur - 13730';
  static const String city = 'Jakarta';
  static const String marketingLabel = 'Marketing';
  static const String customerLabel = 'Customer';
  static const List<String> units = ['Botol', 'Galon', 'Pail', 'Drum'];
}

enum InvoiceStatus {
  unpaid('unpaid', 'Belum Lunas'),
  partial('partial', 'Sebagian'),
  paid('paid', 'Lunas'),
  cancelled('cancelled', 'Dibatalkan');

  const InvoiceStatus(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static InvoiceStatus fromDbValue(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final value in InvoiceStatus.values) {
      if (value.dbValue == normalized) return value;
    }
    return InvoiceStatus.unpaid;
  }
}

class InvoiceDiscount {
  const InvoiceDiscount({
    required this.percent,
    required this.amount,
    required this.isCash,
    required this.label,
  });

  final double percent;
  final int amount;
  final bool isCash;
  final String label;

  bool get hasDiscount => percent > 0 && amount > 0;
}

class InvoiceItem {
  const InvoiceItem({
    this.id,
    this.invoiceId,
    this.productId,
    required this.lineNo,
    required this.productName,
    required this.quantity,
    this.unit = 'Botol',
    required this.unitPrice,
    required this.lineTotal,
  });

  final String? id;
  final String? invoiceId;
  final String? productId;
  final int lineNo;
  final String productName;
  final int quantity;
  final String unit;
  final int unitPrice;
  final int lineTotal;

  String get formattedUnitPrice => formatNumberId(unitPrice);
  String get formattedLineTotal => formatNumberId(lineTotal);

  InvoiceItem copyWith({
    String? id,
    String? invoiceId,
    String? productId,
    int? lineNo,
    String? productName,
    int? quantity,
    String? unit,
    int? unitPrice,
    int? lineTotal,
  }) {
    return InvoiceItem(
      id: id ?? this.id,
      invoiceId: invoiceId ?? this.invoiceId,
      productId: productId ?? this.productId,
      lineNo: lineNo ?? this.lineNo,
      productName: productName ?? this.productName,
      quantity: quantity ?? this.quantity,
      unit: unit ?? this.unit,
      unitPrice: unitPrice ?? this.unitPrice,
      lineTotal: lineTotal ?? this.lineTotal,
    );
  }

  Map<String, dynamic> toDbMap({required String invoiceId}) {
    final safeUnit =
        InvoiceDefaults.units.contains(unit) ? unit : InvoiceDefaults.units.first;
    return {
      'invoice_id': invoiceId,
      if (productId != null && productId!.isNotEmpty) 'product_id': productId,
      'line_no': lineNo,
      'product_name': productName,
      'quantity': quantity,
      'unit': safeUnit,
      'unit_price': unitPrice,
      'line_total': lineTotal,
    };
  }

  factory InvoiceItem.fromDbMap(Map<String, dynamic> map) {
    final qty = (map['quantity'] as num?)?.toInt() ?? 0;
    final price = (map['unit_price'] as num?)?.toInt() ?? 0;
    final total = (map['line_total'] as num?)?.toInt() ?? (qty * price);
    final rawUnit = map['unit'] as String? ?? 'Botol';

    return InvoiceItem(
      id: map['id']?.toString(),
      invoiceId: map['invoice_id']?.toString(),
      productId: map['product_id']?.toString(),
      lineNo: (map['line_no'] as num?)?.toInt() ?? 1,
      productName: map['product_name'] as String? ?? '',
      quantity: qty,
      unit: InvoiceDefaults.units.contains(rawUnit) ? rawUnit : 'Botol',
      unitPrice: price,
      lineTotal: total,
    );
  }
}

class Invoice {
  const Invoice({
    required this.id,
    required this.invoiceNumber,
    this.sheetOrderId,
    this.sheetOrderNumber,
    this.companyName = InvoiceDefaults.companyName,
    this.companyAddress = InvoiceDefaults.companyAddress,
    required this.customerName,
    this.customerAddress = '',
    this.customerPhone = '',
    this.customerBankAccount = '',
    required this.shipDate,
    this.dueDate,
    this.notes = 'Cash',
    this.paymentStatus = InvoiceStatus.unpaid,
    this.paidAt,
    this.city = InvoiceDefaults.city,
    this.marketingName = InvoiceDefaults.marketingLabel,
    this.customerSignerName = InvoiceDefaults.customerLabel,
    this.marketingSignature,
    this.customerSignature,
    required this.subtotalAmount,
    this.discountPercent = 0,
    this.discountAmount = 0,
    required this.grandTotal,
    required this.items,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String invoiceNumber;
  final String? sheetOrderId;
  final String? sheetOrderNumber;
  final String companyName;
  final String companyAddress;
  final String customerName;
  final String customerAddress;
  final String customerPhone;
  final String customerBankAccount;
  final DateTime shipDate;
  final DateTime? dueDate;
  final String notes;
  final InvoiceStatus paymentStatus;
  final DateTime? paidAt;
  final String city;
  final String marketingName;
  final String customerSignerName;
  final String? marketingSignature;
  final String? customerSignature;
  final int subtotalAmount;
  final double discountPercent;
  final int discountAmount;
  final int grandTotal;
  final List<InvoiceItem> items;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Jika `dueDate` kosong maka transaksi dianggap Cash.
  bool get isCash => dueDate == null;

  bool get hasDiscount => discountPercent > 0 && discountAmount > 0;

  /// Status otomatis "Jatuh Tempo" jika belum lunas/sebagian dan melewati `dueDate`.
  bool get isOverdue {
    if (dueDate == null) return false;
    if (paymentStatus != InvoiceStatus.unpaid &&
        paymentStatus != InvoiceStatus.partial) {
      return false;
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueDate!.year, dueDate!.month, dueDate!.day);
    return due.isBefore(today);
  }

  String get displayStatusLabel =>
      isOverdue ? 'Jatuh Tempo' : paymentStatus.label;

  String get formattedPaidAt =>
      paidAt != null ? formatTanggalIndonesia(paidAt!) : '-';

  int get totalQuantity => items.fold(0, (sum, item) => sum + item.quantity);

  String get formattedShipDate => formatTanggalIndonesia(shipDate);
  String get formattedDueDate =>
      dueDate != null ? formatTanggalIndonesia(dueDate!) : '-';
  String get formattedSubtotal => formatNumberId(subtotalAmount);
  String get formattedSubtotalRupiah => formatRupiah(subtotalAmount);
  String get formattedDiscountPercent => formatPercent(discountPercent);
  String get formattedDiscountAmount => formatNumberId(discountAmount);
  String get formattedDiscountRupiah => formatRupiah(discountAmount);
  String get formattedGrandTotal => formatNumberId(grandTotal);
  String get formattedGrandTotalRupiah => formatRupiah(grandTotal);

  String get displayCityDate =>
      '${city.trim().isEmpty ? InvoiceDefaults.city : city.trim()}, $formattedShipDate';

  /// Skema diskon Invoice sesuai ketentuan user:
  /// - Minimal pembelian 1 jt  (< 8 jt)  : 1% (wajib Cash)
  /// - Minimal pembelian 8 - 16 jt       : 2% (Tempo), +1% = 3% (Cash)
  /// - Minimal pembelian >= 17 jt        : 5% (Cash), tetap 2% (Tempo)
  static InvoiceDiscount calculateDiscount({
    required int subtotalAmount,
    required bool isCash,
  }) {
    const oneMillion = 1000000;
    const eightMillion = 8000000;
    const seventeenMillion = 17000000;

    if (subtotalAmount >= seventeenMillion) {
      if (isCash) {
        return InvoiceDiscount(
          percent: 5,
          amount: (subtotalAmount * 5 / 100).round(),
          isCash: true,
          label: 'Diskon 5% (Pembelian ≥ Rp 17 jt • Cash)',
        );
      }
      return InvoiceDiscount(
        percent: 2,
        amount: (subtotalAmount * 2 / 100).round(),
        isCash: false,
        label: 'Diskon 2% (Tempo; 5% jika Cash)',
      );
    }

    if (subtotalAmount >= eightMillion) {
      if (isCash) {
        return InvoiceDiscount(
          percent: 3,
          amount: (subtotalAmount * 3 / 100).round(),
          isCash: true,
          label: 'Diskon 3% (2% ≥ Rp 8 jt + 1% Cash)',
        );
      }
      return InvoiceDiscount(
        percent: 2,
        amount: (subtotalAmount * 2 / 100).round(),
        isCash: false,
        label: 'Diskon 2% (Pembelian Rp 8–16 jt)',
      );
    }

    if (subtotalAmount >= oneMillion) {
      if (isCash) {
        return InvoiceDiscount(
          percent: 1,
          amount: (subtotalAmount * 1 / 100).round(),
          isCash: true,
          label: 'Diskon 1% (Pembelian ≥ Rp 1 jt • Cash)',
        );
      }
      return const InvoiceDiscount(
        percent: 0,
        amount: 0,
        isCash: false,
        label: 'Tanpa diskon (diskon 1% wajib Cash)',
      );
    }

    return InvoiceDiscount(
      percent: 0,
      amount: 0,
      isCash: isCash,
      label: isCash
          ? 'Minimal pembelian Rp 1.000.000 untuk diskon Cash'
          : 'Minimal pembelian Rp 1.000.000 (Cash) / Rp 8.000.000 (Tempo)',
    );
  }

  /// Menghitung teks keterangan tempo otomatis berdasarkan selisih hari tanggal kirim & jatuh tempo.
  static String buildNotesFromDates({
    required DateTime shipDate,
    DateTime? dueDate,
  }) {
    if (dueDate == null) return 'Cash';
    final start = DateTime(shipDate.year, shipDate.month, shipDate.day);
    final end = DateTime(dueDate.year, dueDate.month, dueDate.day);
    final days = end.difference(start).inDays;
    if (days <= 0) return 'Tempo 0 hari';
    return 'Tempo $days hari';
  }

  /// Menghasilkan nomor invoice dengan format seperti `CL-AF-01.202612`.
  static String generateInvoiceNumber({
    DateTime? date,
    int sequence = 1,
  }) {
    final dt = date ?? DateTime.now();
    final seq = sequence.toString().padLeft(2, '0');
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return 'CL-AF-$seq.$y$m';
  }

  static String nextInvoiceNumber(
    Iterable<String> existingNumbers, {
    DateTime? date,
  }) {
    final dt = date ?? DateTime.now();
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final suffix = '.$y$m';
    final pattern = RegExp('^CL-AF-(\\d+)${RegExp.escape(suffix)}\$');

    var maxSeq = 0;
    final existingSet = existingNumbers.map((s) => s.trim().toUpperCase()).toSet();
    for (final numStr in existingSet) {
      final match = pattern.firstMatch(numStr);
      if (match != null) {
        final parsed = int.tryParse(match.group(1) ?? '');
        if (parsed != null && parsed > maxSeq) maxSeq = parsed;
      }
    }

    var nextSeq = maxSeq + 1;
    var candidate = generateInvoiceNumber(date: dt, sequence: nextSeq);
    while (existingSet.contains(candidate.toUpperCase())) {
      nextSeq++;
      candidate = generateInvoiceNumber(date: dt, sequence: nextSeq);
    }
    return candidate;
  }

  Invoice copyWith({
    String? id,
    String? invoiceNumber,
    String? sheetOrderId,
    bool clearSheetOrderId = false,
    String? sheetOrderNumber,
    String? companyName,
    String? companyAddress,
    String? customerName,
    String? customerAddress,
    String? customerPhone,
    String? customerBankAccount,
    DateTime? shipDate,
    DateTime? dueDate,
    bool clearDueDate = false,
    String? notes,
    InvoiceStatus? paymentStatus,
    DateTime? paidAt,
    bool clearPaidAt = false,
    String? city,
    String? marketingName,
    String? customerSignerName,
    String? marketingSignature,
    bool clearMarketingSignature = false,
    String? customerSignature,
    bool clearCustomerSignature = false,
    int? subtotalAmount,
    double? discountPercent,
    int? discountAmount,
    int? grandTotal,
    List<InvoiceItem>? items,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Invoice(
      id: id ?? this.id,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      sheetOrderId:
          clearSheetOrderId ? null : (sheetOrderId ?? this.sheetOrderId),
      sheetOrderNumber:
          clearSheetOrderId ? null : (sheetOrderNumber ?? this.sheetOrderNumber),
      companyName: companyName ?? this.companyName,
      companyAddress: companyAddress ?? this.companyAddress,
      customerName: customerName ?? this.customerName,
      customerAddress: customerAddress ?? this.customerAddress,
      customerPhone: customerPhone ?? this.customerPhone,
      customerBankAccount: customerBankAccount ?? this.customerBankAccount,
      shipDate: shipDate ?? this.shipDate,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      notes: notes ?? this.notes,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      paidAt: clearPaidAt ? null : (paidAt ?? this.paidAt),
      city: city ?? this.city,
      marketingName: marketingName ?? this.marketingName,
      customerSignerName: customerSignerName ?? this.customerSignerName,
      marketingSignature: clearMarketingSignature
          ? null
          : (marketingSignature ?? this.marketingSignature),
      customerSignature: clearCustomerSignature
          ? null
          : (customerSignature ?? this.customerSignature),
      subtotalAmount: subtotalAmount ?? this.subtotalAmount,
      discountPercent: discountPercent ?? this.discountPercent,
      discountAmount: discountAmount ?? this.discountAmount,
      grandTotal: grandTotal ?? this.grandTotal,
      items: items ?? this.items,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toDbMap({bool includeId = false}) {
    return {
      if (includeId && id.isNotEmpty) 'id': id,
      'invoice_number': invoiceNumber,
      'sheet_order_id':
          (sheetOrderId != null && sheetOrderId!.isNotEmpty) ? sheetOrderId : null,
      'sheet_order_number': sheetOrderNumber,
      'company_name': companyName,
      'company_address': companyAddress,
      'customer_name': customerName,
      'customer_address': customerAddress,
      'customer_phone': customerPhone,
      'customer_bank_account': customerBankAccount,
      'ship_date': formatIsoDate(shipDate),
      'due_date': dueDate != null ? formatIsoDate(dueDate!) : null,
      'notes': notes,
      'payment_status': paymentStatus.dbValue,
      'paid_at': paidAt?.toUtc().toIso8601String(),
      'city': city,
      'marketing_name': marketingName,
      'customer_signer_name': customerSignerName,
      'marketing_signature': marketingSignature,
      'customer_signature': customerSignature,
      'subtotal_amount': subtotalAmount,
      'discount_percent': discountPercent,
      'discount_amount': discountAmount,
      'grand_total': grandTotal,
    };
  }

  factory Invoice.fromDbMap(
    Map<String, dynamic> map, {
    List<InvoiceItem> items = const [],
  }) {
    final parsedShipDate =
        DateTime.tryParse(map['ship_date']?.toString() ?? '') ?? DateTime.now();
    final rawDue = map['due_date']?.toString();
    final parsedDueDate =
        (rawDue != null && rawDue.isNotEmpty) ? DateTime.tryParse(rawDue) : null;

    return Invoice(
      id: map['id']?.toString() ?? '',
      invoiceNumber: map['invoice_number'] as String? ?? '',
      sheetOrderId: map['sheet_order_id']?.toString(),
      sheetOrderNumber: map['sheet_order_number'] as String?,
      companyName:
          map['company_name'] as String? ?? InvoiceDefaults.companyName,
      companyAddress:
          map['company_address'] as String? ?? InvoiceDefaults.companyAddress,
      customerName: map['customer_name'] as String? ?? '',
      customerAddress: map['customer_address'] as String? ?? '',
      customerPhone: map['customer_phone'] as String? ?? '',
      customerBankAccount: map['customer_bank_account'] as String? ?? '',
      shipDate: parsedShipDate,
      dueDate: parsedDueDate,
      notes: map['notes'] as String? ?? 'Cash',
      paymentStatus:
          InvoiceStatus.fromDbValue(map['payment_status'] as String?),
      paidAt: DateTime.tryParse(map['paid_at']?.toString() ?? ''),
      city: map['city'] as String? ?? InvoiceDefaults.city,
      marketingName:
          map['marketing_name'] as String? ?? InvoiceDefaults.marketingLabel,
      customerSignerName: map['customer_signer_name'] as String? ??
          InvoiceDefaults.customerLabel,
      marketingSignature: map['marketing_signature'] as String?,
      customerSignature: map['customer_signature'] as String?,
      subtotalAmount: (map['subtotal_amount'] as num?)?.toInt() ?? 0,
      discountPercent: (map['discount_percent'] as num?)?.toDouble() ?? 0,
      discountAmount: (map['discount_amount'] as num?)?.toInt() ?? 0,
      grandTotal: (map['grand_total'] as num?)?.toInt() ?? 0,
      items: items,
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? ''),
      updatedAt: DateTime.tryParse(map['updated_at']?.toString() ?? ''),
    );
  }

  String buildSummaryText() {
    final buffer = StringBuffer()
      ..writeln('SALES INVOICE - $companyName')
      ..writeln('No. Invoice   : $invoiceNumber')
      ..writeln('Pelanggan     : $customerName')
      ..writeln('Alamat        : ${customerAddress.isEmpty ? '-' : customerAddress}')
      ..writeln('HP            : ${customerPhone.isEmpty ? '-' : customerPhone}')
      ..writeln('No. Rekening  : ${customerBankAccount.isEmpty ? '-' : customerBankAccount}')
      ..writeln('Tanggal Kirim : $formattedShipDate')
      ..writeln('Jatuh Tempo   : ${dueDate != null ? formattedDueDate : 'Cash'}')
      ..writeln('Keterangan    : ${notes.isEmpty ? '-' : notes}')
      ..writeln('Status        : $displayStatusLabel')
      ..writeln('')
      ..writeln('Daftar Barang:');

    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      buffer.writeln(
        '${i + 1}. ${item.productName} | ${item.quantity} ${item.unit} x Rp ${item.formattedUnitPrice} = Rp ${item.formattedLineTotal}',
      );
    }

    buffer
      ..writeln('')
      ..writeln('Jumlah        : $totalQuantity Item')
      ..writeln('Total         : Rp $formattedSubtotal');

    if (hasDiscount) {
      buffer.writeln(
        'Diskon ($formattedDiscountPercent) : -Rp $formattedDiscountAmount',
      );
    }

    buffer.writeln('Grand Total   : Rp $formattedGrandTotal');
    return buffer.toString();
  }
}
