import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/sheet_order.dart';
import '../widgets/signature_pad_field.dart';

/// Membangun dokumen PDF A4 Sheet Order sesuai format resmi CASTELUBE lengkap
/// dengan logo gambar lampiran dan tanda tangan digital Penjual & Pembeli.
Future<Uint8List> buildSheetOrderPdfBytes(
  SheetOrder order, {
  int minRows = 7,
  Uint8List? logoBytesOverride,
}) async {
  Uint8List? logoBytes = logoBytesOverride;
  if (logoBytes == null) {
    try {
      final data = await rootBundle.load('assets/images/castelube_logo.png');
      logoBytes = data.buffer.asUint8List();
    } catch (_) {
      // Fallback ke logo vektor jika asset belum tersedia di konteks test.
    }
  }

  final sellerSigBytes = decodeSignatureDataUrl(order.sellerSignature);
  final buyerSigBytes = decodeSignatureDataUrl(order.buyerSignature);

  final doc = pw.Document(
    title: 'Sheet Order ${order.orderNumber}',
    author: 'CASTELUBE - ANDROFA',
  );

  final navy = PdfColor.fromHex('#1E3A5F');
  final labelBg = PdfColor.fromHex('#F1F4F8');
  final totalBg = PdfColor.fromHex('#EAECEF');
  final borderColor = PdfColor.fromHex('#BDC5CE');
  final tableBorderColor = PdfColor.fromHex('#D1D5DB');
  final zebraBg = PdfColor.fromHex('#FAFAFB');
  final logoRed = PdfColor.fromHex('#D6454B');
  final logoGray = PdfColor.fromHex('#7A8087');

  final totalRows = order.items.length > minRows ? order.items.length : minRows;

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      build: (context) => [
        // Logo gambar CASTELUBE LUBRICANTS
        if (logoBytes != null)
          pw.ClipRRect(
            horizontalRadius: 6,
            verticalRadius: 6,
            child: pw.Image(
              pw.MemoryImage(logoBytes),
              height: 54,
              fit: pw.BoxFit.contain,
            ),
          )
        else
          _buildPdfLogoFallback(logoGray: logoGray, logoRed: logoRed),
        pw.SizedBox(height: 16),
        pw.Text(
          'SHEET ORDER',
          style: pw.TextStyle(
            fontSize: 18,
            fontWeight: pw.FontWeight.bold,
            color: navy,
          ),
        ),
        pw.SizedBox(height: 10),
        // Tabel informasi bengkel & pemilik
        pw.Table(
          border: pw.TableBorder.all(color: borderColor, width: 0.7),
          columnWidths: const {
            0: pw.FlexColumnWidth(1.25),
            1: pw.FlexColumnWidth(2.4),
            2: pw.FlexColumnWidth(1.25),
            3: pw.FlexColumnWidth(1.8),
          },
          children: [
            pw.TableRow(
              children: [
                _metaCell('Nama Bengkel :', navy: navy, bg: labelBg, isLabel: true),
                _metaCell(order.workshopName.isEmpty ? '-' : order.workshopName, navy: navy),
                _metaCell('Tanggal Order :', navy: navy, bg: labelBg, isLabel: true),
                _metaCell(order.formattedOrderDate, navy: navy),
              ],
            ),
            pw.TableRow(
              children: [
                _metaCell('Nama Pemilik :', navy: navy, bg: labelBg, isLabel: true),
                _metaCell(order.ownerName.isEmpty ? '-' : order.ownerName, navy: navy),
                _metaCell('No. Tlp :', navy: navy, bg: labelBg, isLabel: true),
                _metaCell(order.phone.isEmpty ? '-' : order.phone, navy: navy),
              ],
            ),
            pw.TableRow(
              children: [
                _metaCell('Alamat :', navy: navy, bg: labelBg, isLabel: true),
                _metaCell(order.address.isEmpty ? '-' : order.address, navy: navy),
                _metaCell('No. Order :', navy: navy, bg: labelBg, isLabel: true),
                _metaCell(order.orderNumber, navy: navy),
              ],
            ),
            pw.TableRow(
              children: [
                _metaCell('Jenis Produk :', navy: navy, bg: labelBg, isLabel: true),
                _metaCell(order.displayProductCategory, navy: navy),
                _metaCell('Jumlah Item :', navy: navy, bg: labelBg, isLabel: true),
                _metaCell(
                  '${order.items.length} item (${order.totalQuantity} pcs)',
                  navy: navy,
                ),
              ],
            ),
            if (order.hasLocation)
              pw.TableRow(
                children: [
                  _metaCell('Titik Lokasi :', navy: navy, bg: labelBg, isLabel: true),
                  _metaCell(order.displayLocation, navy: navy),
                  _metaCell('Koordinat :', navy: navy, bg: labelBg, isLabel: true),
                  _metaCell(order.formattedCoordinates ?? '-', navy: navy),
                ],
              ),
            pw.TableRow(
              children: [
                _metaCell('Catatan :', navy: navy, bg: labelBg, isLabel: true),
                _metaCell(order.notes?.trim() ?? '', navy: navy),
                _metaCell('Total :', navy: navy, bg: labelBg, isLabel: true),
                _metaCell(order.formattedTotalRupiah, navy: navy),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 16),
        // Tabel produk
        pw.Table(
          border: pw.TableBorder.all(color: tableBorderColor, width: 0.7),
          columnWidths: const {
            0: pw.FixedColumnWidth(32),
            1: pw.FlexColumnWidth(3.2),
            2: pw.FixedColumnWidth(54),
            3: pw.FixedColumnWidth(96),
            4: pw.FixedColumnWidth(96),
          },
          children: [
            pw.TableRow(
              decoration: pw.BoxDecoration(color: navy),
              children: [
                _headerCell('No', align: pw.TextAlign.center),
                _headerCell('Nama Produk', align: pw.TextAlign.center),
                _headerCell('Jumlah', align: pw.TextAlign.center),
                _headerCell('Harga Satuan', align: pw.TextAlign.center),
                _headerCell('Total', align: pw.TextAlign.center),
              ],
            ),
            for (var i = 0; i < totalRows; i++)
              _buildItemRow(
                index: i,
                item: i < order.items.length ? order.items[i] : null,
                bg: i.isOdd ? zebraBg : PdfColors.white,
              ),
            pw.TableRow(
              decoration: pw.BoxDecoration(color: totalBg),
              children: [
                pw.SizedBox(height: 28),
                pw.SizedBox(height: 28),
                pw.SizedBox(height: 28),
                pw.Container(
                  alignment: pw.Alignment.centerRight,
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: pw.Text(
                    'TOTAL :',
                    style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                      color: navy,
                      decoration: pw.TextDecoration.underline,
                    ),
                  ),
                ),
                pw.Container(
                  alignment: pw.Alignment.centerRight,
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: pw.Text(
                    order.formattedTotalAmount,
                    style: pw.TextStyle(
                      fontSize: 11.5,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.black,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 16),
        // Syarat Penjualan
        pw.Text(
          SheetOrderTerms.title,
          style: pw.TextStyle(
            fontSize: 10.5,
            fontWeight: pw.FontWeight.bold,
            color: navy,
            decoration: pw.TextDecoration.underline,
          ),
        ),
        pw.SizedBox(height: 4),
        for (var i = 0; i < SheetOrderTerms.items.length; i++)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 2),
            child: pw.Text(
              '${i + 1}. ${SheetOrderTerms.items[i]}',
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800),
            ),
          ),
        pw.SizedBox(height: 24),
        // Kolom tanda tangan Penjual (Androfa) & Pembeli
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            _buildPdfSignatureBox(
              role: 'Penjual',
              name: 'Androfa',
              signatureBytes: sellerSigBytes,
              navy: navy,
              borderColor: tableBorderColor,
            ),
            pw.SizedBox(width: 24),
            _buildPdfSignatureBox(
              role: 'Pembeli',
              name: order.displayBuyerName.isEmpty
                  ? '( ........................... )'
                  : order.displayBuyerName,
              signatureBytes: buyerSigBytes,
              navy: navy,
              borderColor: tableBorderColor,
            ),
          ],
        ),
        if (order.openStreetMapUrl != null) ...[
          pw.SizedBox(height: 14),
          pw.Text(
            'Tautan Peta (OpenStreetMap): ${order.openStreetMapUrl}',
            style: pw.TextStyle(
              fontSize: 8.5,
              color: navy,
              decoration: pw.TextDecoration.underline,
            ),
          ),
        ],
      ],
    ),
  );

  return doc.save();
}

pw.Widget _buildPdfSignatureBox({
  required String role,
  required String name,
  required Uint8List? signatureBytes,
  required PdfColor navy,
  required PdfColor borderColor,
}) {
  return pw.Expanded(
    child: pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: borderColor, width: 0.7),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text(
            role,
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: navy,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Container(
            height: 62,
            alignment: pw.Alignment.center,
            child: signatureBytes != null
                ? pw.Image(
                    pw.MemoryImage(signatureBytes),
                    fit: pw.BoxFit.contain,
                  )
                : pw.SizedBox.shrink(),
          ),
          pw.Container(
            height: 0.7,
            color: borderColor,
            margin: const pw.EdgeInsets.symmetric(horizontal: 10),
          ),
          pw.SizedBox(height: 5),
          pw.Text(
            name,
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.black,
            ),
          ),
        ],
      ),
    ),
  );
}

