import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../services/spec_pdf_cache_service.dart';

/// Membuka dialog pembaca PDF spesifikasi produk secara langsung di dalam aplikasi
/// dengan dukungan **Zoom In / Zoom Out** (tombol +/- maupun pinch-to-zoom & pan).
/// Jika berasal dari URL Supabase, PDF otomatis di-cache ke penyimpanan lokal.
Future<void> showSpecPdfViewerDialog(
  BuildContext context, {
  required String title,
  required String fileName,
  String? pdfUrl,
  Uint8List? overrideBytes,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _SpecPdfViewerDialog(
      title: title,
      fileName: fileName,
      pdfUrl: pdfUrl,
      overrideBytes: overrideBytes,
    ),
  );
}

class _SpecPdfViewerDialog extends StatefulWidget {
  const _SpecPdfViewerDialog({
    required this.title,
    required this.fileName,
    this.pdfUrl,
    this.overrideBytes,
  });

  final String title;
  final String fileName;
  final String? pdfUrl;
  final Uint8List? overrideBytes;

  @override
  State<_SpecPdfViewerDialog> createState() => _SpecPdfViewerDialogState();
}

class _SpecPdfViewerDialogState extends State<_SpecPdfViewerDialog> {
  static const double _minScale = 0.5;
  static const double _maxScale = 5.0;
  static const double _zoomStep = 0.25;

  final TransformationController _transformController =
      TransformationController();

