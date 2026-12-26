import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/master_data.dart';
import '../models/product.dart';
import '../utils/formatters.dart';

class UploadedSpecPdf {
  const UploadedSpecPdf({
    required this.url,
    required this.fileName,
  });

  final String url;
  final String fileName;
}

abstract class ProductRepository {
  Future<List<Product>> fetchProducts();
  Future<Product> createProduct(Product product);
  Future<Product> updateProduct(Product product);
  Future<void> deleteProduct(String id);
  Future<List<Product>> resetToDefaultSeed();
  Future<String> uploadProductImage({
    required String sku,
    required Uint8List bytes,
    required String fileName,
  });
  Future<void> deleteProductImage(String imageUrl);
  Future<UploadedSpecPdf> uploadProductSpecPdf({
    required String productKey,
    required Uint8List bytes,
    required String fileName,
  });
  Future<void> deleteProductSpecPdf(String pdfUrl);
}

class SupabaseProductRepository implements ProductRepository {
  SupabaseProductRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  static const String _table = 'products';
  static const String _imageBucket = 'product-images';
  static const String _specBucket = 'product-specs';

  @override
  Future<List<Product>> fetchProducts() async {
    final rows =
        await _client.from(_table).select().order('name', ascending: true);
    return rows
        .map<Product>((row) => Product.fromDbMap(Map<String, dynamic>.from(row)))
        .toList();
  }

  @override
  Future<Product> createProduct(Product product) async {
    // Jika SKU kosong, jangan kirim field 'sku' agar trigger Postgres
    // `trg_products_auto_sku` memanggil `public.generate_product_sku`.
    final row = await _client
        .from(_table)
        .insert(product.toDbMap(includeId: false, omitEmptySku: true))
        .select()
        .single();
    return Product.fromDbMap(Map<String, dynamic>.from(row));
  }

  @override
  Future<Product> updateProduct(Product product) async {
    final row = await _client
        .from(_table)
        .update(product.toDbMap(includeId: false, omitEmptySku: true))
        .eq('id', product.id)
        .select()
        .single();
    return Product.fromDbMap(Map<String, dynamic>.from(row));
  }

  @override
  Future<void> deleteProduct(String id) async {
    await _client.from(_table).delete().eq('id', id);
  }

  @override
  Future<List<Product>> resetToDefaultSeed() async {
    // Jangan kirim image_url maupun spec_pdf_* saat upsert agar file yang sudah
    // di-upload tidak tertimpa menjadi null.
    final seedRows = initialMasterProducts
        .map(
          (p) => p.toDbMap(
            includeId: false,
            includeImageUrl: false,
            includeSpecPdf: false,
          ),
        )
        .toList();
    await _client.from(_table).upsert(seedRows, onConflict: 'sku');
    return fetchProducts();
  }

  @override
  Future<String> uploadProductImage({
    required String sku,
    required Uint8List bytes,
    required String fileName,
  }) async {
    final safeKey = _sanitizeSegment(sku.isEmpty ? 'produk' : sku);
    final ext = _extractImageExtension(fileName);
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final objectPath = 'products/${safeKey}_$timestamp.$ext';
    final contentType = _mimeTypeForImageExtension(ext);

    await _client.storage.from(_imageBucket).uploadBinary(
          objectPath,
          bytes,
          fileOptions: FileOptions(
            contentType: contentType,
            upsert: true,
          ),
        );

    return _client.storage.from(_imageBucket).getPublicUrl(objectPath);
  }

  @override
  Future<void> deleteProductImage(String imageUrl) async {
    await _removeStorageObject(bucket: _imageBucket, publicUrl: imageUrl);
  }

  @override
  Future<UploadedSpecPdf> uploadProductSpecPdf({
    required String productKey,
    required Uint8List bytes,
    required String fileName,
  }) async {
    final safeKey =
        _sanitizeSegment(productKey.isEmpty ? 'spek_produk' : productKey);
    final cleanName = _sanitizeFileName(fileName, fallbackExt: 'pdf');
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final objectPath = 'specs/${safeKey}_$timestamp.pdf';

    await _client.storage.from(_specBucket).uploadBinary(
          objectPath,
          bytes,
          fileOptions: const FileOptions(
            contentType: 'application/pdf',
            upsert: true,
          ),
        );

    final url = _client.storage.from(_specBucket).getPublicUrl(objectPath);
    return UploadedSpecPdf(url: url, fileName: cleanName);
  }