pw.Widget _buildPdfLogoFallback({
  required PdfColor logoGray,
  required PdfColor logoRed,
}) {
  return pw.Row(
    mainAxisSize: pw.MainAxisSize.min,
    crossAxisAlignment: pw.CrossAxisAlignment.center,
    children: [
      pw.Text(
        'C',
        style: pw.TextStyle(
          fontSize: 24,
          fontWeight: pw.FontWeight.bold,
          fontStyle: pw.FontStyle.italic,
          color: logoGray,
        ),
      ),
      pw.SizedBox(width: 2),
      pw.SizedBox(
        width: 20,
        height: 20,
        child: pw.CustomPaint(
          size: const PdfPoint(20, 20),
          painter: (PdfGraphics canvas, PdfPoint size) {
            final cx = size.x / 2;
            final cy = size.y / 2;
            final r = size.x / 2;
            canvas
              ..setFillColor(logoRed)
              ..drawEllipse(cx, cy, r, r)
              ..fillPath()
              ..setStrokeColor(logoGray)
              ..setLineWidth(1.4)
              ..drawEllipse(cx, cy, r - 0.7, r - 0.7)
              ..strokePath()
              ..setFillColor(PdfColors.white)
              ..moveTo(size.x * 0.24, size.y * 0.72)
              ..lineTo(size.x * 0.76, size.y * 0.72)
              ..lineTo(size.x * 0.50, size.y * 0.20)
              ..closePath()
              ..fillPath();
          },
        ),
      ),
      pw.SizedBox(width: 2),
      pw.Text(
        'STELUBE',
        style: pw.TextStyle(
          fontSize: 24,
          fontWeight: pw.FontWeight.bold,
          fontStyle: pw.FontStyle.italic,
          color: logoGray,
          letterSpacing: 0.8,
        ),
      ),
    ],
  );
}

