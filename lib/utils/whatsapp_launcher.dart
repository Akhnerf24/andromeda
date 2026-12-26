import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../utils/formatters.dart';

/// Membuka chat WhatsApp langsung ke nomor telepon yang diinput.
Future<void> openWhatsAppChat(
  BuildContext context,
  String rawPhone, {
  String? message,
}) async {
  final url = buildWhatsAppUrl(rawPhone, message: message);
  if (url == null) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Nomor telepon belum valid untuk membuka WhatsApp.'),
          backgroundColor: Color(0xFFC62828),
        ),
      );
    return;
  }

  final uri = Uri.parse(url);
  try {
    var launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched) {
      launched = await launchUrl(uri, mode: LaunchMode.platformDefault);
    }
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Tidak dapat membuka WhatsApp di perangkat ini.'),
            backgroundColor: Color(0xFFC62828),
          ),
        );
    }
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Gagal membuka WhatsApp: $error'),
          backgroundColor: const Color(0xFFC62828),
        ),
      );
  }
}
