import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/master_data.dart';
import '../models/product.dart';
import '../repositories/product_repository.dart';
import '../services/spec_pdf_cache_service.dart';
import '../widgets/pdf_spec_viewer_dialog.dart';
import '../widgets/product_detail_sheet.dart';
import '../widgets/product_form_dialog.dart';
import '../widgets/product_image_avatar.dart';

class MasterDataScreen extends StatefulWidget {
  const MasterDataScreen({
    super.key,
    this.repository,
    this.onProductsChanged,
    this.onLockApp,
  });

  final ProductRepository? repository;
  final ValueChanged<List<Product>>? onProductsChanged;
  final VoidCallback? onLockApp;

  @override
  State<MasterDataScreen> createState() => _MasterDataScreenState();
}

class _MasterDataScreenState extends State<MasterDataScreen> {
  final TextEditingController _searchController = TextEditingController();
  late final ProductRepository _repository;

  List<Product> _products = [];
  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorMessage;

  ProductCategory? _selectedCategory;
  String? _selectedType;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? SupabaseProductRepository();
    _loadProducts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadProducts({bool showFullLoader = true}) async {
    if (showFullLoader) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    } else {
      setState(() => _errorMessage = null);
    }

    try {
      final items = await _repository.fetchProducts();
      if (!mounted) return;
      setState(() {
        _products = items;
        _isLoading = false;
      });
      widget.onProductsChanged?.call(List<Product>.unmodifiable(items));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = _formatError(error);
      });
    }
  }

  String _formatError(Object error) {
    if (error is PostgrestException) {
      if (error.code == '23505') {
        return 'Data produk bentrok dengan data yang sudah terdaftar.';
      }
      return error.message;
    }
    return error.toString();
  }

  List<Product> get _filteredProducts {
    final query = _searchQuery.trim().toLowerCase();
    return _products.where((product) {
      if (_selectedCategory != null && product.category != _selectedCategory) {
        return false;
      }
      if (_selectedType != null && product.type != _selectedType) {
        return false;
      }
      if (query.isEmpty) {
        return true;
      }
      final searchable = [
        product.brand,
        product.name,
        product.category.label,
        product.series,
        product.type,
        product.viscosity,
        product.apiSpec ?? '',
        product.unitVolume,
        product.packing,
        product.packUnit,
        product.specPdfName ?? '',
      ].join(' ').toLowerCase();
      return searchable.contains(query);
    }).toList();
  }

  int get _motorCount => _products.where((p) => p.category == ProductCategory.motor).length;
  int get _mobilCount => _products.where((p) => p.category == ProductCategory.mobil).length;
  int get _industriCount => _products.where((p) => p.category == ProductCategory.industri).length;
  int get _activeCount => _products.where((p) => p.isActive).length;

  void _notifyProductsChanged() {
    widget.onProductsChanged?.call(List<Product>.unmodifiable(_products));
  }

  Future<void> _openAddDialog() async {
    final formResult = await showDialog<ProductFormResult>(
      context: context,
      builder: (_) => const ProductFormDialog(),
    );
    if (formResult == null) return;

    setState(() => _isSaving = true);
    try {
      var candidate = formResult.product;
      final uploadKey = candidate.name.trim().isEmpty
          ? 'produk'
          : candidate.name.trim();
      if (formResult.imageBytes != null && formResult.imageFileName != null) {
        final imageUrl = await _repository.uploadProductImage(
          sku: uploadKey,
          bytes: formResult.imageBytes!,
          fileName: formResult.imageFileName!,
        );
        candidate = candidate.copyWith(imageUrl: imageUrl);
      }
      if (formResult.specPdfBytes != null &&
          formResult.specPdfFileName != null) {
        final uploadedPdf = await _repository.uploadProductSpecPdf(
          productKey: uploadKey,
          bytes: formResult.specPdfBytes!,
          fileName: formResult.specPdfFileName!,
        );
        candidate = candidate.copyWith(
          specPdfUrl: uploadedPdf.url,
          specPdfName: uploadedPdf.fileName,
        );
      }

      final created = await _repository.createProduct(candidate);
      if (!mounted) return;
      setState(() {
        _products = [..._products, created]
          ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        _isSaving = false;
      });
      _notifyProductsChanged();
      _showSnackBar('Produk "${created.name}" tersimpan ke Supabase.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showSnackBar('Gagal menambah produk: ${_formatError(error)}', isError: true);
    }
  }

  Future<void> _openEditDialog(Product product) async {
    final formResult = await showDialog<ProductFormResult>(
      context: context,
      builder: (_) => ProductFormDialog(existingProduct: product),
    );
    if (formResult == null) return;

    setState(() => _isSaving = true);
    try {
      var candidate = formResult.product;
      final previousImageUrl = product.imageUrl;
      final previousPdfUrl = product.specPdfUrl;
      String? urlToDelete;
      String? pdfToDelete;

      if (formResult.imageBytes != null && formResult.imageFileName != null) {
        final newUrl = await _repository.uploadProductImage(
          sku: candidate.sku.isEmpty ? candidate.name : candidate.sku,
          bytes: formResult.imageBytes!,
          fileName: formResult.imageFileName!,
        );
        candidate = candidate.copyWith(imageUrl: newUrl);
        if (previousImageUrl != null &&
            previousImageUrl.isNotEmpty &&
            previousImageUrl != newUrl) {
          urlToDelete = previousImageUrl;
        }
      } else if (formResult.removeImage &&
          previousImageUrl != null &&
          previousImageUrl.isNotEmpty) {
        candidate = candidate.copyWith(clearImageUrl: true);
        urlToDelete = previousImageUrl;
      }

      if (formResult.specPdfBytes != null &&
          formResult.specPdfFileName != null) {
        final uploadedPdf = await _repository.uploadProductSpecPdf(
          productKey: candidate.sku.isEmpty ? candidate.name : candidate.sku,
          bytes: formResult.specPdfBytes!,
          fileName: formResult.specPdfFileName!,
        );
        candidate = candidate.copyWith(
          specPdfUrl: uploadedPdf.url,
          specPdfName: uploadedPdf.fileName,
        );
        if (previousPdfUrl != null &&
            previousPdfUrl.isNotEmpty &&
            previousPdfUrl != uploadedPdf.url) {
          pdfToDelete = previousPdfUrl;
        }
      } else if (formResult.removeSpecPdf &&
          previousPdfUrl != null &&
          previousPdfUrl.isNotEmpty) {
        candidate = candidate.copyWith(clearSpecPdf: true);
        pdfToDelete = previousPdfUrl;
      }

      final updated = await _repository.updateProduct(candidate);
      if (urlToDelete != null) {
        await _repository.deleteProductImage(urlToDelete);
      }
      if (pdfToDelete != null) {
        await _repository.deleteProductSpecPdf(pdfToDelete);
        await SpecPdfCacheService.evict(pdfToDelete);
      }

      if (!mounted) return;
      setState(() {
        _products = [
          for (final item in _products)
            if (item.id == updated.id) updated else item,
        ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        _isSaving = false;
      });
      _notifyProductsChanged();
      _showSnackBar('Produk "${updated.name}" diperbarui.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showSnackBar('Gagal memperbarui produk: ${_formatError(error)}', isError: true);
    }
  }

  Future<void> _toggleActive(Product product) async {
    final candidate = product.copyWith(isActive: !product.isActive);
    setState(() => _isSaving = true);
    try {
      final updated = await _repository.updateProduct(candidate);
      if (!mounted) return;
      setState(() {
        _products = [
          for (final item in _products)
            if (item.id == updated.id) updated else item,
        ];
        _isSaving = false;
      });
      _notifyProductsChanged();
      _showSnackBar(
        'Status "${updated.name}" diubah menjadi ${updated.isActive ? 'Aktif' : 'Nonaktif'}.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showSnackBar('Gagal mengubah status: ${_formatError(error)}', isError: true);
    }
  }

  Future<void> _confirmDelete(Product product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Produk?'),
        content: Text(
          'Produk "${product.name}" akan dihapus dari database Supabase.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFC62828)),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isSaving = true);
    try {
      await _repository.deleteProduct(product.id);
      if (product.hasImage) {
        await _repository.deleteProductImage(product.imageUrl!);
      }
      if (product.hasSpecPdf) {
        await _repository.deleteProductSpecPdf(product.specPdfUrl!);
        await SpecPdfCacheService.evict(product.specPdfUrl!);
      }
      if (!mounted) return;
      setState(() {
        _products = _products.where((item) => item.id != product.id).toList();
        _isSaving = false;
      });
      _notifyProductsChanged();
      _showSnackBar('Produk "${product.name}" dihapus dari Supabase.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showSnackBar('Gagal menghapus produk: ${_formatError(error)}', isError: true);
    }
  }

  void _showProductDetail(Product product) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => ProductDetailSheet(
        product: product,
        onEdit: () {
          Navigator.of(sheetContext).pop();
          _openEditDialog(product);
        },
        onToggleActive: () {
          Navigator.of(sheetContext).pop();
          _toggleActive(product);
        },
        onDelete: () {
          Navigator.of(sheetContext).pop();
          _confirmDelete(product);
        },
      ),
    );
  }

  Future<void> _copyJsonToClipboard() async {
    final payload = {
      'brand': BrandInfo.brandName,
      'tagline': BrandInfo.tagline,
      'distributor': BrandInfo.distributorName,
      'phone': BrandInfo.distributorPhone,
      'totalProducts': _products.length,
      'products': _products.map((p) => p.toMap()).toList(),
    };
    const encoder = JsonEncoder.withIndent('  ');
    await Clipboard.setData(ClipboardData(text: encoder.convert(payload)));
    _showSnackBar('Data master JSON (${_products.length} produk) disalin ke clipboard.');
  }

  Future<void> _confirmSyncSeedData() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sinkronkan 16 Data Awal?'),
        content: const Text(
          'Aksi ini akan memulihkan/memperbarui 16 produk katalog awal CASTELUBE ANDROFA di Supabase tanpa menghapus produk tambahan lainnya.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sinkronkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isSaving = true);
    try {
      final restored = await _repository.resetToDefaultSeed();
      if (!mounted) return;
      setState(() {
        _products = restored;
        _selectedCategory = null;
        _selectedType = null;
        _searchQuery = '';
        _searchController.clear();
        _isSaving = false;
      });
      _notifyProductsChanged();
      _showSnackBar('16 produk awal CASTELUBE berhasil disinkronkan.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showSnackBar('Gagal sinkronisasi data: ${_formatError(error)}', isError: true);
    }
  }

  void _showBrandInfoDialog() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(BrandInfo.brandName),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              BrandInfo.tagline,
              style: TextStyle(fontStyle: FontStyle.italic),
            ),
            SizedBox(height: 12),
            Text('Distributor: ${BrandInfo.distributorName}'),
            SizedBox(height: 4),
            Text('Kontak: ${BrandInfo.distributorPhone}'),
            SizedBox(height: 4),
            Text('Penyimpanan: Supabase (public.products)'),
            SizedBox(height: 12),
            Text(
              'Catatan: Master data ini memuat informasi produk, packing, dan Harga Net (dari kolom HARGA CASH katalog). Kolom Harga reguler dan HET tidak disertakan.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? const Color(0xFFC62828) : null,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredProducts;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E242B),
        foregroundColor: Colors.white,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Master Data Produk',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            Text(
              '${BrandInfo.brandName} • ${BrandInfo.distributorName} • Supabase',
              style: TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          if (widget.onLockApp != null)
            IconButton(
              tooltip: 'Kunci Aplikasi',
              onPressed: widget.onLockApp,
              icon: const Icon(Icons.lock_outline_rounded),
            ),
          IconButton(
            tooltip: 'Muat Ulang dari Supabase',
            onPressed: _isSaving ? null : () => _loadProducts(),
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'Info Distributor',
            onPressed: _showBrandInfoDialog,
            icon: const Icon(Icons.info_outline_rounded),
          ),
          PopupMenuButton<String>(
            tooltip: 'Opsi Lainnya',
            onSelected: (value) {
              if (value == 'copy_json') {
                _copyJsonToClipboard();
              } else if (value == 'sync_seed') {
                _confirmSyncSeedData();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'copy_json',
                child: Row(
                  children: [
                    Icon(Icons.copy_rounded, size: 18),
                    SizedBox(width: 8),
                    Text('Salin Data JSON'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'sync_seed',
                child: Row(
                  children: [
                    Icon(Icons.sync_rounded, size: 18),
                    SizedBox(width: 8),
                    Text('Sinkronkan Data Awal'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 780;

          return Column(
            children: [
              if (_isSaving) const LinearProgressIndicator(minHeight: 3),
              _buildHeaderPanel(isWide),
              Expanded(
                child: _buildBodyContent(filtered, isWide),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isSaving ? null : _openAddDialog,
        backgroundColor: const Color(0xFFB71C1C),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah Produk'),
      ),
    );
  }

  Widget _buildBodyContent(List<Product> filtered, bool isWide) {
    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Memuat master data dari Supabase...'),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_rounded, size: 52, color: Colors.red.shade400),
              const SizedBox(height: 12),
              const Text(
                'Gagal memuat data dari Supabase',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => _loadProducts(),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }

    if (filtered.isEmpty) {
      return _buildEmptyState();
    }

    return RefreshIndicator(
      onRefresh: () => _loadProducts(showFullLoader: false),
      child: isWide ? _buildDesktopTable(filtered) : _buildMobileList(filtered),
    );
  }

  Widget _buildHeaderPanel(bool isWide) {
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: EdgeInsets.fromLTRB(
        isWide ? 24 : 12,
        8,
        isWide ? 24 : 12,
        8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSummaryRow(isWide),
          const SizedBox(height: 8),
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _searchQuery = value),
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Cari nama produk, SAE, API, seri, atau packing...',
              prefixIcon: const Icon(Icons.search_rounded, size: 19),
              prefixIconConstraints: const BoxConstraints(minWidth: 38, minHeight: 36),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      tooltip: 'Hapus pencarian',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                      icon: const Icon(Icons.close_rounded, size: 18),
                    )
                  : null,
              filled: true,
              fillColor: const Color(0xFFF3F4F6),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              isDense: true,
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: Text('Semua (${_products.length})', style: const TextStyle(fontSize: 11.5)),
                  selected: _selectedCategory == null,
                  onSelected: (_) => setState(() => _selectedCategory = null),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: Text('Motor ($_motorCount)', style: const TextStyle(fontSize: 11.5)),
                  selected: _selectedCategory == ProductCategory.motor,
                  onSelected: (_) => setState(
                    () => _selectedCategory =
                        _selectedCategory == ProductCategory.motor ? null : ProductCategory.motor,
                  ),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: Text('Mobil ($_mobilCount)', style: const TextStyle(fontSize: 11.5)),
                  selected: _selectedCategory == ProductCategory.mobil,
                  onSelected: (_) => setState(
                    () => _selectedCategory =
                        _selectedCategory == ProductCategory.mobil ? null : ProductCategory.mobil,
                  ),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: Text('Industri ($_industriCount)', style: const TextStyle(fontSize: 11.5)),
                  selected: _selectedCategory == ProductCategory.industri,
                  onSelected: (_) => setState(
                    () => _selectedCategory =
                        _selectedCategory == ProductCategory.industri
                            ? null
                            : ProductCategory.industri,
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  height: 20,
                  width: 1,
                  color: Colors.grey.shade300,
                ),
                const SizedBox(width: 10),
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: const Text('Oli Mesin', style: TextStyle(fontSize: 11.5)),
                  selected: _selectedType == 'Oli Mesin',
                  onSelected: (_) => setState(
                    () => _selectedType = _selectedType == 'Oli Mesin' ? null : 'Oli Mesin',
                  ),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: const Text('Oli Gear', style: TextStyle(fontSize: 11.5)),
                  selected: _selectedType == 'Oli Gear',
                  onSelected: (_) => setState(
                    () => _selectedType = _selectedType == 'Oli Gear' ? null : 'Oli Gear',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(bool isWide) {
    final cards = [
      _SummaryCard(
        label: 'Total Produk',
        value: _products.length.toString(),
        color: const Color(0xFF1E242B),
        icon: Icons.inventory_2_outlined,
      ),
      _SummaryCard(
        label: 'Produk Motor',
        value: _motorCount.toString(),
        color: const Color(0xFFB71C1C),
        icon: Icons.two_wheeler_rounded,
      ),
      _SummaryCard(
        label: 'Produk Mobil',
        value: _mobilCount.toString(),
        color: const Color(0xFF1565C0),
        icon: Icons.directions_car_rounded,
      ),
      _SummaryCard(
        label: 'Produk Industri',
        value: _industriCount.toString(),
        color: const Color(0xFF00695C),
        icon: Icons.factory_rounded,
      ),
      _SummaryCard(
        label: 'Aktif',
        value: _activeCount.toString(),
        color: const Color(0xFF2E7D32),
        icon: Icons.check_circle_outline_rounded,
      ),
    ];

    if (isWide) {
      return Row(
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            Expanded(child: cards[i]),
            if (i < cards.length - 1) const SizedBox(width: 8),
          ],
        ],
      );
    }

    // Compact horizontal strip (~32px tinggi) agar daftar produk tampil lebih panjang.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            _SummaryCard(
              label: cards[i].label,
              value: cards[i].value,
              color: cards[i].color,
              icon: cards[i].icon,
              compact: true,
            ),
            if (i < cards.length - 1) const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }

  Widget _buildMobileList(List<Product> products) {
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      itemCount: products.length,
      itemBuilder: (context, index) {
        final product = products[index];

        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: Color(0xFFE5E7EB)),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _showProductDetail(product),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ProductImageAvatar(
                    product: product,
                    size: 48,
                    borderRadius: 10,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                product.name,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF111827),
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: product.isActive
                                    ? const Color(0xFFE8F5E9)
                                    : const Color(0xFFFBE9E7),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                product.isActive ? 'Aktif' : 'Nonaktif',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: product.isActive
                                      ? const Color(0xFF2E7D32)
                                      : const Color(0xFFC62828),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _MiniTag(text: product.category.label),
                            if (product.series != 'Reguler') _MiniTag(text: product.series),
                            _MiniTag(text: product.type),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.inventory_2_outlined, size: 15, color: Colors.grey.shade600),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    'Packing: ${product.packing}',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.grey.shade800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (product.apiSpec != null)
                              Text(
                                '• ${product.apiSpec}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(
                              Icons.payments_outlined,
                              size: 15,
                              color: Color(0xFFB71C1C),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                'Harga Net: ${product.formattedHargaNet}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFB71C1C),
                                ),
                              ),
                            ),
                            if (product.hasSpecPdf)
                              ActionChip(
                                visualDensity: VisualDensity.compact,
                                avatar: const Icon(
                                  Icons.picture_as_pdf_rounded,
                                  size: 15,
                                  color: Color(0xFFC62828),
                                ),
                                label: const Text(
                                  'Spek PDF',
                                  style: TextStyle(fontSize: 11),
                                ),
                                onPressed: () => showSpecPdfViewerDialog(
                                  context,
                                  title: 'Spek ${product.name}',
                                  fileName: product.displaySpecPdfName,
                                  pdfUrl: product.specPdfUrl,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDesktopTable(List<Product> products) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 96),
      child: Card(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFFE5E7EB)),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            showCheckboxColumn: false,
            headingRowColor: MaterialStateProperty.all(const Color(0xFFF3F4F6)),
            columnSpacing: 24,
            columns: const [
              DataColumn(label: Text('Foto', style: TextStyle(fontWeight: FontWeight.w700))),
              DataColumn(label: Text('Nama Produk', style: TextStyle(fontWeight: FontWeight.w700))),
              DataColumn(label: Text('Kategori', style: TextStyle(fontWeight: FontWeight.w700))),
              DataColumn(label: Text('Seri', style: TextStyle(fontWeight: FontWeight.w700))),
              DataColumn(label: Text('Jenis', style: TextStyle(fontWeight: FontWeight.w700))),
              DataColumn(label: Text('Viskositas', style: TextStyle(fontWeight: FontWeight.w700))),
              DataColumn(label: Text('Spec API', style: TextStyle(fontWeight: FontWeight.w700))),
              DataColumn(label: Text('Packing', style: TextStyle(fontWeight: FontWeight.w700))),
              DataColumn(label: Text('Spek PDF', style: TextStyle(fontWeight: FontWeight.w700))),
              DataColumn(
                label: Text('Harga Net', style: TextStyle(fontWeight: FontWeight.w700)),
                numeric: true,
              ),
              DataColumn(label: Text('Status', style: TextStyle(fontWeight: FontWeight.w700))),
              DataColumn(label: Text('Aksi', style: TextStyle(fontWeight: FontWeight.w700))),
            ],
            rows: products.map((product) {
              return DataRow(
                onSelectChanged: (_) => _showProductDetail(product),
                cells: [
                  DataCell(
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: ProductImageAvatar(
                        product: product,
                        size: 38,
                        borderRadius: 8,
                      ),
                    ),
                  ),
                  DataCell(
                    Text(
                      product.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  DataCell(Text(product.category.label)),
                  DataCell(Text(product.series)),
                  DataCell(Text(product.type)),
                  DataCell(Text(product.viscosity)),
                  DataCell(Text(product.apiSpec ?? '-')),
                  DataCell(Text(product.packing)),
                  DataCell(
                    product.hasSpecPdf
                        ? TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFFB71C1C),
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () => showSpecPdfViewerDialog(
                              context,
                              title: 'Spek ${product.name}',
                              fileName: product.displaySpecPdfName,
                              pdfUrl: product.specPdfUrl,
                            ),
                            icon: const Icon(Icons.picture_as_pdf_rounded, size: 17),
                            label: const Text('Buka PDF'),
                          )
                        : Text(
                            '-',
                            style: TextStyle(color: Colors.grey.shade500),
                          ),
                  ),
                  DataCell(
                    Text(
                      product.formattedHargaNet,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFB71C1C),
                      ),
                    ),
                  ),
                  DataCell(
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: product.isActive
                            ? const Color(0xFFE8F5E9)
                            : const Color(0xFFFBE9E7),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        product.isActive ? 'Aktif' : 'Nonaktif',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: product.isActive
                              ? const Color(0xFF2E7D32)
                              : const Color(0xFFC62828),
                        ),
                      ),
                    ),
                  ),
                  DataCell(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Ubah',
                          onPressed: _isSaving ? null : () => _openEditDialog(product),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                        ),
                        IconButton(
                          tooltip: 'Hapus',
                          onPressed: _isSaving ? null : () => _confirmDelete(product),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: Color(0xFFC62828),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off_rounded, size: 52, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            const Text(
              'Produk tidak ditemukan',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'Coba ubah kata kunci pencarian atau reset filter kategori.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600),
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: () {
                _searchController.clear();
                setState(() {
                  _searchQuery = '';
                  _selectedCategory = null;
                  _selectedType = null;
                });
              },
              child: const Text('Reset Filter'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
    this.compact = false,
  });

  final String label;
  final String value;
  final Color color;
  final IconData icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final labelText = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 11,
        color: Colors.grey.shade700,
        fontWeight: FontWeight.w500,
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 15),
          const SizedBox(width: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: color,
              height: 1.0,
            ),
          ),
          const SizedBox(width: 5),
          if (compact) labelText else Flexible(child: labelText),
        ],
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: Color(0xFF374151),
        ),
      ),
    );
  }
}