pw.Widget _metaCell(
  String text, {
  required PdfColor navy,
  PdfColor? bg,
  bool isLabel = false,
}) {
  return pw.Container(
    color: bg ?? PdfColors.white,
    padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6),
    child: pw.Text(
      text,
      style: pw.TextStyle(
        fontSize: 9.5,
        fontWeight: isLabel ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: isLabel ? navy : PdfColors.black,
      ),
    ),
  );
}

pw.Widget _headerCell(String text, {pw.TextAlign align = pw.TextAlign.left}) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 8),
    child: pw.Text(
      text,
      textAlign: align,
      style: pw.TextStyle(
        fontSize: 10,
        fontWeight: pw.FontWeight.bold,
        color: PdfColors.white,
      ),
    ),
  );
}

pw.TableRow _buildItemRow({
  required int index,
  required SheetOrderItem? item,
  required PdfColor bg,
}) {
  return pw.TableRow(
    decoration: pw.BoxDecoration(color: bg),
    children: [
      _dataCell('${index + 1}', align: pw.Alignment.center),
      _dataCell(item?.productName ?? '', bold: true),
      _dataCell(item != null ? item.quantity.toString() : '', align: pw.Alignment.center),
      _dataCell(item != null ? item.formattedUnitPrice : '', bold: item != null),
      _dataCell(item != null ? item.formattedLineTotal : '', align: pw.Alignment.centerRight),
    ],
  );
}

pw.Widget _dataCell(
  String text, {
  pw.Alignment align = pw.Alignment.centerLeft,
  bool bold = false,
}) {
  return pw.Container(
    constraints: const pw.BoxConstraints(minHeight: 24),
    alignment: align,
    padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 5),
    child: pw.Text(
      text,
      style: pw.TextStyle(
        fontSize: 9.5,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: PdfColors.black,
      ),
    ),
  );
}

/// Menghasilkan nama file PDF yang aman dari karakter khusus.
String buildSheetOrderPdfFileName(SheetOrder order) {
  final safeOrderNo =
      order.orderNumber.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  final safeWorkshop = order.workshopName
      .trim()
      .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_');
  if (safeWorkshop.isEmpty) {
    return 'SheetOrder_$safeOrderNo.pdf';
  }
  return 'SheetOrder_${safeOrderNo}_$safeWorkshop.pdf';
}

/// Export & download PDF Sheet Order (di Web langsung download, di mobile/desktop
/// membuka save/share dialog bawaan OS).
Future<void> downloadSheetOrderPdf(SheetOrder order, {int minRows = 7}) async {
  final bytes = await buildSheetOrderPdfBytes(order, minRows: minRows);
  final filename = buildSheetOrderPdfFileName(order);
  await Printing.sharePdf(bytes: bytes, filename: filename);
}
