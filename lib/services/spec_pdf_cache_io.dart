import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class CachedPdfEntry {
  const CachedPdfEntry({required this.bytes, required this.localPath});

  final Uint8List bytes;
  final String localPath;
}

Future<Directory> _cacheDir() async {
  final docDir = await getApplicationDocumentsDirectory();
  final dir = Directory(p.join(docDir.path, 'product_specs'));
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

String _cacheFileName(String url) {
  final encoded = base64Url.encode(utf8.encode(url)).replaceAll('=', '');
  // Pastikan nama file tetap aman untuk batas panjang path Windows/Android.
  final digest = encoded.length > 80
      ? '${encoded.substring(0, 40)}_${url.hashCode.toRadixString(16)}_${encoded.substring(encoded.length - 20)}'
      : encoded;
  return '$digest.pdf';
}

Future<bool> isPdfCached(String url) async {
  try {
    final dir = await _cacheDir();
    final file = File(p.join(dir.path, _cacheFileName(url)));
    return await file.exists();
  } catch (_) {
    return false;
  }
}

Future<CachedPdfEntry?> readCachedPdf(String url) async {
  try {
    final dir = await _cacheDir();
    final file = File(p.join(dir.path, _cacheFileName(url)));
    if (await file.exists()) {
      final bytes = await file.readAsBytes();
      if (bytes.isNotEmpty) {
        return CachedPdfEntry(bytes: bytes, localPath: file.path);
      }
    }
  } catch (_) {
    // Fallback ke download ulang jika file lokal gagal dibaca.
  }
  return null;
}

Future<String?> writeCachedPdf(String url, Uint8List bytes) async {
  try {
    final dir = await _cacheDir();
    final file = File(p.join(dir.path, _cacheFileName(url)));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  } catch (_) {
    return null;
  }
}

Future<void> evictPdfCache(String url) async {
  try {
    final dir = await _cacheDir();
    final file = File(p.join(dir.path, _cacheFileName(url)));
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {
    // Abaikan kegagalan hapus cache lokal.
  }
}
