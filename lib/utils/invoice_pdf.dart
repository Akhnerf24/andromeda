import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/invoice.dart';
import '../widgets/signature_pad_field.dart';

Future<Uint8List> buildInvoicePdfBytes(
  Invoice invoice, {
  int minRows = 5,
  Uint8List? logoBytesOverride,
}) async {
  Uint8List? logoBytes = logoBytesOverride;
  if (logoBytes == null) {
    try {
      final data =
          await rootBundle.load('assets/images/castelube_invoice_logo.png');
      logoBytes = data.buffer.asUint8List();
    } catch (_) {
      // Fallback text logo jika asset tidak tersedia di lingkungan test.
    }
  }

  final marketingSig = decodeSignatureDataUrl(invoice.marketingSignature);
  final customerSig = decodeSignatureDataUrl(invoice.customerSignature);

  final doc = pw.Document(
    title: 'Sales Invoice ${invoice.invoiceNumber}',
    author: invoice.companyName,
  );

  final totalRows = invoice.items.length > minRows ? invoice.items.length : minRows;

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(26),
      build: (context) => [
        // Logo Invoice CASTELUBE High Performance Lubricant + Status badge
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Expanded(
              child: logoBytes != null
                  ? pw.Image(
                      pw.MemoryImage(logoBytes),
                      height: 44,
                      fit: pw.BoxFit.contain,
                      alignment: pw.Alignment.centerLeft,
                    )
                  : pw.Row(
                      children: [
                        pw.Text(
                          'CASTELUBE ',
                          style: pw.TextStyle(
                            fontSize: 22,
                            fontWeight: pw.FontWeight.bold,
                            fontStyle: pw.FontStyle.italic,
                          ),
                        ),
                        pw.Text(
                          'High Performance Lubricant',
                          style: pw.TextStyle(
                            fontSize: 13,
                            fontWeight: pw.FontWeight.bold,
                            fontStyle: pw.FontStyle.italic,
                            color: PdfColors.red700,
                          ),
                        ),
                      ],
                    ),
            ),
            pw.SizedBox(width: 10),
            _pdfStatusBadge(invoice),
          ],
        ),
        pw.SizedBox(height: 6),
        // Kotak header 2 kolom menggunakan Table agar garis vertikal selalu menyatu penuh
        pw.Table(
          border: const pw.TableBorder(
            left: pw.BorderSide(color: PdfColors.black, width: 1.5),
            right: pw.BorderSide(color: PdfColors.black, width: 1.5),
            top: pw.BorderSide(color: PdfColors.black, width: 1.5),
            bottom: pw.BorderSide(color: PdfColors.black, width: 1.5),
            verticalInside: pw.BorderSide(color: PdfColors.black, width: 0.9),
          ),
          columnWidths: const {
            0: pw.FlexColumnWidth(42),
            1: pw.FlexColumnWidth(58),
          },
          children: [
            pw.TableRow(
              children: [
                // Kiri: PT, alamat, tanggal kirim, jatuh tempo & no rekening
                pw.Padding(
                  padding: const pw.EdgeInsets.fromLTRB(6, 5, 8, 6),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        invoice.companyName,
                        style: pw.TextStyle(
                          fontSize: 10.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        invoice.companyAddress,
                        style: const pw.TextStyle(fontSize: 9.2),
                      ),
                      pw.SizedBox(height: 18),
                      pw.Text(
                        'Tanggal Kirim : ${invoice.formattedShipDate}',
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          fontStyle: pw.FontStyle.italic,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        invoice.dueDate != null
                            ? 'Tanggal Jatuh Tempo : ${invoice.formattedDueDate}'
                            : 'Tanggal Jatuh Tempo : - (Cash)',
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          fontStyle: pw.FontStyle.italic,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'No. Rekening : ${invoice.customerBankAccount.isEmpty ? '-' : invoice.customerBankAccount}',
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          fontStyle: pw.FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                ),
                // Kanan: Sales Invoice No, Pelanggan, Alamat, HP, Keterangan
                pw.Padding(
                  padding: const pw.EdgeInsets.fromLTRB(8, 5, 8, 6),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _infoRow('Sales Invoice No', invoice.invoiceNumber),
                      _infoRow('Pelanggan', invoice.customerName, boldValue: true),
                      _infoRow(
                        'Alamat',
                        invoice.customerAddress.isEmpty ? '-' : invoice.customerAddress,
                      ),
                      _infoRow(
                        'HP',
                        invoice.customerPhone.isEmpty ? '-' : invoice.customerPhone,
                      ),
                      pw.SizedBox(height: 12),
                      _infoRow(
                        'Keterangan',
                        invoice.notes.isEmpty ? '-' : invoice.notes,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 3),
        // Tabel barang
        pw.Table(
          border: const pw.TableBorder(
            left: pw.BorderSide(color: PdfColors.black, width: 1.5),
            right: pw.BorderSide(color: PdfColors.black, width: 1.5),
            top: pw.BorderSide(color: PdfColors.black, width: 1.5),
            bottom: pw.BorderSide(color: PdfColors.black, width: 1.2),
            verticalInside:
                pw.BorderSide(color: PdfColors.black, width: 0.7),
          ),
          columnWidths: const {
            0: pw.FixedColumnWidth(28),
            1: pw.FlexColumnWidth(3.2),
            2: pw.FixedColumnWidth(54),
            3: pw.FixedColumnWidth(56),
            4: pw.FixedColumnWidth(82),
            5: pw.FixedColumnWidth(88),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(
                border: pw.Border(
                  bottom: pw.BorderSide(color: PdfColors.black, width: 1.1),
                ),
              ),
              children: [
                _th('No'),
                _th('Nama Barang'),
                _th('Jumlah'),
                _th('Satuan'),
                _th('Harga'),
                _th('Total'),
              ],
            ),
            for (var i = 0; i < totalRows; i++)
              _buildRow(i, i < invoice.items.length ? invoice.items[i] : null),
          ],
        ),
        // Baris Jumlah >>>> X Item + Total/Diskon/Grand Total menggunakan Table agar garis vertikal penuh
        pw.Table(
          border: const pw.TableBorder(
            left: pw.BorderSide(color: PdfColors.black, width: 1.5),
            right: pw.BorderSide(color: PdfColors.black, width: 1.5),
            bottom: pw.BorderSide(color: PdfColors.black, width: 1.5),
            verticalInside: pw.BorderSide(color: PdfColors.black, width: 0.8),
          ),
          columnWidths: const {
            0: pw.FlexColumnWidth(42),
            1: pw.FlexColumnWidth(58),
          },
          children: [
            pw.TableRow(
              children: [
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: pw.Text(
                    '*  Jumlah >>>> ${invoice.totalQuantity} Item',
                    style: pw.TextStyle(
                      fontSize: 9.8,
                      fontWeight: pw.FontWeight.bold,
                      fontStyle: pw.FontStyle.italic,
                    ),
                  ),
                ),
                pw.Column(
                  children: [
                    _totalRow('Total :', invoice.formattedSubtotal),
                    if (invoice.hasDiscount)
                      _totalRow(
                        'Diskon (${invoice.formattedDiscountPercent}) :',
                        '-${invoice.formattedDiscountAmount}',
                        color: PdfColor.fromHex('#2E7D32'),
                      ),
                    pw.Container(height: 0.8, color: PdfColors.black),
                    _totalRow(
                      'Grand Total :',
                      invoice.formattedGrandTotal,
                      bold: true,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            invoice.displayCityDate,
            style: pw.TextStyle(
              fontSize: 10,
              fontStyle: pw.FontStyle.italic,
            ),
          ),
        ),
        pw.SizedBox(height: 10),
        // Tanda tangan Hormat Kami (Marketing) & Customer
        pw.Row(
          children: [
            pw.Expanded(
              child: _pdfSignBlock(
                topText: 'Hormat Kami,',
                bottomText: invoice.marketingName.isEmpty
                    ? 'Marketing'
                    : invoice.marketingName,
                bytes: marketingSig,
              ),
            ),
            pw.SizedBox(width: 60),
            pw.Expanded(
              child: _pdfSignBlock(
                topText: ' ',
                bottomText: invoice.customerSignerName.isEmpty
                    ? 'Customer'
                    : invoice.customerSignerName,
                bytes: customerSig,
              ),
            ),
          ],
        ),
      ],
    ),
  );

  return doc.save();
}

pw.Widget _pdfStatusBadge(Invoice invoice) {
  final PdfColor fg;
  final PdfColor bg;
  if (invoice.isOverdue) {
    fg = PdfColor.fromHex('#C62828');
    bg = PdfColor.fromHex('#FFEBEE');
  } else {
    switch (invoice.paymentStatus) {
      case InvoiceStatus.paid:
        fg = PdfColor.fromHex('#2E7D32');
        bg = PdfColor.fromHex('#E8F5E9');
        break;
      case InvoiceStatus.partial:
        fg = PdfColor.fromHex('#1565C0');
        bg = PdfColor.fromHex('#E3F2FD');
        break;
      case InvoiceStatus.cancelled:
        fg = PdfColor.fromHex('#616161');
        bg = PdfColor.fromHex('#EEEEEE');
        break;
      case InvoiceStatus.unpaid:
        fg = PdfColor.fromHex('#E65100');
        bg = PdfColor.fromHex('#FFF8E1');
        break;
    }
  }

  return pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
    decoration: pw.BoxDecoration(
      color: bg,
      borderRadius: pw.BorderRadius.circular(4),
      border: pw.Border.all(color: fg, width: 1.1),
    ),
    child: pw.Text(
      invoice.displayStatusLabel.toUpperCase(),
      style: pw.TextStyle(
        fontSize: 9.2,
        fontWeight: pw.FontWeight.bold,
        color: fg,
      ),
    ),
  );
}

pw.Widget _infoRow(String label, String value, {bool boldValue = false}) {
  return pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 2),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 108,
          child: pw.Text(label, style: const pw.TextStyle(fontSize: 9.2)),
        ),
        pw.Text(': ', style: const pw.TextStyle(fontSize: 9.2)),
        pw.Expanded(
          child: pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 9.2,
              fontWeight: boldValue ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ),
      ],
    ),
  );
}

