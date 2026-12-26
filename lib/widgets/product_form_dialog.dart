import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/master_data.dart';
import '../models/product.dart';
import '../utils/formatters.dart';
import 'image_viewer_dialog.dart';
import 'pdf_spec_viewer_dialog.dart';
import 'product_image_avatar.dart';

class ProductFormResult {
  const ProductFormResult({
    required this.product,
    this.imageBytes,
    this.imageFileName,
    this.removeImage = false,
    this.specPdfBytes,
    this.specPdfFileName,
    this.removeSpecPdf = false,
  });

  final Product product;
  final Uint8List? imageBytes;
  final String? imageFileName;
  final bool removeImage;
  final Uint8List? specPdfBytes;
  final String? specPdfFileName;
  final bool removeSpecPdf;
}

class ProductFormDialog extends StatefulWidget {
  const ProductFormDialog({
    super.key,
    this.existingProduct,
  });

  final Product? existingProduct;

  @override
  State<ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends State<ProductFormDialog> {
  static const int _maxImageSizeBytes = 5 * 1024 * 1024; // 5 MB
  static const int _maxPdfSizeBytes = 10 * 1024 * 1024; // 10 MB

  final _formKey = GlobalKey<FormState>();
  final _imagePicker = ImagePicker();

  late final TextEditingController _brandController;
  late final TextEditingController _nameController;
  late final TextEditingController _seriesController;
  late final TextEditingController _viscosityController;
  late final TextEditingController _apiSpecController;
  late final TextEditingController _unitVolumeController;
  late final TextEditingController _volumeLitersController;
  late final TextEditingController _unitsPerPackController;
  late final TextEditingController _packingController;
  late final TextEditingController _hargaNetController;
  late final TextEditingController _notesController;

  late ProductCategory _category;
  late String _type;
  late String _packUnit;
  late bool _isActive;

  Uint8List? _pickedImageBytes;
  String? _pickedImageFileName;
  bool _removeExistingImage = false;
  String? _imageError;
  bool _isPickingImage = false;

  Uint8List? _pickedPdfBytes;
  String? _pickedPdfFileName;
  bool _removeExistingPdf = false;
  String? _pdfError;
  bool _isPickingPdf = false;

  bool get _isEditing => widget.existingProduct != null;

  bool get _hasDisplayedImage =>
      _pickedImageBytes != null ||
      (!_removeExistingImage && (widget.existingProduct?.hasImage ?? false));

  bool get _hasDisplayedPdf =>
      _pickedPdfBytes != null ||
      (!_removeExistingPdf && (widget.existingProduct?.hasSpecPdf ?? false));

  String get _displayedPdfName {
    if (_pickedPdfFileName != null && _pickedPdfFileName!.isNotEmpty) {
      return _pickedPdfFileName!;
    }
    if (!_removeExistingPdf && (widget.existingProduct?.hasSpecPdf ?? false)) {
      return widget.existingProduct!.displaySpecPdfName;
    }
    return '';
  }

  @override
  void initState() {
    super.initState();
    final product = widget.existingProduct;
    _category = product?.category ?? ProductCategory.motor;
    _type = product?.type ?? 'Oli Mesin';
    _packUnit = product?.packUnit ?? 'Dus';
    _isActive = product?.isActive ?? true;

    _brandController =
        TextEditingController(text: product?.brand ?? BrandInfo.brandName);
    _nameController = TextEditingController(text: product?.name ?? '');
    _seriesController = TextEditingController(text: product?.series ?? 'Reguler');
    _viscosityController = TextEditingController(text: product?.viscosity ?? '');
    _apiSpecController = TextEditingController(text: product?.apiSpec ?? '');
    _unitVolumeController =
        TextEditingController(text: product?.unitVolume ?? '');
    _volumeLitersController = TextEditingController(
      text: product != null ? product.volumeInLiters.toString() : '',
    );
    _unitsPerPackController = TextEditingController(
      text: product != null ? product.unitsPerPack.toString() : '24',
    );
    _packingController = TextEditingController(text: product?.packing ?? '');
    _hargaNetController = TextEditingController(
      text: product?.hargaNet != null ? formatNumberId(product!.hargaNet!) : '',
    );
    _notesController = TextEditingController(text: product?.notes ?? '');
  }

  @override
  void dispose() {
    _brandController.dispose();
    _nameController.dispose();
    _seriesController.dispose();
    _viscosityController.dispose();
    _apiSpecController.dispose();
    _unitVolumeController.dispose();
    _volumeLitersController.dispose();
    _unitsPerPackController.dispose();
    _packingController.dispose();
    _hargaNetController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    setState(() {
      _isPickingImage = true;
      _imageError = null;
    });

    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      if (picked == null) {
        if (mounted) setState(() => _isPickingImage = false);
        return;
      }

      final bytes = await picked.readAsBytes();
      if (bytes.length > _maxImageSizeBytes) {
        if (!mounted) return;
        setState(() {
          _isPickingImage = false;
          _imageError = 'Ukuran gambar maksimal 5 MB.';
        });
        return;
      }

      if (!mounted) return;
      setState(() {
        _pickedImageBytes = bytes;
        _pickedImageFileName = picked.name;
        _removeExistingImage = false;
        _isPickingImage = false;
        _imageError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isPickingImage = false;
        _imageError = 'Gagal memilih gambar: $error';
      });
    }
  }