  @override
  Future<void> deleteProductSpecPdf(String pdfUrl) async {
    await _removeStorageObject(bucket: _specBucket, publicUrl: pdfUrl);
  }

  Future<void> _removeStorageObject({
    required String bucket,
    required String publicUrl,
  }) async {
    final marker = '/object/public/$bucket/';
    final markerIndex = publicUrl.indexOf(marker);
    if (markerIndex == -1) return;

    final rawPath = publicUrl.substring(markerIndex + marker.length);
    final path = rawPath.split('?').first;
    if (path.isEmpty) return;

    try {
      await _client.storage.from(bucket).remove([path]);
    } catch (_) {
      // Best-effort cleanup; kegagalan hapus file lama tidak membatalkan aksi utama.
    }
  }

  String _sanitizeSegment(String value) {
    return value.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_-]'), '_');
  }

  String _sanitizeFileName(String fileName, {required String fallbackExt}) {
    final trimmed = fileName.trim();
    if (trimmed.isEmpty) return 'spek_produk.$fallbackExt';
    return trimmed.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  }

  String _extractImageExtension(String fileName) {
    final dotIndex = fileName.lastIndexOf('.');
    if (dotIndex == -1 || dotIndex == fileName.length - 1) return 'jpg';
    final ext = fileName.substring(dotIndex + 1).toLowerCase();
    switch (ext) {
      case 'png':
      case 'webp':
      case 'gif':
      case 'jpeg':
      case 'jpg':
        return ext == 'jpeg' ? 'jpg' : ext;
      default:
        return 'jpg';
    }
  }

  String _mimeTypeForImageExtension(String ext) {
    switch (ext) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      default:
        return 'image/jpeg';
    }
  }
}

class InMemoryProductRepository implements ProductRepository {
  InMemoryProductRepository([List<Product>? initial])
      : _items = List<Product>.from(initial ?? cloneInitialMasterProducts());

  final List<Product> _items;

  @override
  Future<List<Product>> fetchProducts() async => List<Product>.from(_items);

  @override
  Future<Product> createProduct(Product product) async {
    final sku = product.sku.trim().isNotEmpty
        ? product.sku.trim().toUpperCase()
        : generateProductSku(
            product.category.codePrefix,
            _items.map((p) => p.sku),
          );
    final created = product.copyWith(sku: sku);
    _items.add(created);
    return created;
  }

  @override
  Future<Product> updateProduct(Product product) async {
    final index = _items.indexWhere((item) => item.id == product.id);
    if (index != -1) {
      _items[index] = product;
    }
    return product;
  }

  @override
  Future<void> deleteProduct(String id) async {
    _items.removeWhere((item) => item.id == id);
  }

  @override
  Future<List<Product>> resetToDefaultSeed() async {
    _items
      ..clear()
      ..addAll(cloneInitialMasterProducts());
    return List<Product>.from(_items);
  }

  @override
  Future<String> uploadProductImage({
    required String sku,
    required Uint8List bytes,
    required String fileName,
  }) async {
    final ext = fileName.toLowerCase().endsWith('.png') ? 'png' : 'jpeg';
    return 'data:image/$ext;base64,${base64Encode(bytes)}';
  }

  @override
  Future<void> deleteProductImage(String imageUrl) async {}

  @override
  Future<UploadedSpecPdf> uploadProductSpecPdf({
    required String productKey,
    required Uint8List bytes,
    required String fileName,
  }) async {
    final encoded = base64Encode(bytes);
    return UploadedSpecPdf(
      url: 'data:application/pdf;base64,$encoded',
      fileName: fileName.isEmpty ? 'spek_produk.pdf' : fileName,
    );
  }

  @override
  Future<void> deleteProductSpecPdf(String pdfUrl) async {}
}