pw.Widget _th(String text) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
    child: pw.Text(
      text,
      textAlign: pw.TextAlign.center,
      style: pw.TextStyle(
        fontSize: 9.5,
        fontWeight: pw.FontWeight.bold,
      ),
    ),
  );
}

pw.TableRow _buildRow(int index, InvoiceItem? item) {
  return pw.TableRow(
    children: [
      _td(
        item != null ? '${index + 1}' : ' ',
        align: pw.Alignment.center,
      ),
      _td(item?.productName ?? ' '),
      _td(
        item != null ? item.quantity.toString() : ' ',
        align: pw.Alignment.center,
      ),
      _td(item?.unit ?? ' ', align: pw.Alignment.center),
      _td(
        item != null ? item.formattedUnitPrice : ' ',
        align: pw.Alignment.centerRight,
      ),
      _td(
        item != null ? item.formattedLineTotal : ' ',
        align: pw.Alignment.centerRight,
      ),
    ],
  );
}

pw.Widget _td(String text, {pw.Alignment align = pw.Alignment.centerLeft}) {
  return pw.Container(
    constraints: const pw.BoxConstraints(minHeight: 19),
    alignment: align,
    padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
    child: pw.Text(text, style: const pw.TextStyle(fontSize: 9.2)),
  );
}