  void _clearImage() {
    setState(() {
      _pickedImageBytes = null;
      _pickedImageFileName = null;
      _removeExistingImage = true;
      _imageError = null;
    });
  }

  Future<void> _pickSpecPdf() async {
    setState(() {
      _isPickingPdf = true;
      _pdfError = null;
    });

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) {
        if (mounted) setState(() => _isPickingPdf = false);
        return;
      }

      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        if (!mounted) return;
        setState(() {
          _isPickingPdf = false;
          _pdfError = 'File PDF tidak dapat dibaca. Coba pilih file lain.';
        });
        return;
      }
      if (bytes.length > _maxPdfSizeBytes) {
        if (!mounted) return;
        setState(() {
          _isPickingPdf = false;
          _pdfError = 'Ukuran PDF maksimal 10 MB.';
        });
        return;
      }

      if (!mounted) return;
      setState(() {
        _pickedPdfBytes = bytes;
        _pickedPdfFileName = file.name;
        _removeExistingPdf = false;
        _isPickingPdf = false;
        _pdfError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isPickingPdf = false;
        _pdfError = 'Gagal memilih file PDF: $error';
      });
    }
  }

  void _clearSpecPdf() {
    setState(() {
      _pickedPdfBytes = null;
      _pickedPdfFileName = null;
      _removeExistingPdf = true;
      _pdfError = null;
    });
  }

  void _previewSpecPdf() {
    final title = _nameController.text.trim().isEmpty
        ? 'Pratinjau PDF Spesifikasi'
        : 'Spek ${_nameController.text.trim()}';
    showSpecPdfViewerDialog(
      context,
      title: title,
      fileName: _displayedPdfName.isEmpty ? 'spek_produk.pdf' : _displayedPdfName,
      pdfUrl: _removeExistingPdf ? null : widget.existingProduct?.specPdfUrl,
      overrideBytes: _pickedPdfBytes,
    );
  }

  void _previewImage() {
    final title = _nameController.text.trim().isEmpty
        ? 'Pratinjau Gambar Produk'
        : _nameController.text.trim();

    showRawImageViewer(
      context,
      title: title,
      subtitle: _category.label,
      imageBytes: _pickedImageBytes,
      imageUrl: _removeExistingImage ? null : widget.existingProduct?.imageUrl,
    );
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final volumeLiters =
        double.parse(_volumeLitersController.text.trim().replaceAll(',', '.'));
    final unitsPerPack = int.parse(_unitsPerPackController.text.trim());
    final apiSpec = _apiSpecController.text.trim();
    final hargaNetRaw =
        _hargaNetController.text.trim().replaceAll('.', '').replaceAll(',', '');
    final hargaNet = hargaNetRaw.isEmpty ? null : int.parse(hargaNetRaw);
    final notes = _notesController.text.trim();
    final nowId = DateTime.now().microsecondsSinceEpoch.toString();

    final existingUrl =
        _removeExistingImage ? null : widget.existingProduct?.imageUrl;
    final existingPdfUrl =
        _removeExistingPdf ? null : widget.existingProduct?.specPdfUrl;
    final existingPdfName =
        _removeExistingPdf ? null : widget.existingProduct?.specPdfName;

    // SKU dikosongkan saat tambah produk baru agar fungsi & trigger Postgres
    // menghasilkan kode SKU otomatis di database.
    final product = Product(
      id: widget.existingProduct?.id ?? 'prd-$nowId',
      sku: widget.existingProduct?.sku ?? '',
      brand: _brandController.text.trim(),
      category: _category,
      series: _seriesController.text.trim(),
      type: _type,
      name: _nameController.text.trim(),
      viscosity: _viscosityController.text.trim(),
      apiSpec: apiSpec.isEmpty ? null : apiSpec,
      unitVolume: _unitVolumeController.text.trim(),
      volumeInLiters: volumeLiters,
      unitsPerPack: unitsPerPack,
      packUnit: _packUnit,
      packing: _packingController.text.trim(),
      hargaNet: hargaNet,
      notes: notes.isEmpty ? null : notes,
      imageUrl: existingUrl,
      specPdfUrl: existingPdfUrl,
      specPdfName: existingPdfName,
      isActive: _isActive,
    );

    Navigator.of(context).pop(
      ProductFormResult(
        product: product,
        imageBytes: _pickedImageBytes,
        imageFileName: _pickedImageFileName,
        removeImage: _removeExistingImage,
        specPdfBytes: _pickedPdfBytes,
        specPdfFileName: _pickedPdfFileName,
        removeSpecPdf: _removeExistingPdf,
      ),
    );
  }

  String? _requiredValidator(String? value, String label) {
    if (value == null || value.trim().isEmpty) {
      return '$label wajib diisi';
    }
    return null;
  }

  Widget _buildImageSection() {
    final previewProduct = Product(
      id: widget.existingProduct?.id ?? '',
      sku: widget.existingProduct?.sku ?? '',
      brand: _brandController.text.trim(),
      category: _category,
      series: _seriesController.text.trim(),
      type: _type,
      name: _nameController.text.trim().isEmpty
          ? 'Gambar Produk'
          : _nameController.text.trim(),
      viscosity: '',
      unitVolume: '',
      volumeInLiters: 1,
      unitsPerPack: 1,
      packUnit: _packUnit,
      packing: '',
      imageUrl: _removeExistingImage ? null : widget.existingProduct?.imageUrl,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: _hasDisplayedImage ? _previewImage : null,
                child: ProductImageAvatar(
                  product: previewProduct,
                  size: 68,
                  borderRadius: 12,
                  enableTapToZoom: false,
                  overrideBytes: _pickedImageBytes,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Foto / Icon Produk',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _hasDisplayedImage
                          ? 'Gambar tampil sebagai icon produk dan dapat diklik untuk diperbesar.'
                          : 'Upload foto JPG/PNG/WebP (maks. 5 MB).',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                          ),
                          onPressed: _isPickingImage
                              ? null
                              : () => _pickImage(ImageSource.gallery),
                          icon: _isPickingImage
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.upload_rounded, size: 16),
                          label: Text(
                            _hasDisplayedImage ? 'Ganti Foto' : 'Upload Foto',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        if (_hasDisplayedImage)
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              foregroundColor: const Color(0xFFC62828),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                            ),
                            onPressed: _isPickingImage ? null : _clearImage,
                            icon: const Icon(Icons.delete_outline_rounded, size: 16),
                            label: const Text(
                              'Hapus',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_imageError != null) ...[
            const SizedBox(height: 8),
            Text(
              _imageError!,
              style: const TextStyle(
                fontSize: 11,
                color: Color(0xFFC62828),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          if (_pickedImageFileName != null) ...[
            const SizedBox(height: 6),
            Text(
              'File foto: $_pickedImageFileName',
              style: TextStyle(
                fontSize: 11,
                color: Colors.green.shade700,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSpecPdfSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _hasDisplayedPdf
            ? const Color(0xFFFFF5F5)
            : const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _hasDisplayedPdf
              ? const Color(0xFFEF9A9A)
              : const Color(0xFFE5E7EB),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.picture_as_pdf_rounded,
                size: 32,
                color: _hasDisplayedPdf
                    ? const Color(0xFFC62828)
                    : Colors.grey.shade500,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'PDF Spesifikasi Produk',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _hasDisplayedPdf
                          ? _displayedPdfName
                          : 'Upload TDS / spek PDF (maks. 10 MB). Disimpan di Supabase & di-cache lokal saat dibuka.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: _hasDisplayedPdf
                            ? const Color(0xFF374151)
                            : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                ),
                onPressed: _isPickingPdf ? null : _pickSpecPdf,
                icon: _isPickingPdf
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.upload_file_rounded, size: 16),
                label: Text(
                  _hasDisplayedPdf ? 'Ganti PDF' : 'Upload PDF Spek',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              if (_hasDisplayedPdf)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: const Color(0xFF1E3A5F),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                  ),
                  onPressed: _previewSpecPdf,
                  icon: const Icon(Icons.menu_book_rounded, size: 16),
                  label: const Text(
                    'Baca PDF',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              if (_hasDisplayedPdf)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: const Color(0xFFC62828),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                  ),
                  onPressed: _isPickingPdf ? null : _clearSpecPdf,
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: const Text(
                    'Hapus',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
          if (_pdfError != null) ...[
            const SizedBox(height: 6),
            Text(
              _pdfError!,
              style: const TextStyle(
                fontSize: 11,
                color: Color(0xFFC62828),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          if (_pickedPdfBytes != null && _pickedPdfFileName != null) ...[
            const SizedBox(height: 4),
            Text(
              'PDF dipilih: $_pickedPdfFileName (${formatFileSize(_pickedPdfBytes!.length)})',
              style: TextStyle(
                fontSize: 11,
                color: Colors.green.shade700,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = _isPickingImage || _isPickingPdf;

    return AlertDialog(
      title: Text(_isEditing ? 'Ubah Data Produk' : 'Tambah Produk Baru'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildImageSection(),
                const SizedBox(height: 12),
                _buildSpecPdfSection(),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Nama Produk *',
                    hintText: 'Contoh: SAE 10W40 (1L)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  validator: (value) =>
                      _requiredValidator(value, 'Nama produk'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<ProductCategory>(
                        value: _category,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Kategori *',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: ProductCategory.values
                            .map(
                              (item) => DropdownMenuItem(
                                value: item,
                                child: Text(item.label),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _category = value);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _type,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Jenis Produk *',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'Oli Mesin',
                            child: Text('Oli Mesin'),
                          ),
                          DropdownMenuItem(
                            value: 'Oli Gear',
                            child: Text('Oli Gear'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _type = value);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _brandController,
                        decoration: const InputDecoration(
                          labelText: 'Merek *',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        validator: (value) => _requiredValidator(value, 'Merek'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _seriesController,
                        decoration: const InputDecoration(
                          labelText: 'Seri / Varian *',
                          hintText: 'Reguler, PREMIUM Adventure',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        validator: (value) => _requiredValidator(value, 'Seri'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _viscosityController,
                        decoration: const InputDecoration(
                          labelText: 'Viskositas (SAE) *',
                          hintText: 'Contoh: SAE 10W40',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        validator: (value) =>
                            _requiredValidator(value, 'Viskositas'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _apiSpecController,
                        decoration: const InputDecoration(
                          labelText: 'Spesifikasi API',
                          hintText: 'Contoh: API SL / GL-5',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _unitVolumeController,
                        decoration: const InputDecoration(
                          labelText: 'Volume Kemasan *',
                          hintText: 'Contoh: 0.8 L, 1 L, 120 ml',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        validator: (value) =>
                            _requiredValidator(value, 'Volume kemasan'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _volumeLitersController,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Volume (Liter) *',
                          hintText: 'Contoh: 0.8 / 1 / 0.12',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        validator: (value) {
                          final requiredError =
                              _requiredValidator(value, 'Volume liter');
                          if (requiredError != null) return requiredError;
                          final parsed =
                              double.tryParse(value!.trim().replaceAll(',', '.'));
                          if (parsed == null || parsed <= 0) {
                            return 'Harus angka > 0';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _unitsPerPackController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Isi / Pack *',
                          hintText: 'Contoh: 24',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        validator: (value) {
                          final requiredError =
                              _requiredValidator(value, 'Isi per pack');
                          if (requiredError != null) return requiredError;
                          final parsed = int.tryParse(value!.trim());
                          if (parsed == null || parsed <= 0) {
                            return 'Harus bilangan bulat > 0';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _packUnit,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Satuan Pack *',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(value: 'Dus', child: Text('Dus')),
                          DropdownMenuItem(value: 'Drum', child: Text('Drum')),
                          DropdownMenuItem(value: 'Pail', child: Text('Pail')),
                          DropdownMenuItem(value: 'Karton', child: Text('Karton')),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _packUnit = value);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _packingController,
                  decoration: const InputDecoration(
                    labelText: 'Packing *',
                    hintText: 'Contoh: 24*1 L Dus / 4 x 5L Dus',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  validator: (value) => _requiredValidator(value, 'Packing'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _hargaNetController,
                  keyboardType: TextInputType.number,
                  inputFormatters: const [ThousandsSeparatorInputFormatter()],
                  decoration: const InputDecoration(
                    labelText: 'Harga Net / Cash (Rp)',
                    hintText: 'Contoh: 73.082',
                    prefixText: 'Rp ',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return null;
                    final parsed = parseIntDigits(value);
                    if (parsed == null || parsed < 0) {
                      return 'Harus berupa angka >= 0';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notesController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Catatan (Opsional)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Status Produk Aktif'),
                  value: _isActive,
                  onChanged: (value) => setState(() => _isActive = value),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: busy ? null : _submit,
          child: Text(_isEditing ? 'Simpan Perubahan' : 'Tambah Produk'),
        ),
      ],
    );
  }
}
