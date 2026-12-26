import 'package:flutter/material.dart';

import '../models/product.dart';
import 'pdf_spec_viewer_dialog.dart';
import 'product_image_avatar.dart';

class ProductDetailSheet extends StatelessWidget {
  const ProductDetailSheet({
    super.key,
    required this.product,
    required this.onEdit,
    required this.onToggleActive,
    required this.onDelete,
  });

  final Product product;
  final VoidCallback onEdit;
  final VoidCallback onToggleActive;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ProductImageAvatar(
                  product: product,
                  size: 64,
                  borderRadius: 14,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.name,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _Badge(
                            label: product.category.label,
                            backgroundColor: const Color(0xFFECEFF1),
                            foregroundColor: const Color(0xFF263238),
                          ),
                          _Badge(
                            label: product.isActive ? 'Aktif' : 'Nonaktif',
                            backgroundColor: product.isActive
                                ? const Color(0xFFE8F5E9)
                                : const Color(0xFFFBE9E7),
                            foregroundColor: product.isActive
                                ? const Color(0xFF2E7D32)
                                : const Color(0xFFC62828),
                          ),
                        ],
                      ),
                      if (product.hasImage) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Ketuk icon gambar untuk memperbesar',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: product.hasSpecPdf
                    ? const Color(0xFFFFF5F5)
                    : const Color(0xFFF8F9FA),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: product.hasSpecPdf
                      ? const Color(0xFFEF9A9A)
                      : const Color(0xFFE5E7EB),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.picture_as_pdf_rounded,
                    color: product.hasSpecPdf
                        ? const Color(0xFFC62828)
                        : Colors.grey.shade500,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'PDF Spesifikasi Produk',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF1F2937),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          product.hasSpecPdf
                              ? product.displaySpecPdfName
                              : 'Belum ada file PDF spesifikasi',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: product.hasSpecPdf
                                ? const Color(0xFF374151)
                                : Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (product.hasSpecPdf)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFB71C1C),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => showSpecPdfViewerDialog(
                        context,
                        title: 'Spek ${product.name}',
                        fileName: product.displaySpecPdfName,
                        pdfUrl: product.specPdfUrl,
                      ),
                      icon: const Icon(Icons.menu_book_rounded, size: 16),
                      label: const Text('Buka PDF'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF8F9FA),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: Column(
                children: [
                  _DetailRow(label: 'Merek', value: product.brand),
                  _DetailRow(label: 'Kategori', value: product.category.label),
                  _DetailRow(label: 'Seri / Varian', value: product.series),
                  _DetailRow(label: 'Jenis Produk', value: product.type),
                  _DetailRow(label: 'Viskositas', value: product.viscosity),
                  _DetailRow(
                    label: 'Spesifikasi API',
                    value: product.apiSpec ?? '-',
                  ),
                  _DetailRow(label: 'Volume Kemasan', value: product.unitVolume),
                  _DetailRow(
                    label: 'Isi per Kemasan',
                    value: '${product.unitsPerPack} pcs / ${product.packUnit}',
                  ),
                  _DetailRow(
                    label: 'Total Volume / Pack',
                    value: _formatLiters(
                      product.volumeInLiters * product.unitsPerPack,
                    ),
                  ),
                  _DetailRow(
                    label: 'Packing',
                    value: product.packing,
                  ),
                  _DetailRow(
                    label: 'Harga Net (Cash)',
                    value: product.formattedHargaNet,
                    isLast: product.notes == null || product.notes!.isEmpty,
                  ),
                  if (product.notes != null && product.notes!.isNotEmpty)
                    _DetailRow(
                      label: 'Catatan',
                      value: product.notes!,
                      isLast: true,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onToggleActive,
                    icon: Icon(
                      product.isActive
                          ? Icons.pause_circle_outline_rounded
                          : Icons.check_circle_outline_rounded,
                    ),
                    label: Text(product.isActive ? 'Nonaktifkan' : 'Aktifkan'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Ubah Data'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: onDelete,
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFC62828),
                ),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Hapus Produk'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatLiters(double liters) {
    final rounded = (liters * 100).round() / 100;
    if (rounded == rounded.roundToDouble()) {
      return '${rounded.toInt()} L';
    }
    return '$rounded L';
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.isLast = false,
  });

  final String label;
  final String value;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 10, top: 2),
      margin: EdgeInsets.only(bottom: isLast ? 0 : 10),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(
                bottom: BorderSide(color: Color(0xFFE5E7EB)),
              ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 136,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey.shade700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1F2937),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: foregroundColor,
        ),
      ),
    );
  }
}
