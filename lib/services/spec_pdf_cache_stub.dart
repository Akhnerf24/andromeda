import 'dart:typed_data';

class CachedPdfEntry {
  const CachedPdfEntry({required this.bytes, required this.localPath});

  final Uint8List bytes;
  final String localPath;
}

final Map<String, Uint8List> _memoryCache = {};

Future<bool> isPdfCached(String url) async => _memoryCache.containsKey(url);

Future<CachedPdfEntry?> readCachedPdf(String url) async {
  final bytes = _memoryCache[url];
  if (bytes == null) return null;
  return CachedPdfEntry(bytes: bytes, localPath: 'memory:$url');
}

Future<String?> writeCachedPdf(String url, Uint8List bytes) async {
  _memoryCache[url] = bytes;
  return null;
}

Future<void> evictPdfCache(String url) async {
  _memoryCache.remove(url);
}