  Uint8List? _pdfBytes;
  List<Uint8List> _pageImages = [];
  bool _useFallbackPreview = false;
  bool _isLoading = true;
  bool _fromCache = false;
  double _currentScale = 1.0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _transformController.addListener(_onTransformChanged);
    _loadPdf();
  }

  @override
  void dispose() {
    _transformController.removeListener(_onTransformChanged);
    _transformController.dispose();
    super.dispose();
  }

  void _onTransformChanged() {
    final scale = _transformController.value.getMaxScaleOnAxis();
    if ((scale - _currentScale).abs() > 0.01 && mounted) {
      setState(() => _currentScale = scale);
    }
  }

  void _setZoom(double targetScale) {
    final clamped = targetScale.clamp(_minScale, _maxScale);
    if ((clamped - 1.0).abs() < 0.01) {
      _transformController.value = Matrix4.identity();
      setState(() => _currentScale = 1.0);
      return;
    }

    final current = _transformController.value.getMaxScaleOnAxis();
    if (current <= 0) return;
    final ratio = clamped / current;
    final next = Matrix4.copy(_transformController.value)..scale(ratio);
    _transformController.value = next;
    setState(() => _currentScale = clamped);
  }

  void _zoomIn() => _setZoom(_currentScale + _zoomStep);

  void _zoomOut() => _setZoom(_currentScale - _zoomStep);

  void _resetZoom() => _setZoom(1.0);

  Future<void> _loadPdf() async {
    setState(() {
      _isLoading = true;
      _error = null;
      _pageImages = [];
      _useFallbackPreview = false;
    });

    try {
      Uint8List bytes;
      bool fromCache;

      if (widget.overrideBytes != null) {
        bytes = widget.overrideBytes!;
        fromCache = true;
      } else {
        final url = widget.pdfUrl?.trim() ?? '';
        if (url.isEmpty) {
          throw Exception('File PDF spesifikasi belum tersedia.');
        }
        final result = await SpecPdfCacheService.getOrFetchPdfBytes(url);
        bytes = result.bytes;
        fromCache = result.fromLocalCache;
      }

      // Rasterize halaman agar mendukung pinch-to-zoom, pan bebas, dan tombol +/- di semua platform.
      final rendered = <Uint8List>[];
      try {
        await for (final page in Printing.raster(bytes, dpi: 150)) {
          rendered.add(await page.toPng());
        }
      } catch (_) {
        // Fallback ke PdfPreview jika raster tidak tersedia di platform tertentu.
      }

      if (!mounted) return;
      setState(() {
        _pdfBytes = bytes;
        _pageImages = rendered;
        _useFallbackPreview = rendered.isEmpty;
        _fromCache = fromCache;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final safeName = widget.fileName.toLowerCase().endsWith('.pdf')
        ? widget.fileName
        : '${widget.fileName}.pdf';
    final zoomPercent = (_currentScale * 100).round();

    return Dialog(
      insetPadding: const EdgeInsets.all(10),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 980,
          maxHeight: MediaQuery.of(context).size.height * 0.92,
        ),
        child: Column(
          children: [
            // Header
            Container(
              color: const Color(0xFF1E242B),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  const Icon(
                    Icons.picture_as_pdf_rounded,
                    color: Color(0xFFEF5350),
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                safeName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            if (!_isLoading && _error == null) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: _fromCache
                                      ? const Color(0xFF2E7D32)
                                      : const Color(0xFF1565C0),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  _fromCache ? 'Cache Lokal' : 'Tersimpan Lokal',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (_pdfBytes != null)
                    IconButton(
                      tooltip: 'Unduh / Bagikan PDF',
                      onPressed: () => Printing.sharePdf(
                        bytes: _pdfBytes!,
                        filename: safeName,
                      ),
                      icon: const Icon(
                        Icons.share_rounded,
                        color: Colors.white,
                        size: 20,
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
            // Zoom toolbar (selalu muncul saat PDF berhasil dirender sebagai halaman)
            if (!_isLoading && _error == null && !_useFallbackPreview)
              Container(
                color: const Color(0xFF2C343E),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${_pageImages.length} hal.',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Cubit / gunakan tombol untuk zoom',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.75),
                          fontSize: 11,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Zoom Out',
                      visualDensity: VisualDensity.compact,
                      onPressed: _currentScale > _minScale + 0.01 ? _zoomOut : null,
                      icon: const Icon(
                        Icons.zoom_out_rounded,
                        color: Colors.white,
                        size: 21,
                      ),
                    ),
                    InkWell(
                      onTap: _resetZoom,
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '$zoomPercent%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Zoom In',
                      visualDensity: VisualDensity.compact,
                      onPressed: _currentScale < _maxScale - 0.01 ? _zoomIn : null,
                      icon: const Icon(
                        Icons.zoom_in_rounded,
                        color: Colors.white,
                        size: 21,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Reset Zoom (100%)',
                      visualDensity: VisualDensity.compact,
                      onPressed: _resetZoom,
                      icon: const Icon(
                        Icons.fit_screen_rounded,
                        color: Colors.white,
                        size: 19,
                      ),
                    ),
                  ],
                ),
              ),
            // Konten PDF
            Expanded(
              child: Container(
                color: const Color(0xFF4B5563),
                child: _isLoading
                    ? const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(color: Colors.white),
                            SizedBox(height: 12),
                            Text(
                              'Memuat PDF spesifikasi produk...',
                              style: TextStyle(color: Colors.white),
                            ),
                          ],
                        ),
                      )
                    : _error != null
                        ? Center(
                            child: Container(
                              margin: const EdgeInsets.all(20),
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.error_outline_rounded,
                                    size: 46,
                                    color: Colors.red.shade400,
                                  ),
                                  const SizedBox(height: 10),
                                  const Text(
                                    'Gagal membuka PDF spesifikasi',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    _error!,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Colors.grey.shade700,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  FilledButton.icon(
                                    onPressed: _loadPdf,
                                    icon: const Icon(Icons.refresh_rounded),
                                    label: const Text('Coba Lagi'),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : _useFallbackPreview
                            ? InteractiveViewer(
                                transformationController: _transformController,
                                minScale: _minScale,
                                maxScale: _maxScale,
                                child: PdfPreview(
                                  build: (_) async => _pdfBytes!,
                                  pdfFileName: safeName,
                                  useActions: false,
                                  canChangeOrientation: false,
                                  canChangePageFormat: false,
                                  canDebug: false,
                                  allowPrinting: false,
                                  allowSharing: false,
                                  padding: const EdgeInsets.all(8),
                                ),
                              )
                            : InteractiveViewer(
                                transformationController: _transformController,
                                minScale: _minScale,
                                maxScale: _maxScale,
                                panEnabled: true,
                                scaleEnabled: true,
                                boundaryMargin: const EdgeInsets.all(64),
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 12,
                                  ),
                                  child: Column(
                                    children: [
                                      for (var i = 0; i < _pageImages.length; i++)
                                        Padding(
                                          padding: const EdgeInsets.only(bottom: 12),
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              boxShadow: [
                                                BoxShadow(
                                                  color: Colors.black.withOpacity(0.28),
                                                  blurRadius: 8,
                                                  offset: const Offset(0, 2),
                                                ),
                                              ],
                                            ),
                                            child: Image.memory(
                                              _pageImages[i],
                                              fit: BoxFit.contain,
                                              gaplessPlayback: true,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
