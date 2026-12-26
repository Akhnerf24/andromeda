import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/product.dart';
import 'image_viewer_dialog.dart';

/// Avatar/ikon produk yang menampilkan foto produk jika tersedia (dan dapat
/// diklik untuk memperbesar) atau ikon kategori default jika belum ada foto.
class ProductImageAvatar extends StatelessWidget {
  const ProductImageAvatar({
    super.key,
    required this.product,
    this.size = 44,
    this.borderRadius = 10,
    this.enableTapToZoom = true,
    this.overrideBytes,
  });

  final Product product;
  final double size;
  final double borderRadius;
  final bool enableTapToZoom;
  final Uint8List? overrideBytes;

  @override
  Widget build(BuildContext context) {
    final Color accent;
    final IconData categoryIcon;
    switch (product.category) {
      case ProductCategory.motor:
        accent = const Color(0xFFB71C1C);
        categoryIcon = Icons.two_wheeler_rounded;
        break;
      case ProductCategory.mobil:
        accent = const Color(0xFF1565C0);
        categoryIcon = Icons.directions_car_rounded;
        break;
      case ProductCategory.industri:
        accent = const Color(0xFF00695C);
        categoryIcon = Icons.factory_rounded;
        break;
    }
    final hasAnyImage = overrideBytes != null || product.hasImage;

    final fallbackIcon = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: accent.withOpacity(0.1),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Icon(
        categoryIcon,
        color: accent,
        size: size * 0.52,
      ),
    );

    if (!hasAnyImage) {
      return fallbackIcon;
    }

    Widget imageWidget;
    if (overrideBytes != null) {
      imageWidget = Image.memory(
        overrideBytes!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallbackIcon,
      );
    } else {
      final url = product.imageUrl!.trim();
      if (url.startsWith('data:image/')) {
        final commaIndex = url.indexOf(',');
        if (commaIndex != -1) {
          try {
            final bytes = base64Decode(url.substring(commaIndex + 1));
            imageWidget = Image.memory(
              bytes,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => fallbackIcon,
            );
          } catch (_) {
            imageWidget = fallbackIcon;
          }
        } else {
          imageWidget = fallbackIcon;
        }
      } else {
        imageWidget = Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return Container(
              width: size,
              height: size,
              color: const Color(0xFFF3F4F6),
              child: const Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          },
          errorBuilder: (_, __, ___) => fallbackIcon,
        );
      }
    }

    final avatar = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: const Color(0xFFD1D5DB)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius - 1),
        child: Stack(
          fit: StackFit.expand,
          children: [
            imageWidget,
            if (enableTapToZoom)
              Positioned(
                right: 2,
                bottom: 2,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.55),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Icon(
                    Icons.zoom_in_rounded,
                    size: (size * 0.24).clamp(10, 14),
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    if (!enableTapToZoom) return avatar;

    return Tooltip(
      message: 'Klik untuk memperbesar gambar',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(borderRadius),
          onTap: () => showProductImageViewer(
            context,
            product: product,
            overrideBytes: overrideBytes,
          ),
          child: avatar,
        ),
      ),
    );
  }
}