pw.Widget _totalRow(
  String label,
  String value, {
  bool bold = false,
  PdfColor? color,
}) {
  final textColor = color ?? PdfColors.black;
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    child: pw.Row(
      children: [
        pw.Expanded(
          child: pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 9.8,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: textColor,
            ),
          ),
        ),
        pw.Text(
          value,
          style: pw.TextStyle(
            fontSize: bold ? 10.5 : 9.8,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            color: textColor,
          ),
        ),
      ],
    ),
  );
}

pw.Widget _pdfSignBlock({
  required String topText,
  required String bottomText,
  Uint8List? bytes,
}) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.center,
    children: [
      pw.Text(topText, style: const pw.TextStyle(fontSize: 9.5)),
      pw.SizedBox(height: 6),
      pw.Container(
        height: 54,
        alignment: pw.Alignment.center,
        child: bytes != null
            ? pw.Image(pw.MemoryImage(bytes), fit: pw.BoxFit.contain)
            : pw.SizedBox.shrink(),
      ),
      pw.Text(
        bottomText,
        style: pw.TextStyle(
          fontSize: 9.8,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    ],
  );
}

String buildInvoicePdfFileName(Invoice invoice) {
  final safeNo =
      invoice.invoiceNumber.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  final safeCust = invoice.customerName
      .trim()
      .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_');
  if (safeCust.isEmpty) return 'Invoice_$safeNo.pdf';
  return 'Invoice_${safeNo}_$safeCust.pdf';
}

Future<void> downloadInvoicePdf(Invoice invoice, {int minRows = 5}) async {
  final bytes = await buildInvoicePdfBytes(invoice, minRows: minRows);
  final fileName = buildInvoicePdfFileName(invoice);
  await Printing.sharePdf(bytes: bytes, filename: fileName);
}
