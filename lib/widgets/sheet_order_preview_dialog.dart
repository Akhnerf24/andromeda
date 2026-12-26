import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/sheet_order.dart';
import '../utils/formatters.dart';
import '../utils/sheet_order_pdf.dart';
import '../utils/whatsapp_launcher.dart';
import 'castelube_logo.dart';
import 'signature_pad_field.dart';

/// Dialog pratinjau cetak dokumen Sheet Order yang mengikuti tata letak form
/// resmi CASTELUBE (header info, nama pemilik, lokasi peta, tabel navy, total,
/// Syarat Penjualan, serta tombol Salin & Export PDF).
Future<void> showSheetOrderPreviewDialog(
  BuildContext context, {
  required SheetOrder order,
  int minRows = 7,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _SheetOrderPreviewDialog(
      order: order,
      minRows: minRows,
    ),
  );
}

class _SheetOrderPreviewDialog extends StatefulWidget {
  const _SheetOrderPreviewDialog({
    required this.order,
    this.minRows = 7,
  });

  final SheetOrder order;
  final int minRows;

  @override
  State<_SheetOrderPreviewDialog> createState() =>
      _SheetOrderPreviewDialogState();
}

class _SheetOrderPreviewDialogState extends State<_SheetOrderPreviewDialog> {
  bool _isExportingPdf = false;

  Future<void> _copySummary() async {
    await Clipboard.setData(
      ClipboardData(text: widget.order.buildSummaryText()),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Ringkasan Sheet Order berhasil disalin ke clipboard.'),
        ),
      );
  }

  Future<void> _exportPdf() async {
    setState(() => _isExportingPdf = true);
    try {
      await downloadSheetOrderPdf(widget.order, minRows: widget.minRows);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'PDF ${buildSheetOrderPdfFileName(widget.order)} siap diunduh / dibagikan.',
            ),
          ),
        );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Gagal export PDF: $error'),
            backgroundColor: const Color(0xFFC62828),
          ),
        );
    } finally {
      if (mounted) setState(() => _isExportingPdf = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final totalRows =
        order.items.length > widget.minRows ? order.items.length : widget.minRows;

    return Dialog(
      backgroundColor: const Color(0xFFF3F4F6),
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 780),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Toolbar dialog
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: const BoxDecoration(
                color: Color(0xFF1E3A5F),
                borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.receipt_long_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Pratinjau Sheet Order • ${order.orderNumber}',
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
            // Kertas dokumen
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFD1D5DB)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.06),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const CastelubeLogo(scale: 0.95),
                      const SizedBox(height: 18),
                      const Text(
                        'SHEET ORDER',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1E3A5F),
                          letterSpacing: 0.4,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _PreviewMetaTable(order: order),
                      const SizedBox(height: 16),
                      _PreviewItemsTable(order: order, totalRows: totalRows),
                      const SizedBox(height: 16),
                      const Text(
                        SheetOrderTerms.title,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1E3A5F),
                          decoration: TextDecoration.underline,
                        ),
                      ),
                      const SizedBox(height: 4),
                      for (var i = 0; i < SheetOrderTerms.items.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            '${i + 1}. ${SheetOrderTerms.items[i]}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF374151),
                            ),
                          ),
                        ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: _PreviewSignatureBox(
                              role: 'Penjual',
                              name: 'Androfa',
                              signatureDataUrl: order.sellerSignature,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _PreviewSignatureBox(
                              role: 'Pembeli',
                              name: order.displayBuyerName.isEmpty
                                  ? '( ........................ )'
                                  : order.displayBuyerName,
                              signatureDataUrl: order.buyerSignature,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Actions footer
            const Divider(height: 1, thickness: 1, color: Color(0xFFE5E7EB)),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  OutlinedButton.icon(
                    onPressed: _isExportingPdf ? null : _copySummary,
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('Salin Ringkasan'),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFB71C1C),
                    ),
                    onPressed: _isExportingPdf ? null : _exportPdf,
                    icon: _isExportingPdf
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.picture_as_pdf_rounded, size: 18),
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
}

class _PreviewMetaTable extends StatelessWidget {
  const _PreviewMetaTable({required this.order});

  final SheetOrder order;

  @override
  Widget build(BuildContext context) {
    const borderColor = Color(0xFFBDC5CE);
    const labelBg = Color(0xFFF1F4F8);

    return Table(
      border: TableBorder.all(color: borderColor, width: 0.9),
      columnWidths: const {
        0: FlexColumnWidth(1.25),
        1: FlexColumnWidth(2.4),
        2: FlexColumnWidth(1.25),
        3: FlexColumnWidth(1.8),
      },
      children: [
        TableRow(
          children: [
            _metaCell('Nama Bengkel :', isLabel: true, bg: labelBg),
            _metaCell(order.workshopName),
            _metaCell('Tanggal Order :', isLabel: true, bg: labelBg),
            _metaCell(order.formattedOrderDate),
          ],
        ),
        TableRow(
          children: [
            _metaCell('Nama Pemilik :', isLabel: true, bg: labelBg),
            _metaCell(order.ownerName.isEmpty ? '-' : order.ownerName),
            _metaCell('No. Tlp :', isLabel: true, bg: labelBg),
            _phoneCell(context, order.phone),
          ],
        ),
        TableRow(
          children: [
            _metaCell('Alamat :', isLabel: true, bg: labelBg),
            _metaCell(order.address.isEmpty ? '-' : order.address),
            _metaCell('No. Order :', isLabel: true, bg: labelBg),
            _metaCell(order.orderNumber),
          ],
        ),
        TableRow(
          children: [
            _metaCell('Jenis Produk :', isLabel: true, bg: labelBg),
            _metaCell(order.displayProductCategory),
            _metaCell('Jumlah Item :', isLabel: true, bg: labelBg),
            _metaCell('${order.items.length} item (${order.totalQuantity} pcs)'),
          ],
        ),
        if (order.hasLocation)
          TableRow(
            children: [
              _metaCell('Titik Lokasi :', isLabel: true, bg: labelBg),
              _metaCell(order.displayLocation),
              _metaCell('Koordinat :', isLabel: true, bg: labelBg),
              _metaCell(order.formattedCoordinates ?? '-'),
            ],
          ),
        TableRow(
          children: [
            _metaCell('Catatan :', isLabel: true, bg: labelBg),
            _metaCell(order.notes ?? ''),
            _metaCell('Total :', isLabel: true, bg: labelBg),
            _metaCell(order.formattedTotalRupiah),
          ],
        ),
      ],
    );
  }

