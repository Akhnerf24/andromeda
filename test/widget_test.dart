import 'dart:convert';

import 'package:andromeda_v1/data/master_data.dart';
import 'package:andromeda_v1/main.dart';
import 'package:andromeda_v1/models/invoice.dart';
import 'package:andromeda_v1/models/media_video.dart';
import 'package:andromeda_v1/models/product.dart';
import 'package:andromeda_v1/models/sheet_order.dart';
import 'package:andromeda_v1/repositories/invoice_repository.dart';
import 'package:andromeda_v1/repositories/product_repository.dart';
import 'package:andromeda_v1/repositories/sheet_order_repository.dart';
import 'package:andromeda_v1/screens/master_data_screen.dart';
import 'package:andromeda_v1/services/local_media_repository.dart';
import 'package:andromeda_v1/utils/formatters.dart';
import 'package:andromeda_v1/utils/invoice_pdf.dart';
import 'package:andromeda_v1/utils/sheet_order_pdf.dart';
import 'package:andromeda_v1/widgets/product_image_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const String _sampleDataImageUrl =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

void main() {
  test('Initial master data matches catalog count and DB mapping including PDF spec', () {
    expect(initialMasterProducts.length, 16);
    for (final product in initialMasterProducts) {
      final dbMap = product.toDbMap();
      expect(dbMap.containsKey('spec_pdf_url'), isTrue);
      expect(dbMap.containsKey('spec_pdf_name'), isTrue);

      final seedMap = product.toDbMap(
        includeImageUrl: false,
        includeSpecPdf: false,
      );
      expect(seedMap.containsKey('image_url'), isFalse);
      expect(seedMap.containsKey('spec_pdf_url'), isFalse);
    }
  });

  test('Auto SKU generator increments sequence per category prefix', () {
    final existing = ['CL-MTR-001', 'CL-MTR-008', 'CL-MBL-009', 'CL-IDSTRI'];
    expect(generateProductSku('MTR', existing), 'CL-MTR-009');
    expect(generateProductSku('MBL', existing), 'CL-MBL-010');
    expect(generateProductSku('IND', existing), 'CL-IND-001');
  });

  test('WhatsApp phone normalization handles Indonesian numbers', () {
    expect(normalizePhoneForWhatsApp('0858-9221-1961'), '6285892211961');
    expect(normalizePhoneForWhatsApp('+62 858-9221-1961'), '6285892211961');
    expect(normalizePhoneForWhatsApp('85892211961'), '6285892211961');
    expect(normalizePhoneForWhatsApp('123'), isNull);
    expect(buildWhatsAppUrl('0812-3456-7890'), 'https://wa.me/6281234567890');
  });

  test('SheetOrder no longer applies automatic discount and syncs buyerName with ownerName', () {
    final disc = SheetOrder.calculateDiscount(
      paymentMethod: PaymentMethod.cash,
      subtotalAmount: 20000000,
      totalDus: 15,
    );
    expect(disc.percent, 0);
    expect(disc.amount, 0);

    final order = SheetOrder(
      id: 'ord-sync',
      orderNumber: 'SO-20261226-0001',
      workshopName: 'Bengkel Maju',
      ownerName: 'Pak Budi',
      buyerName: 'Nama Lama',
      orderDate: DateTime(2026, 12, 26),
      address: 'Jakarta',
      phone: '081234567890',
      productCategory: ProductCategory.motor,
      totalAmount: 1000000,
      items: const [
        SheetOrderItem(
          lineNo: 1,
          productName: 'SAE 10W40 (1L)',
          quantity: 24,
          unitPrice: 41667,
          lineTotal: 1000000,
        ),
      ],
    );
    expect(order.displayBuyerName, 'Pak Budi');
    expect(order.toDbMap()['buyer_name'], 'Pak Budi');
    expect(order.toDbMap()['discount_percent'], 0);
    expect(order.toDbMap()['discount_amount'], 0);
  });

  test('Invoice discount tiers follow Cash/Tempo and minimum purchase rules', () {
    // < 1 jt -> 0%.
    expect(
      Invoice.calculateDiscount(subtotalAmount: 999999, isCash: true).percent,
      0,
    );
    // >= 1 jt (< 8 jt) -> Cash 1%, Tempo 0%.
    final d1Cash = Invoice.calculateDiscount(subtotalAmount: 1000000, isCash: true);
    expect(d1Cash.percent, 1);
    expect(d1Cash.amount, 10000);
    expect(
      Invoice.calculateDiscount(subtotalAmount: 5000000, isCash: false).percent,
      0,
    );
    // 8 - 16 jt -> Tempo 2%, Cash 3% (2% + 1%).
    final d8Tempo = Invoice.calculateDiscount(subtotalAmount: 8000000, isCash: false);
    expect(d8Tempo.percent, 2);
    expect(d8Tempo.amount, 160000);
    final d16Cash = Invoice.calculateDiscount(subtotalAmount: 16000000, isCash: true);
    expect(d16Cash.percent, 3);
    expect(d16Cash.amount, 480000);
    // >= 17 jt -> Cash 5%, Tempo 2%.
    final d17Cash = Invoice.calculateDiscount(subtotalAmount: 17000000, isCash: true);
    expect(d17Cash.percent, 5);
    expect(d17Cash.amount, 850000);
    expect(
      Invoice.calculateDiscount(subtotalAmount: 17000000, isCash: false).percent,
      2,
    );

    // Date-based notes & invoice number sequence.
    expect(
      Invoice.buildNotesFromDates(shipDate: DateTime(2026, 12, 7), dueDate: null),
      'Cash',
    );
    expect(
      Invoice.buildNotesFromDates(
        shipDate: DateTime(2026, 12, 7),
        dueDate: DateTime(2027, 1, 6),
      ),
      'Tempo 30 hari',
    );
    expect(
      Invoice.nextInvoiceNumber(['CL-AF-01.202612'], date: DateTime(2026, 12, 27)),
      'CL-AF-02.202612',
    );
  });

  test('InvoiceStatus handles mapping, overdue derivation, and status updates', () async {
    expect(InvoiceStatus.fromDbValue('paid'), InvoiceStatus.paid);
    expect(InvoiceStatus.fromDbValue('partial'), InvoiceStatus.partial);
    expect(InvoiceStatus.fromDbValue('cancelled'), InvoiceStatus.cancelled);
    expect(InvoiceStatus.fromDbValue('unknown'), InvoiceStatus.unpaid);

    final pastDue = DateTime.now().subtract(const Duration(days: 2));
    final overdueInv = Invoice(
      id: 'inv-status-1',
      invoiceNumber: 'CL-AF-09.202612',
      customerName: 'Toko Jaya',
      shipDate: pastDue.subtract(const Duration(days: 7)),
      dueDate: pastDue,
      paymentStatus: InvoiceStatus.unpaid,
      subtotalAmount: 500000,
      grandTotal: 500000,
      items: const [],
    );
    expect(overdueInv.isOverdue, isTrue);
    expect(overdueInv.displayStatusLabel, 'Jatuh Tempo');
    expect(overdueInv.buildSummaryText(), contains('Status        : Jatuh Tempo'));

    final repo = InMemoryInvoiceRepository([overdueInv]);
    final paidInv = await repo.updateInvoiceStatus('inv-status-1', InvoiceStatus.paid);
    expect(paidInv.paymentStatus, InvoiceStatus.paid);
    expect(paidInv.paidAt, isNotNull);
    expect(paidInv.isOverdue, isFalse);
    expect(paidInv.displayStatusLabel, 'Lunas');

    final dbMap = paidInv.toDbMap();
    expect(dbMap['payment_status'], 'paid');
    expect(dbMap['paid_at'], isNotNull);
    final roundTrip = Invoice.fromDbMap(dbMap);
    expect(roundTrip.paymentStatus, InvoiceStatus.paid);
    expect(roundTrip.paidAt, isNotNull);

    final reverted = await repo.updateInvoiceStatus('inv-status-1', InvoiceStatus.partial);
    expect(reverted.paymentStatus, InvoiceStatus.partial);
    expect(reverted.paidAt, isNull);
    expect(reverted.isOverdue, isTrue);
  });

  testWidgets('PIN lock screen rejects wrong PIN, unlocks with 1914, and can re-lock', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MyApp(
        repository: InMemoryProductRepository(),
        orderRepository: InMemorySheetOrderRepository(),
        invoiceRepository: InMemoryInvoiceRepository(),
        mediaRepository: InMemoryMediaRepository(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('andromeda'), findsOneWidget);
    expect(find.text('Masukkan 4 digit PIN untuk masuk'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    // Wrong PIN -> shows error and stays locked.
    for (final digit in ['1', '2', '3', '4']) {
      await tester.tap(find.byKey(Key('pin_key_$digit')));
      await tester.pump();
    }
    expect(find.text('PIN salah. Silakan coba lagi.'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    // Correct PIN (1914) -> unlocks app.
    for (final digit in ['1', '9', '1', '4']) {
      await tester.tap(find.byKey(Key('pin_key_$digit')));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byTooltip('Kunci Aplikasi'), findsOneWidget);

    // Lock button returns to PIN screen.
    await tester.tap(find.byTooltip('Kunci Aplikasi'));
    await tester.pumpAndSettle();
    expect(find.text('Masukkan 4 digit PIN untuk masuk'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('Displays 4 bottom nav items, compact Master Produk summary, and hides SKU', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MyApp(
        requirePin: false,
        repository: InMemoryProductRepository(),
        orderRepository: InMemorySheetOrderRepository(),
        invoiceRepository: InMemoryInvoiceRepository(),
        mediaRepository: InMemoryMediaRepository(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Master Produk'), findsOneWidget);
    expect(find.text('Sheet Order'), findsOneWidget);
    expect(find.text('Invoice'), findsOneWidget);
    expect(find.text('Media'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // SKU must remain hidden.
    expect(find.text('CL-MTR-001'), findsNothing);
    expect(find.text('SKU'), findsNothing);

    final searchField = find.descendant(
      of: find.byType(MasterDataScreen),
      matching: find.byType(TextField),
    );
    await tester.enterText(searchField, 'FASCON');
    await tester.pumpAndSettle();
    expect(find.text('SAE 40 (API CF/SF) FASCON'), findsOneWidget);
  });

  testWidgets('Can add a new product without entering SKU', (tester) async {
    final repo = InMemoryProductRepository();
    await tester.pumpWidget(
      MyApp(
        requirePin: false,
        repository: repo,
        orderRepository: InMemorySheetOrderRepository(),
        invoiceRepository: InMemoryInvoiceRepository(),
        mediaRepository: InMemoryMediaRepository(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tambah Produk'));
    await tester.pumpAndSettle();

    expect(find.text('Kode / SKU *'), findsNothing);
    expect(find.text('PDF Spesifikasi Produk'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Nama Produk *'), 'SAE 20W50 (1L)');
    await tester.enterText(find.widgetWithText(TextFormField, 'Viskositas (SAE) *'), 'SAE 20W50');
    await tester.enterText(find.widgetWithText(TextFormField, 'Volume Kemasan *'), '1 L');
    await tester.enterText(find.widgetWithText(TextFormField, 'Volume (Liter) *'), '1');
    await tester.enterText(find.widgetWithText(TextFormField, 'Packing *'), '24*1 L Dus');
    await tester.enterText(find.widgetWithText(TextFormField, 'Harga Net / Cash (Rp)'), '1050768');
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Tambah Produk'));
    await tester.pumpAndSettle();

    final all = await repo.fetchProducts();
    expect(all.firstWhere((p) => p.name == 'SAE 20W50 (1L)').sku, 'CL-MTR-008');
  });

  testWidgets('Clicking product image icon enlarges image cleanly', (tester) async {
    final products = [
      initialMasterProducts.first.copyWith(imageUrl: _sampleDataImageUrl),
    ];
    await tester.pumpWidget(
      MyApp(
        requirePin: false,
        repository: InMemoryProductRepository(products),
        orderRepository: InMemorySheetOrderRepository(),
        invoiceRepository: InMemoryInvoiceRepository(),
        mediaRepository: InMemoryMediaRepository(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(ProductImageAvatar).first);
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.text('Tutup Gambar'));
    await tester.pumpAndSettle();
    expect(base64Decode(_sampleDataImageUrl.split(',').last).length, greaterThan(0));
  });

  testWidgets('Invoice tab loads data from Sheet Order, applies Cash discount, uses Item label, and saves', (tester) async {
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final seededOrder = SheetOrder(
      id: 'so-inv-1',
      orderNumber: 'SO-20261207-0001',
      workshopName: 'BERLIAN MOTOR',
      ownerName: 'H. Budi',
      orderDate: DateTime(2026, 12, 7),
      address: 'Jl. Raya Condet No. 84',
      phone: '0858-9221-1961',
      totalAmount: 1266414,
      items: const [
        SheetOrderItem(
          lineNo: 1,
          productName: 'Castelube Fascon SAE 10W/40 800 ml',
          quantity: 3,
          unitPrice: 73082,
          lineTotal: 219246,
        ),
        SheetOrderItem(
          lineNo: 2,
          productName: 'Castelube Fascon SAE 10W/40 1 L',
          quantity: 12,
          unitPrice: 87264,
          lineTotal: 1047168,
        ),
      ],
    );

    await tester.pumpWidget(
      MyApp(
        requirePin: false,
        repository: InMemoryProductRepository(),
        orderRepository: InMemorySheetOrderRepository([seededOrder]),
        invoiceRepository: InMemoryInvoiceRepository(),
        mediaRepository: InMemoryMediaRepository(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(NavigationDestination, 'Invoice'));
    await tester.pumpAndSettle();

    expect(find.text('Buat Invoice Baru'), findsOneWidget);
    expect(find.text('Ambil dari Sheet Order'), findsOneWidget);
    expect(find.text('PT. HAKA TAMA KHARISMA'), findsWidgets);

    // Load from Sheet Order.
    await tester.tap(find.text('Ambil dari Sheet Order'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('SO-20261207-0001'));
    await tester.pumpAndSettle();

    expect(find.text('BERLIAN MOTOR'), findsWidgets);
    expect(find.text('No. Rekening'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'BCA 1234567890 a.n. Pemilik'),
      'BCA 1234567890 a.n. H. Budi',
    );
    await tester.pumpAndSettle();

    expect(find.text('Jumlah >>>> 15 Item'), findsOneWidget);
    // Cash (jatuh tempo kosong) + subtotal 1.266.414 (>= 1 jt) -> diskon 1% = 12.664, grand total = 1.253.750.
    expect(find.text('-12.664'), findsOneWidget);
    expect(find.text('1.253.750'), findsOneWidget);

    // Save invoice.
    final saveBtn = find.text('Simpan Invoice');
    await tester.ensureVisible(saveBtn);
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();

    expect(find.textContaining('Pratinjau Invoice'), findsOneWidget);
    expect(
      find.text('No. Rekening : BCA 1234567890 a.n. H. Budi'),
      findsOneWidget,
    );
    expect(find.text('BELUM LUNAS'), findsOneWidget);
    expect(find.textContaining('Jumlah >>>> 15 Item'), findsWidgets);
    await tester.tap(find.widgetWithText(FilledButton, 'Tutup'));
    await tester.pumpAndSettle();

    expect(find.text('Riwayat (1)'), findsOneWidget);
    await tester.tap(find.text('Riwayat (1)'));
    await tester.pumpAndSettle();

    expect(find.text('Belum Lunas (1)'), findsOneWidget);
    expect(find.text('Lunas (0)'), findsOneWidget);
    await tester.tap(find.text('Tandai Lunas'));
    await tester.pumpAndSettle();

    expect(find.text('Belum Lunas (0)'), findsOneWidget);
    expect(find.text('Lunas (1)'), findsOneWidget);
  });

  testWidgets('Media tab displays local video library items', (tester) async {
    final mediaRepo = InMemoryMediaRepository([
      MediaVideo(
        id: 'vid-1',
        title: 'Panduan Oli Castelube',
        fileName: 'training.mp4',
        localPath: '/local/training.mp4',
        fileSizeBytes: 12 * 1024 * 1024,
        createdAt: DateTime(2026, 12, 26),
      ),
    ]);

    await tester.pumpWidget(
      MyApp(
        requirePin: false,
        repository: InMemoryProductRepository(),
        orderRepository: InMemorySheetOrderRepository(),
        invoiceRepository: InMemoryInvoiceRepository(),
        mediaRepository: mediaRepo,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(NavigationDestination, 'Media'));
    await tester.pumpAndSettle();

    expect(find.text('Panduan Oli Castelube'), findsOneWidget);
    expect(find.text('1 Video'), findsOneWidget);
    expect(find.text('Lokal'), findsOneWidget);
  });

  test('Invoice and SheetOrder PDF exports generate valid PDF bytes', () async {
    final order = SheetOrder(
      id: 'ord-pdf-1',
      orderNumber: 'SO-20261226-0001',
      workshopName: 'Berlian Motor',
      ownerName: 'H. Budi',
      orderDate: DateTime(2026, 12, 26),
      address: 'Condet',
      phone: '0858-9221-1961',
      totalAmount: 1000000,
      items: const [
        SheetOrderItem(
          lineNo: 1,
          productName: 'SAE 10W40 (1L)',
          quantity: 10,
          unitPrice: 100000,
          lineTotal: 1000000,
        ),
      ],
    );
    final soPdf = await buildSheetOrderPdfBytes(order);
    expect(String.fromCharCodes(soPdf.take(4)), '%PDF');

    final inv = Invoice(
      id: 'inv-pdf-1',
      invoiceNumber: 'CL-AF-01.202612',
      customerName: 'BERLIAN MOTOR',
      customerAddress: 'Jl. Raya Condet No. 84',
      customerPhone: '0858-9221-1961',
      customerBankAccount: 'BCA 1234567890 a.n. H. Budi',
      shipDate: DateTime(2026, 12, 7),
      dueDate: null,
      notes: 'Cash',
      subtotalAmount: 1266414,
      discountPercent: 1,
      discountAmount: 12664,
      grandTotal: 1253750,
      items: const [
        InvoiceItem(
          lineNo: 1,
          productName: 'Castelube Fascon SAE 10W/40 800 ml',
          quantity: 3,
          unit: 'Botol',
          unitPrice: 73082,
          lineTotal: 219246,
        ),
        InvoiceItem(
          lineNo: 2,
          productName: 'Castelube Fascon SAE 10W/40 1 L',
          quantity: 12,
          unit: 'Botol',
          unitPrice: 87264,
          lineTotal: 1047168,
        ),
      ],
    );
    expect(inv.toDbMap()['customer_bank_account'], 'BCA 1234567890 a.n. H. Budi');
    expect(
      Invoice.fromDbMap(inv.toDbMap()).customerBankAccount,
      'BCA 1234567890 a.n. H. Budi',
    );
    expect(
      inv.buildSummaryText(),
      contains('No. Rekening  : BCA 1234567890 a.n. H. Budi'),
    );
    final invPdf = await buildInvoicePdfBytes(inv);
    expect(invPdf.length, greaterThan(500));
    expect(String.fromCharCodes(invPdf.take(4)), '%PDF');

    final paidPdf = await buildInvoicePdfBytes(
      inv.copyWith(
        customerAddress: 'Jl. Raya Condet No. 84\nKec. Kramat Jati, Jakarta Timur\nDKI Jakarta 13530',
        paymentStatus: InvoiceStatus.paid,
        paidAt: DateTime(2026, 12, 8),
      ),
    );
    expect(paidPdf.length, greaterThan(500));
    expect(String.fromCharCodes(paidPdf.take(4)), '%PDF');
  });
}
