import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/product.dart';

/// Membuka tampilan gambar produk dalam mode layar penuh (lightbox) yang dapat
/// di-zoom/pan menggunakan `InteractiveViewer` dan ditutup kembali.
Future<void> showProductImageViewer(
  BuildContext context, {
  required Product product,
  Uint8List? overrideBytes,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withOpacity(0.88),
    builder: (dialogContext) => _ImageViewerDialog(
      title: product.name,
      subtitle: product.category.label,
      imageUrl: product.imageUrl,
      imageBytes: overrideBytes,
    ),
  );
}

Future<void> showRawImageViewer(
  BuildContext context, {
  required String title,
  String? subtitle,
  String? imageUrl,
  Uint8List? imageBytes,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withOpacity(0.88),
    builder: (dialogContext) => _ImageViewerDialog(
      title: title,
      subtitle: subtitle,
      imageUrl: imageUrl,
      imageBytes: imageBytes,
    ),
  );
}

class _ImageViewerDialog extends StatelessWidget {
  const _ImageViewerDialog({
    required this.title,
    this.subtitle,
    this.imageUrl,
    this.imageBytes,
  });

  final String title;
  final String? subtitle;
  final String? imageUrl;
  final Uint8List? imageBytes;

  Widget _buildImage() {
    if (imageBytes != null) {
      return Image.memory(
        imageBytes!,
        fit: BoxFit.contain,
      );
    }

    final url = imageUrl?.trim() ?? '';
    if (url.startsWith('data:image/')) {
      final commaIndex = url.indexOf(',');
      if (commaIndex != -1) {
        try {
          final decoded = base64Decode(url.substring(commaIndex + 1));
          return Image.memory(decoded, fit: BoxFit.contain);
        } catch (_) {
          // Fall through to error widget.
        }
      }
    }

    if (url.isNotEmpty) {
      return Image.network(
        url,
        fit: BoxFit.contain,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return const Center(
            child: CircularProgressIndicator(color: Colors.white),
          );
        },
        errorBuilder: (_, __, ___) => const _ViewerErrorState(),
      );
    }

    return const _ViewerErrorState();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
              child: const SizedBox.shrink(),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header dengan judul produk dan tombol tutup
              Container(
                constraints: const BoxConstraints(maxWidth: 680),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E242B).withOpacity(0.92),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          if (subtitle != null && subtitle!.isNotEmpty)
                            Text(
                              subtitle!,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Tutup',
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white.withOpacity(0.14),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: Container(
                  constraints: const BoxConstraints(
                    maxWidth: 680,
                    maxHeight: 560,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.45),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white24),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InteractiveViewer(
                    minScale: 0.8,
                    maxScale: 4.0,
                    child: Center(child: _buildImage()),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white.withOpacity(0.92),
                  foregroundColor: const Color(0xFF1E242B),
                ),
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded, size: 18),
                label: const Text('Tutup Gambar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ViewerErrorState extends StatelessWidget {
  const _ViewerErrorState();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.broken_image_outlined, color: Colors.white70, size: 56),
          SizedBox(height: 10),
          Text(
            'Gambar gagal dimuat',
            style: TextStyle(color: Colors.white70, fontSize: 14),
          ),
        ],
      ),
    );
  }
}
