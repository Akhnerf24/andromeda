import '../utils/formatters.dart';

enum ProductCategory {
  motor('Produk Motor', 'MTR'),
  mobil('Produk Mobil', 'MBL'),
  industri('Produk Industri', 'IND');

  const ProductCategory(this.label, this.codePrefix);

  final String label;
  final String codePrefix;
}

class Product {
  const Product({
    required this.id,
    required this.sku,
    required this.brand,
    required this.category,
    required this.series,
    required this.type,
    required this.name,
    required this.viscosity,
    required this.unitVolume,
    required this.volumeInLiters,
    required this.unitsPerPack,
    required this.packUnit,
    required this.packing,
    this.hargaNet,
    this.apiSpec,
    this.notes,
    this.imageUrl,
    this.specPdfUrl,
    this.specPdfName,
    this.isActive = true,
  });

  final String id;
  final String sku;
  final String brand;
  final ProductCategory category;
  final String series;
  final String type;
  final String name;
  final String viscosity;
  final String? apiSpec;
  final String unitVolume;
  final double volumeInLiters;
  final int unitsPerPack;
  final String packUnit;
  final String packing;
  final int? hargaNet;
  final String? notes;
  final String? imageUrl;
  final String? specPdfUrl;
  final String? specPdfName;
  final bool isActive;

  String get displayCategory => category.label;

  String get formattedHargaNet => formatRupiah(hargaNet);

  bool get hasImage => imageUrl != null && imageUrl!.trim().isNotEmpty;

  bool get hasSpecPdf => specPdfUrl != null && specPdfUrl!.trim().isNotEmpty;

  String get displaySpecPdfName {
    final fileName = specPdfName?.trim() ?? '';
    if (fileName.isNotEmpty) return fileName;
    return 'Spek_Produk.pdf';
  }

  Product copyWith({
    String? id,
    String? sku,
    String? brand,
    ProductCategory? category,
    String? series,
    String? type,
    String? name,
    String? viscosity,
    String? apiSpec,
    bool clearApiSpec = false,
    String? unitVolume,
    double? volumeInLiters,
    int? unitsPerPack,
    String? packUnit,
    String? packing,
    int? hargaNet,
    bool clearHargaNet = false,
    String? notes,
    bool clearNotes = false,
    String? imageUrl,
    bool clearImageUrl = false,
    String? specPdfUrl,
    String? specPdfName,
    bool clearSpecPdf = false,
    bool? isActive,
  }) {
    return Product(
      id: id ?? this.id,
      sku: sku ?? this.sku,
      brand: brand ?? this.brand,
      category: category ?? this.category,
      series: series ?? this.series,
      type: type ?? this.type,
      name: name ?? this.name,
      viscosity: viscosity ?? this.viscosity,
      apiSpec: clearApiSpec ? null : (apiSpec ?? this.apiSpec),
      unitVolume: unitVolume ?? this.unitVolume,
      volumeInLiters: volumeInLiters ?? this.volumeInLiters,
      unitsPerPack: unitsPerPack ?? this.unitsPerPack,
      packUnit: packUnit ?? this.packUnit,
      packing: packing ?? this.packing,
      hargaNet: clearHargaNet ? null : (hargaNet ?? this.hargaNet),
      notes: clearNotes ? null : (notes ?? this.notes),
      imageUrl: clearImageUrl ? null : (imageUrl ?? this.imageUrl),
      specPdfUrl: clearSpecPdf ? null : (specPdfUrl ?? this.specPdfUrl),
      specPdfName: clearSpecPdf ? null : (specPdfName ?? this.specPdfName),
      isActive: isActive ?? this.isActive,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'sku': sku,
      'brand': brand,
      'category': category.name,
      'categoryLabel': category.label,
      'series': series,
      'type': type,
      'name': name,
      'viscosity': viscosity,
      'apiSpec': apiSpec,
      'unitVolume': unitVolume,
      'volumeInLiters': volumeInLiters,
      'unitsPerPack': unitsPerPack,
      'packUnit': packUnit,
      'packing': packing,
      'hargaNet': hargaNet,
      'notes': notes,
      'imageUrl': imageUrl,
      'specPdfUrl': specPdfUrl,
      'specPdfName': specPdfName,
      'isActive': isActive,
    };
  }

