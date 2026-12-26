import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'spec_pdf_cache_stub.dart'
    if (dart.library.io) 'spec_pdf_cache_io.dart' as platform;

class SpecPdfFetchResult {
  const SpecPdfFetchResult({
    required this.bytes,
    required this.fromLocalCache,
    this.localPath,
  });

  final Uint8List bytes;
  final bool fromLocalCache;
  final String? localPath;
}

/// Service hybrid untuk PDF spesifikasi produk:
/// - File sumber disimpan di Supabase Storage (`product-specs`) agar sinkron antar perangkat.
/// - Saat dibuka di mobile/desktop, PDF di-cache permanen di storage lokal perangkat
///   sehingga hanya diunduh sekali dan dapat dibuka kembali secara offline.
class SpecPdfCacheService {
  const SpecPdfCacheService._();

  static Future<bool> isCached(String url) => platform.isPdfCached(url);

  static Future<void> evict(String url) => platform.evictPdfCache(url);

  static Future<SpecPdfFetchResult> getOrFetchPdfBytes(String url) async {
    final trimmed = url.trim();
    if (trimmed.startsWith('data:application/pdf;base64,')) {
      final commaIndex = trimmed.indexOf(',');
      final bytes = base64Decode(trimmed.substring(commaIndex + 1));
      return SpecPdfFetchResult(
        bytes: bytes,
        fromLocalCache: true,
      );
    }

    final cached = await platform.readCachedPdf(trimmed);
    if (cached != null) {
      return SpecPdfFetchResult(
        bytes: cached.bytes,
        fromLocalCache: true,
        localPath: cached.localPath,
      );
    }

    final response = await http.get(Uri.parse(trimmed));
    if (response.statusCode != 200) {
      throw Exception('Gagal mengunduh PDF (HTTP ${response.statusCode}).');
    }

    final bytes = response.bodyBytes;
    final savedPath = await platform.writeCachedPdf(trimmed, bytes);
    return SpecPdfFetchResult(
      bytes: bytes,
      fromLocalCache: false,
      localPath: savedPath,
    );
  }
}
