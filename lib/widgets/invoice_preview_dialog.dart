import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/invoice.dart';
import '../utils/formatters.dart';
import '../utils/invoice_pdf.dart';
import '../utils/whatsapp_launcher.dart';
import 'signature_pad_field.dart';

Future<void> showInvoicePreviewDialog(
  BuildContext context, {
  required Invoice invoice,
  int minRows = 5,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _InvoicePreviewDialog(
      invoice: invoice,
      minRows: minRows,
    ),
  );
}

class _InvoicePreviewDialog extends StatefulWidget {
  const _InvoicePreviewDialog({
    required this.invoice,
    this.minRows = 5,
  });

  final Invoice invoice;
  final int minRows;

  @override
  State<_InvoicePreviewDialog> createState() => _InvoicePreviewDialogState();
}

class _InvoicePreviewDialogState extends State<_InvoicePreviewDialog> {
  bool _isExportingPdf = false;

  Future<void> _copySummary() async {
    await Clipboard.setData(
      ClipboardData(text: widget.invoice.buildSummaryText()),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Ringkasan Invoice disalin ke clipboard.'),
        ),
      );
  }

  Future<void> _exportPdf() async {
    setState(() => _isExportingPdf = true);
    try {
      await downloadInvoicePdf(widget.invoice, minRows: widget.minRows);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'PDF ${buildInvoicePdfFileName(widget.invoice)} siap diunduh / dibagikan.',
            ),
          ),
        );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Gagal export PDF Invoice: $error'),
            backgroundColor: const Color(0xFFC62828),
          ),
        );
    } finally {
      if (mounted) setState(() => _isExportingPdf = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final invoice = widget.invoice;
    final totalRows =
        invoice.items.length > widget.minRows ? invoice.items.length : widget.minRows;
    final marketingSig = decodeSignatureDataUrl(invoice.marketingSignature);
    final customerSig = decodeSignatureDataUrl(invoice.customerSignature);

    return Dialog(
      backgroundColor: const Color(0xFFF3F4F6),
      insetPadding: const EdgeInsets.all(14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 780),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: const BoxDecoration(
                color: Color(0xFF1E242B),
                borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.description_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Pratinjau Invoice • ${invoice.invoiceNumber}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFD1D5DB)),
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: 680,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Image.asset(
                                  'assets/images/castelube_invoice_logo.png',
                                  height: 44,
                                  alignment: Alignment.centerLeft,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) => const Text(
                                    'CASTELUBE High Performance Lubricant',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              _statusBadge(invoice),
                            ],
                          ),
                          const SizedBox(height: 6),
                          // Header box
                          Container(
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.black, width: 1.5),
                            ),
                            child: IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    flex: 42,
                                    child: Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: const BoxDecoration(
                                        border: Border(
                                          right: BorderSide(
                                            color: Colors.black,
                                            width: 0.9,
                                          ),
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            invoice.companyName,
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            invoice.companyAddress,
                                            style: const TextStyle(fontSize: 11),
                                          ),
                                          const SizedBox(height: 18),
                                          Text(
                                            'Tanggal Kirim : ${invoice.formattedShipDate}',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontStyle: FontStyle.italic,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            invoice.dueDate != null
                                                ? 'Tanggal Jatuh Tempo : ${invoice.formattedDueDate}'
                                                : 'Tanggal Jatuh Tempo : - (Cash)',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontStyle: FontStyle.italic,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'No. Rekening : ${invoice.customerBankAccount.isEmpty ? '-' : invoice.customerBankAccount}',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontStyle: FontStyle.italic,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 58,
                                    child: Padding(
                                      padding: const EdgeInsets.all(8),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          _metaRow(
                                            'Sales Invoice No',
                                            invoice.invoiceNumber,
                                          ),
                                          _metaRow(
                                            'Pelanggan',
                                            invoice.customerName,
                                            bold: true,
                                          ),
                                          _metaRow(
                                            'Alamat',
                                            invoice.customerAddress.isEmpty
                                                ? '-'
                                                : invoice.customerAddress,
                                          ),
                                          _phoneMetaRow(
                                            context,
                                            invoice.customerPhone,
                                          ),
                                          const SizedBox(height: 12),
                                          _metaRow(
                                            'Keterangan',
                                            invoice.notes.isEmpty
                                                ? '-'
                                                : invoice.notes,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          // Items table
                          Table(
                            border: const TableBorder(
                              left: BorderSide(color: Colors.black, width: 1.5),
                              right: BorderSide(color: Colors.black, width: 1.5),
                              top: BorderSide(color: Colors.black, width: 1.5),
                              bottom: BorderSide(color: Colors.black, width: 1.2),
                              verticalInside: BorderSide(
                                color: Colors.black,
                                width: 0.7,
                              ),
                            ),
                            columnWidths: const {
                              0: FixedColumnWidth(36),
                              1: FlexColumnWidth(3.2),
                              2: FixedColumnWidth(64),
                              3: FixedColumnWidth(68),
                              4: FixedColumnWidth(96),
                              5: FixedColumnWidth(104),
                            },
                            children: [
                              const TableRow(
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: Colors.black,
                                      width: 1.2,
                                    ),
                                  ),
                                ),
                                children: [
                                  _Th('No'),
                                  _Th('Nama Barang'),
                                  _Th('Jumlah'),
                                  _Th('Satuan'),
                                  _Th('Harga'),
                                  _Th('Total'),
                                ],
                              ),
                              for (var i = 0; i < totalRows; i++)
                                _itemRow(
                                  i,
                                  i < invoice.items.length
                                      ? invoice.items[i]
                                      : null,
                                ),
                            ],
                          ),
                          // Summary bar + Total/Diskon/Grand Total
                          Container(
                            decoration: const BoxDecoration(
                              border: Border(
                                left: BorderSide(color: Colors.black, width: 1.5),
                                right: BorderSide(color: Colors.black, width: 1.5),
                                bottom: BorderSide(color: Colors.black, width: 1.5),
                              ),
                            ),
                            child: IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    flex: 42,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 7,
                                      ),
                                      decoration: const BoxDecoration(
                                        border: Border(
                                          right: BorderSide(color: Colors.black),
                                        ),
                                      ),
                                      child: Text(
                                        '*  Jumlah >>>> ${invoice.totalQuantity} Item',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          fontStyle: FontStyle.italic,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 58,
                                    child: Column(
                                      children: [
                                        _totalLine(
                                          'Total :',
                                          invoice.formattedSubtotal,
                                        ),
                                        if (invoice.hasDiscount)
                                          _totalLine(
                                            'Diskon (${invoice.formattedDiscountPercent}) :',
                                            '-${invoice.formattedDiscountAmount}',
                                            color: const Color(0xFF2E7D32),
                                          ),
                                        const Divider(
                                          height: 1,
                                          color: Colors.black,
                                        ),
                                        _totalLine(
                                          'Grand Total :',
                                          invoice.formattedGrandTotal,
                                          bold: true,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              invoice.displayCityDate,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _signPreview(
                                  'Hormat Kami,',
                                  invoice.marketingName.isEmpty
                                      ? 'Marketing'
                                      : invoice.marketingName,
                                  marketingSig,
                                ),
                              ),
                              const SizedBox(width: 60),
                              Expanded(
                                child: _signPreview(
                                  '',
                                  invoice.customerSignerName.isEmpty
                                      ? 'Customer'
                                      : invoice.customerSignerName,
                                  customerSig,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(14)),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  OutlinedButton.icon(
                    onPressed: _isExportingPdf ? null : _copySummary,
                    icon: const Icon(Icons.copy_rounded, size: 17),
                    label: const Text('Salin Ringkasan'),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFB71C1C),
                    ),
                    onPressed: _isExportingPdf ? null : _exportPdf,
                    icon: _isExportingPdf
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.picture_as_pdf_rounded, size: 17),
                    label: Text(_isExportingPdf ? 'Membuat PDF...' : 'Export PDF'),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF1E3A5F),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Tutup'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusBadge(Invoice invoice) {
    final Color fg;
    final Color bg;
    if (invoice.isOverdue) {
      fg = const Color(0xFFC62828);
      bg = const Color(0xFFFFEBEE);
    } else {
      switch (invoice.paymentStatus) {
        case InvoiceStatus.paid:
          fg = const Color(0xFF2E7D32);
          bg = const Color(0xFFE8F5E9);
          break;
        case InvoiceStatus.partial:
          fg = const Color(0xFF1565C0);
          bg = const Color(0xFFE3F2FD);
          break;
        case InvoiceStatus.cancelled:
          fg = const Color(0xFF616161);
          bg = const Color(0xFFEEEEEE);
          break;
        case InvoiceStatus.unpaid:
          fg = const Color(0xFFE65100);
          bg = const Color(0xFFFFF8E1);
          break;
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: fg, width: 1.2),
      ),
      child: Text(
        invoice.displayStatusLabel.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
          color: fg,
        ),
      ),
    );
  }

  Widget _metaRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Text(label, style: const TextStyle(fontSize: 11.2)),
          ),
          const Text(': ', style: TextStyle(fontSize: 11.2)),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 11.2,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _phoneMetaRow(BuildContext context, String phone) {
    final canWa = normalizePhoneForWhatsApp(phone) != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(
            width: 118,
            child: Text('HP', style: TextStyle(fontSize: 11.2)),
          ),
          const Text(': ', style: TextStyle(fontSize: 11.2)),
          Expanded(
            child: canWa
                ? InkWell(
                    onTap: () => openWhatsAppChat(context, phone),
                    child: Text(
                      phone,
                      style: const TextStyle(
                        fontSize: 11.2,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF128C7E),
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  )
                : Text(
                    phone.isEmpty ? '-' : phone,
                    style: const TextStyle(fontSize: 11.2),
                  ),
          ),
        ],
      ),
    );
  }

  TableRow _itemRow(int index, InvoiceItem? item) {
    return TableRow(
      children: [
        _td(item != null ? '${index + 1}' : '', align: TextAlign.center),
        _td(item?.productName ?? ''),
        _td(item != null ? item.quantity.toString() : '', align: TextAlign.center),
        _td(item?.unit ?? '', align: TextAlign.center),
        _td(item != null ? item.formattedUnitPrice : '', align: TextAlign.right),
        _td(item != null ? item.formattedLineTotal : '', align: TextAlign.right),
      ],
    );
  }

  Widget _td(String text, {TextAlign align = TextAlign.left}) {
    return Container(
      constraints: const BoxConstraints(minHeight: 24),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Text(
        text,
        textAlign: align,
        style: const TextStyle(fontSize: 11),
      ),
    );
  }

  Widget _totalLine(
    String label,
    String value, {
    bool bold = false,
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
                color: color ?? Colors.black,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 12.5 : 11.5,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: color ?? Colors.black,
            ),
          ),
        ],
      ),
    );
  }

  Widget _signPreview(String top, String bottom, Uint8List? sigBytes) {
    return Column(
      children: [
        Text(top, style: const TextStyle(fontSize: 11.5)),
        const SizedBox(height: 4),
        SizedBox(
          height: 58,
          child: sigBytes != null
              ? Image.memory(sigBytes, fit: BoxFit.contain)
              : const SizedBox.shrink(),
        ),
        Text(
          bottom,
          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _Th extends StatelessWidget {
  const _Th(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
      ),
    );
  }
}
