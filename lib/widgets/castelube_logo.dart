import 'package:flutter/material.dart';

/// Logo resmi CASTELUBE LUBRICANTS dari gambar yang dilampirkan.
class CastelubeLogo extends StatelessWidget {
  const CastelubeLogo({
    super.key,
    this.scale = 1.0,
    this.height,
  });

  final double scale;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final targetHeight = height ?? (68 * scale);

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        color: const Color(0xFF0A1D42),
        child: Image.asset(
          'assets/images/castelube_logo.png',
          height: targetHeight,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          errorBuilder: (_, __, ___) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Text(
              'CASTELUBE LUBRICANTS',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                fontSize: 16 * scale,
                letterSpacing: 0.8,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