  factory Product.fromMap(Map<String, dynamic> map) {
    final categoryName = map['category'] as String? ?? 'motor';
    final category = ProductCategory.values.firstWhere(
      (item) => item.name == categoryName,
      orElse: () => ProductCategory.motor,
    );

    return Product(
      id: map['id'] as String? ?? '',
      sku: map['sku'] as String? ?? '',
      brand: map['brand'] as String? ?? 'CASTELUBE',
      category: category,
      series: map['series'] as String? ?? 'Reguler',
      type: map['type'] as String? ?? 'Oli Mesin',
      name: map['name'] as String? ?? '',
      viscosity: map['viscosity'] as String? ?? '',
      apiSpec: map['apiSpec'] as String?,
      unitVolume: map['unitVolume'] as String? ?? '',
      volumeInLiters: (map['volumeInLiters'] as num?)?.toDouble() ?? 0.0,
      unitsPerPack: (map['unitsPerPack'] as num?)?.toInt() ?? 1,
      packUnit: map['packUnit'] as String? ?? 'Dus',
      packing: map['packing'] as String? ?? '',
      hargaNet: (map['hargaNet'] as num?)?.toInt(),
      notes: map['notes'] as String?,
      imageUrl: map['imageUrl'] as String?,
      specPdfUrl: map['specPdfUrl'] as String?,
      specPdfName: map['specPdfName'] as String?,
      isActive: map['isActive'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toDbMap({
    bool includeId = false,
    bool includeImageUrl = true,
    bool includeSpecPdf = true,
    bool omitEmptySku = false,
  }) {
    return {
      if (includeId && id.isNotEmpty) 'id': id,
      if (!omitEmptySku || sku.trim().isNotEmpty) 'sku': sku,
      'brand': brand,
      'category': category.name,
      'series': series,
      'product_type': type,
      'name': name,
      'viscosity': viscosity,
      'api_spec': apiSpec,
      'unit_volume': unitVolume,
      'volume_in_liters': volumeInLiters,
      'units_per_pack': unitsPerPack,
      'pack_unit': packUnit,
      'packing': packing,
      'harga_net': hargaNet,
      'notes': notes,
      if (includeImageUrl) 'image_url': imageUrl,
      if (includeSpecPdf) 'spec_pdf_url': specPdfUrl,
      if (includeSpecPdf) 'spec_pdf_name': specPdfName,
      'is_active': isActive,
    };
  }

  factory Product.fromDbMap(Map<String, dynamic> map) {
    final categoryName = map['category'] as String? ?? 'motor';
    final category = ProductCategory.values.firstWhere(
      (item) => item.name == categoryName,
      orElse: () => ProductCategory.motor,
    );

    return Product(
      id: map['id']?.toString() ?? '',
      sku: map['sku'] as String? ?? '',
      brand: map['brand'] as String? ?? 'CASTELUBE',
      category: category,
      series: map['series'] as String? ?? 'Reguler',
      type: map['product_type'] as String? ?? 'Oli Mesin',
      name: map['name'] as String? ?? '',
      viscosity: map['viscosity'] as String? ?? '',
      apiSpec: map['api_spec'] as String?,
      unitVolume: map['unit_volume'] as String? ?? '',
      volumeInLiters: (map['volume_in_liters'] as num?)?.toDouble() ?? 0.0,
      unitsPerPack: (map['units_per_pack'] as num?)?.toInt() ?? 1,
      packUnit: map['pack_unit'] as String? ?? 'Dus',
      packing: map['packing'] as String? ?? '',
      hargaNet: (map['harga_net'] as num?)?.toInt(),
      notes: map['notes'] as String?,
      imageUrl: map['image_url'] as String?,
      specPdfUrl: map['spec_pdf_url'] as String?,
      specPdfName: map['spec_pdf_name'] as String?,
      isActive: map['is_active'] as bool? ?? true,
    );
  }
}