  Widget _phoneCell(BuildContext context, String rawPhone) {
    final canOpenWa = normalizePhoneForWhatsApp(rawPhone) != null;
    if (!canOpenWa) {
      return _metaCell(rawPhone.isEmpty ? '-' : rawPhone);
    }
    return InkWell(
      onTap: () => openWhatsAppChat(context, rawPhone),
      child: Container(
        color: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        child: Row(
          children: [
            const Icon(
              Icons.chat_rounded,
              size: 14,
              color: Color(0xFF128C7E),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                rawPhone,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF128C7E),
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metaCell(String text, {bool isLabel = false, Color? bg}) {
    return Container(
      color: bg ?? Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: isLabel ? FontWeight.w700 : FontWeight.w500,
          color: isLabel ? const Color(0xFF1E3A5F) : const Color(0xFF111827),
        ),
      ),
    );
  }
}

class _PreviewItemsTable extends StatelessWidget {
  const _PreviewItemsTable({
    required this.order,
    required this.totalRows,
  });

  final SheetOrder order;
  final int totalRows;

  @override
  Widget build(BuildContext context) {
    const headerBg = Color(0xFF1E3A5F);
    const borderColor = Color(0xFFD1D5DB);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: 680,
        child: Table(
          border: TableBorder.all(color: borderColor, width: 0.9),
          columnWidths: const {
            0: FixedColumnWidth(44),
            1: FlexColumnWidth(3.2),
            2: FixedColumnWidth(76),
            3: FixedColumnWidth(128),
            4: FixedColumnWidth(128),
          },
          children: [
            const TableRow(
              decoration: BoxDecoration(color: headerBg),
              children: [
                _HeaderCell('No', align: TextAlign.center),
                _HeaderCell('Nama Produk', align: TextAlign.center),
                _HeaderCell('Jumlah', align: TextAlign.center),
                _HeaderCell('Harga Satuan', align: TextAlign.center),
                _HeaderCell('Total', align: TextAlign.center),
              ],
            ),
            for (var i = 0; i < totalRows; i++) _buildItemRow(i),
            TableRow(
              decoration: const BoxDecoration(color: Color(0xFFEAECEF)),
              children: [
                const SizedBox(height: 36),
                const SizedBox(height: 36),
                const SizedBox(height: 36),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  child: Text(
                    'TOTAL :',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF1E3A5F),
                    ),
                  ),
                ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  child: Text(
                    order.formattedTotalAmount,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF111827),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  TableRow _buildItemRow(int index) {
    final item = index < order.items.length ? order.items[index] : null;
    final bg = index.isOdd ? const Color(0xFFFAFAFB) : Colors.white;

    return TableRow(
      decoration: BoxDecoration(color: bg),
      children: [
        _dataCell('${index + 1}', align: TextAlign.center),
        _dataCell(
          item?.productName ?? '',
          bold: true,
        ),
        _dataCell(
          item != null ? item.quantity.toString() : '',
          align: TextAlign.center,
        ),
        _dataCell(
          item != null ? item.formattedUnitPrice : '',
          bold: item != null,
          align: TextAlign.left,
        ),
        _dataCell(
          item != null ? item.formattedLineTotal : '',
          align: TextAlign.right,
        ),
      ],
    );
  }

  Widget _dataCell(
    String text, {
    TextAlign align = TextAlign.left,
    bool bold = false,
  }) {
    return Container(
      constraints: const BoxConstraints(minHeight: 34),
      alignment: align == TextAlign.center
          ? Alignment.center
          : align == TextAlign.right
              ? Alignment.centerRight
              : Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Text(
        text,
        textAlign: align,
        style: TextStyle(
          fontSize: 12,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          color: const Color(0xFF111827),
        ),
      ),
    );
  }
}

class _PreviewSignatureBox extends StatelessWidget {
  const _PreviewSignatureBox({
    required this.role,
    required this.name,
    required this.signatureDataUrl,
  });

  final String role;
  final String name;
  final String? signatureDataUrl;

  @override
  Widget build(BuildContext context) {
    final bytes = decodeSignatureDataUrl(signatureDataUrl);

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFFD1D5DB)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        children: [
          Text(
            role,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1E3A5F),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 68,
            child: bytes != null
                ? Image.memory(bytes, fit: BoxFit.contain)
                : const SizedBox.shrink(),
          ),
          const Divider(height: 1, color: Color(0xFFD1D5DB)),
          const SizedBox(height: 6),
          Text(
            name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color(0xFF111827),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell(this.text, {this.align = TextAlign.left});

  final String text;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: Text(
        text,
        textAlign: align,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}
