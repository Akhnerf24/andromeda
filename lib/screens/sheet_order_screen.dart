import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/master_data.dart';
import '../models/product.dart';
import '../models/sheet_order.dart';
import '../repositories/sheet_order_repository.dart';
import '../utils/formatters.dart';
import '../utils/sheet_order_pdf.dart';
import '../utils/whatsapp_launcher.dart';
import '../widgets/castelube_logo.dart';
import '../widgets/map_location_picker_dialog.dart';
import '../widgets/product_image_avatar.dart';
import '../widgets/sheet_order_preview_dialog.dart';
import '../widgets/signature_pad_field.dart';

class _OrderRowDraft {
  _OrderRowDraft({
    this.productId,
    this.productSku,
    this.productName = '',
    this.unitsPerPack = 24,
    String quantityText = '',
    String unitPriceText = '',
  })  : qtyController = TextEditingController(text: quantityText),
        priceController = TextEditingController(text: unitPriceText);

  String? productId;
  String? productSku;
  String productName;
  int unitsPerPack;
  final TextEditingController qtyController;
  final TextEditingController priceController;

  int get quantity => int.tryParse(qtyController.text.trim()) ?? 0;
  int get unitPrice => parseIntDigits(priceController.text) ?? 0;
  int get lineTotal => (quantity > 0 && unitPrice > 0) ? quantity * unitPrice : 0;
  double get dusCount => unitsPerPack > 0 ? quantity / unitsPerPack : 0.0;

  bool get hasProduct => productName.trim().isNotEmpty;
  bool get isCompletelyEmpty =>
      !hasProduct &&
      qtyController.text.trim().isEmpty &&
      priceController.text.trim().isEmpty;

  void clear() {
    productId = null;
    productSku = null;
    productName = '';
    unitsPerPack = 24;
    qtyController.clear();
    priceController.clear();
  }

  void dispose() {
    qtyController.dispose();
    priceController.dispose();
  }
}

class SheetOrderScreen extends StatefulWidget {
  const SheetOrderScreen({
    super.key,
    required this.products,
    this.repository,
    this.onLockApp,
  });

  final List<Product> products;
  final SheetOrderRepository? repository;
  final VoidCallback? onLockApp;

  @override
  State<SheetOrderScreen> createState() => _SheetOrderScreenState();
}

class _SheetOrderScreenState extends State<SheetOrderScreen>
    with SingleTickerProviderStateMixin {
  static const int _defaultRowCount = 7;
  static const Color _navy = Color(0xFF1E3A5F);
  static const Color _darkAppBar = Color(0xFF1E242B);

  late final TabController _tabController;
  late final SheetOrderRepository _repository;

  final _formKey = GlobalKey<FormState>();
  final _workshopController = TextEditingController();
  final _ownerNameController = TextEditingController();
  final _addressController = TextEditingController();
  final _phoneController = TextEditingController();
  final _notesController = TextEditingController();
  final _historySearchController = TextEditingController();

  DateTime _orderDate = DateTime.now();
  ProductCategory? _selectedProductCategory;
  double? _latitude;
  double? _longitude;
  String? _locationLabel;
  String? _sellerSignature;
  String? _buyerSignature;
  SheetOrder? _editingOrder;
  List<_OrderRowDraft> _rows = [];

  List<SheetOrder> _orders = [];
  bool _isLoadingHistory = true;
  bool _isSaving = false;
  bool _isExportingPdf = false;
  String? _historyError;
  String _historyQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _repository = widget.repository ?? SupabaseSheetOrderRepository();
    _rows = List.generate(_defaultRowCount, (_) => _OrderRowDraft());
    _loadOrders();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _workshopController.dispose();
    _ownerNameController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    _notesController.dispose();
    _historySearchController.dispose();
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  int get _grandTotal => _rows.fold(0, (sum, row) => sum + row.lineTotal);
  int get _totalQty =>
      _rows.fold(0, (sum, row) => sum + (row.hasProduct ? row.quantity : 0));
  int get _filledItemCount =>
      _rows.where((row) => row.hasProduct && row.quantity > 0).length;

  List<SheetOrder> get _filteredOrders {
    final query = _historyQuery.trim().toLowerCase();
    if (query.isEmpty) return _orders;
    return _orders.where((order) {
      final hay = [
        order.orderNumber,
        order.workshopName,
        order.ownerName,
        order.address,
        order.phone,
        order.locationLabel ?? '',
        order.notes ?? '',
        ...order.items.map((e) => e.productName),
      ].join(' ').toLowerCase();
      return hay.contains(query);
    }).toList();
  }

  String _formatError(Object error) {
    if (error is PostgrestException) {
      return error.message;
    }
    return error.toString();
  }

  Future<void> _loadOrders({bool showLoader = true}) async {
    if (showLoader) {
      setState(() {
        _isLoadingHistory = true;
        _historyError = null;
      });
    } else {
      setState(() => _historyError = null);
    }

    try {
      final list = await _repository.fetchOrders();
      if (!mounted) return;
      setState(() {
        _orders = list;
        _isLoadingHistory = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoadingHistory = false;
        _historyError = _formatError(error);
      });
    }
  }

  void _addRow() {
    setState(() {
      _rows.add(_OrderRowDraft());
    });
  }

  void _removeOrClearRow(int index) {
    if (_rows.length > _defaultRowCount) {
      late final _OrderRowDraft removed;
      setState(() {
        removed = _rows.removeAt(index);
      });
      _disposeRowsLater([removed]);
    } else {
      setState(() {
        _rows[index].clear();
      });
    }
  }

  void _disposeRowsLater(List<_OrderRowDraft> oldRows) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final row in oldRows) {
        row.dispose();
      }
    });
  }

  void _resetForm({bool clearEditing = true}) {
    final oldRows = _rows;
    setState(() {
      if (clearEditing) _editingOrder = null;
      _workshopController.clear();
      _ownerNameController.clear();
      _addressController.clear();
      _phoneController.clear();
      _notesController.clear();
      _orderDate = DateTime.now();
      _selectedProductCategory = null;
      _latitude = null;
      _longitude = null;
      _locationLabel = null;
      _sellerSignature = null;
      _buyerSignature = null;
      _rows = List.generate(_defaultRowCount, (_) => _OrderRowDraft());
    });
    _disposeRowsLater(oldRows);
  }

  void _loadOrderForEdit(SheetOrder order) {
    final oldRows = _rows;

    final newRows = order.items
        .map(
          (item) => _OrderRowDraft(
            productId: item.productId,
            productSku: item.productSku,
            productName: item.productName,
            unitsPerPack: item.unitsPerPack,
            quantityText: item.quantity.toString(),
            unitPriceText: formatNumberId(item.unitPrice),
          ),
        )
        .toList();

    while (newRows.length < _defaultRowCount) {
      newRows.add(_OrderRowDraft());
    }

    setState(() {
      _editingOrder = order;
      _workshopController.text = order.workshopName;
      _ownerNameController.text = order.ownerName;
      _addressController.text = order.address;
      _phoneController.text = order.phone;
      _notesController.text = order.notes ?? '';
      _orderDate = order.orderDate;
      _selectedProductCategory = order.productCategory;
      _latitude = order.latitude;
      _longitude = order.longitude;
      _locationLabel = order.locationLabel;
      _sellerSignature = order.sellerSignature;
      _buyerSignature = order.buyerSignature;
      _rows = newRows;
    });
    _disposeRowsLater(oldRows);

    _tabController.animateTo(0);
  }

  Future<void> _pickLocationOnMap() async {
    final picked = await showMapLocationPickerDialog(
      context,
      initialLatitude: _latitude,
      initialLongitude: _longitude,
      initialLabel: _locationLabel,
    );
    if (picked == null) return;
    setState(() {
      _latitude = picked.latitude;
      _longitude = picked.longitude;
      _locationLabel = picked.label;
      if (picked.fillAddress) {
        _addressController.text = picked.label;
      }
    });
  }

  void _clearLocation() {
    setState(() {
      _latitude = null;
      _longitude = null;
      _locationLabel = null;
    });
  }

  Future<void> _pickOrderDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _orderDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      helpText: 'Pilih Tanggal Order',
    );
    if (picked == null) return;
    setState(() => _orderDate = picked);
  }

  Future<void> _openProductPicker(int rowIndex) async {
    final selected = await showModalBottomSheet<_ProductPickResult>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ProductPickerSheet(
        products: widget.products,
        currentName: _rows[rowIndex].productName,
        selectedCategory: _selectedProductCategory,
      ),
    );

    if (selected == null) return;
    setState(() {
      final row = _rows[rowIndex];
      if (selected.product != null) {
        final product = selected.product!;
        row.productId = _isUuid(product.id) ? product.id : null;
        row.productSku = product.sku;
        row.productName = product.name;
        row.unitsPerPack = product.unitsPerPack > 0 ? product.unitsPerPack : 24;
        row.priceController.text =
            product.hargaNet != null ? formatNumberId(product.hargaNet!) : '0';
      } else if (selected.customName != null &&
          selected.customName!.trim().isNotEmpty) {
        row.productId = null;
        row.productSku = null;
        row.productName = selected.customName!.trim();
        row.unitsPerPack = 24;
      }
    });
  }

  bool _isUuid(String value) {
    return RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(value);
  }

  List<SheetOrderItem> _collectValidItems() {
    final items = <SheetOrderItem>[];
    var lineNo = 1;
    for (final row in _rows) {
      if (row.hasProduct && row.quantity > 0) {
        final unitPrice = row.unitPrice;
        final total = row.quantity * unitPrice;
        items.add(
          SheetOrderItem(
            productId: row.productId,
            lineNo: lineNo,
            productName: row.productName.trim(),
            productSku: row.productSku,
            unitsPerPack: row.unitsPerPack > 0 ? row.unitsPerPack : 24,
            quantity: row.quantity,
            unitPrice: unitPrice,
            lineTotal: total,
          ),
        );
        lineNo++;
      }
    }
    return items;
  }

  Future<void> _openOrderMapLink(SheetOrder order) async {
    final rawUrl = order.openStreetMapUrl;
    if (rawUrl == null || rawUrl.isEmpty) {
      _showSnackBar('Order ini belum memiliki titik lokasi peta.', isError: true);
      return;
    }

    final uri = Uri.parse(rawUrl);
    try {
      var launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        launched = await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
      if (!launched && mounted) {
        _showSnackBar('Tidak dapat membuka link maps di perangkat ini.', isError: true);
      }
    } catch (error) {
      if (!mounted) return;
      _showSnackBar('Gagal membuka maps: $error', isError: true);
    }
  }

  SheetOrder _buildDraftOrder({String? orderNumber}) {
    final items = _collectValidItems();
    final total = items.fold<int>(0, (sum, item) => sum + item.lineTotal);
    final notes = _notesController.text.trim();
    final ownerName = _ownerNameController.text.trim();

    return SheetOrder(
      id: _editingOrder?.id ?? '',
      orderNumber: orderNumber ?? _editingOrder?.orderNumber ?? generateOrderNumber(),
      workshopName: _workshopController.text.trim(),
      ownerName: ownerName,
      orderDate: _orderDate,
      address: _addressController.text.trim(),
      phone: _phoneController.text.trim(),
      productCategory: _selectedProductCategory,
      paymentMethod: PaymentMethod.tempo,
      latitude: _latitude,
      longitude: _longitude,
      locationLabel: _locationLabel,
      notes: notes.isEmpty ? null : notes,
      buyerName: ownerName,
      sellerSignature: _sellerSignature,
      buyerSignature: _buyerSignature,
      subtotalAmount: total,
      discountPercent: 0,
      discountAmount: 0,
      totalAmount: total,
      items: items,
    );
  }

  Future<void> _exportOrderPdf(SheetOrder order) async {
    setState(() => _isExportingPdf = true);
    try {
      await downloadSheetOrderPdf(order, minRows: _defaultRowCount);
      if (!mounted) return;
      _showSnackBar(
        'PDF ${buildSheetOrderPdfFileName(order)} siap diunduh / dibagikan.',
      );
    } catch (error) {
      if (!mounted) return;
      _showSnackBar('Gagal export PDF: $error', isError: true);
    } finally {
      if (mounted) setState(() => _isExportingPdf = false);
    }
  }

  void _exportDraftPdf() {
    final draft = _buildDraftOrder(
      orderNumber: _editingOrder?.orderNumber ?? 'DRAFT',
    );
    _exportOrderPdf(
      draft.copyWith(
        workshopName:
            draft.workshopName.isEmpty ? '-' : draft.workshopName,
      ),
    );
  }

  void _openDraftPreview() {
    final draft = _buildDraftOrder(
      orderNumber: _editingOrder?.orderNumber ?? 'DRAFT',
    );
    showSheetOrderPreviewDialog(
      context,
      order: draft.copyWith(
        workshopName:
            draft.workshopName.isEmpty ? '-' : draft.workshopName,
      ),
      minRows: _defaultRowCount,
    );
  }

  Future<void> _saveOrder() async {
    final validForm = _formKey.currentState?.validate() ?? false;
    if (!validForm) return;

    final items = _collectValidItems();
    if (items.isEmpty) {
      _showSnackBar(
        'Pilih minimal 1 produk dengan jumlah (Jumlah) lebih dari 0.',
        isError: true,
      );
      return;
    }

    final draft = _buildDraftOrder();
    setState(() => _isSaving = true);

    try {
      final isUpdating = _editingOrder != null;
      final saved = isUpdating
          ? await _repository.updateOrder(draft)
          : await _repository.createOrder(draft);

      if (!mounted) return;
      setState(() {
        if (isUpdating) {
          _orders = [
            for (final o in _orders)
              if (o.id == saved.id) saved else o,
          ];
        } else {
          _orders = [saved, ..._orders];
        }
        _isSaving = false;
      });

      _resetForm();
      _showSnackBar(
        isUpdating
            ? 'Sheet Order ${saved.orderNumber} berhasil diperbarui.'
            : 'Sheet Order ${saved.orderNumber} tersimpan ke Supabase.',
      );

      await showSheetOrderPreviewDialog(context, order: saved);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showSnackBar(
        'Gagal menyimpan Sheet Order: ${_formatError(error)}',
        isError: true,
      );
    }
  }

  Future<void> _copySummary(SheetOrder order) async {
    await Clipboard.setData(ClipboardData(text: order.buildSummaryText()));
    _showSnackBar('Ringkasan ${order.orderNumber} disalin ke clipboard.');
  }

  Future<void> _confirmDeleteOrder(SheetOrder order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Sheet Order?'),
        content: Text(
          'Order ${order.orderNumber} untuk "${order.workshopName}" akan dihapus dari Supabase.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFC62828),
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isSaving = true);
    try {
      await _repository.deleteOrder(order.id);
      if (!mounted) return;
      setState(() {
        _orders = _orders.where((o) => o.id != order.id).toList();
        if (_editingOrder?.id == order.id) {
          _editingOrder = null;
        }
        _isSaving = false;
      });
      _showSnackBar('Order ${order.orderNumber} dihapus.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showSnackBar('Gagal menghapus order: ${_formatError(error)}', isError: true);
    }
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
    return Scaffold(
      appBar: AppBar(
        backgroundColor: _darkAppBar,
        foregroundColor: Colors.white,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sheet Order',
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
            tooltip: 'Muat Ulang Riwayat Order',
            onPressed: _isSaving ? null : () => _loadOrders(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: const Color(0xFFEF5350),
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: [
            const Tab(
              icon: Icon(Icons.edit_document, size: 18),
              text: 'Buat Order',
            ),
            Tab(
              icon: const Icon(Icons.history_rounded, size: 18),
              text: 'Riwayat (${_orders.length})',
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_isSaving) const LinearProgressIndicator(minHeight: 3),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildOrderFormTab(),
                _buildHistoryTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrderFormTab() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 740;
        final horizontalPad = isWide ? 24.0 : 12.0;

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(horizontalPad, 14, horizontalPad, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 940),
              child: Form(
                key: _formKey,
                child: Container(
                  padding: EdgeInsets.all(isWide ? 24 : 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.03),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_editingOrder != null) _buildEditingBanner(),
                      // Logo & judul sesuai gambar
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          const CastelubeLogo(scale: 0.95),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFFCBD5E1)),
                            ),
                            child: Text(
                              '$_filledItemCount item • $_totalQty pcs',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _navy,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'SHEET ORDER',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: _navy,
                          letterSpacing: 0.4,
                        ),
                      ),
                      const SizedBox(height: 12),
                      isWide ? _buildWideHeaderTable() : _buildMobileHeaderFields(),
                      const SizedBox(height: 18),
                      isWide ? _buildWideItemsTable() : _buildMobileItemsList(),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _addRow,
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('Tambah Baris'),
                            ),
                            Text(
                              'Total: ${formatRupiah(_grandTotal)}',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: _navy,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      _buildTermsBox(),
                      const SizedBox(height: 18),
                      _buildSignaturesSection(isWide),
                      const SizedBox(height: 20),
                      _buildFormActions(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEditingBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFFCC80)),
      ),
      child: Row(
        children: [
          const Icon(Icons.edit_note_rounded, color: Color(0xFFEF6C00)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Mengedit Order ${_editingOrder!.orderNumber} (${_editingOrder!.workshopName})',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFFE65100),
              ),
            ),
          ),
          TextButton(
            onPressed: () => _resetForm(clearEditing: true),
            child: const Text('Batal Edit'),
          ),
        ],
      ),
    );
  }

  void _onCategoryChanged(ProductCategory? newCategory) {
    final hasFilled = _rows.any((r) => r.hasProduct);
    setState(() => _selectedProductCategory = newCategory);
    if (hasFilled) {
      _showSnackBar(
        newCategory == null
            ? 'Filter jenis produk diubah ke Semua Jenis. Pilihan baru menampilkan semua produk.'
            : 'Filter jenis produk diubah ke ${newCategory.label}. Pilihan produk berikutnya hanya menampilkan ${newCategory.label}.',
      );
    }
  }

  Widget _buildProductCategoryDropdown({required bool isBorderless}) {
    final items = <DropdownMenuItem<ProductCategory?>>[
      const DropdownMenuItem<ProductCategory?>(
        value: null,
        child: Text('Semua Jenis Produk'),
      ),
      for (final cat in ProductCategory.values)
        DropdownMenuItem<ProductCategory?>(
          value: cat,
          child: Text(cat.label),
        ),
    ];

    if (isBorderless) {
      return DropdownButtonFormField<ProductCategory?>(
        value: _selectedProductCategory,
        isExpanded: true,
        decoration: const InputDecoration(
          border: InputBorder.none,
          isDense: true,
          contentPadding: EdgeInsets.symmetric(vertical: 8),
        ),
        items: items,
        onChanged: _onCategoryChanged,
      );
    }

    return DropdownButtonFormField<ProductCategory?>(
      value: _selectedProductCategory,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Jenis Produk',
        border: OutlineInputBorder(),
        isDense: true,
        prefixIcon: Icon(Icons.category_outlined, size: 20),
      ),
      items: items,
      onChanged: _onCategoryChanged,
    );
  }

  Widget _buildWhatsAppActionButton() {
    final valid = normalizePhoneForWhatsApp(_phoneController.text) != null;
    return IconButton(
      tooltip: valid
          ? 'Chat WhatsApp ke nomor ini'
          : 'Masukkan nomor telepon untuk membuka WhatsApp',
      visualDensity: VisualDensity.compact,
      onPressed: valid ? () => openWhatsAppChat(context, _phoneController.text) : null,
      icon: Icon(
        Icons.chat_rounded,
        size: 19,
        color: valid ? const Color(0xFF128C7E) : Colors.grey.shade400,
      ),
    );
  }

  Widget _buildWideHeaderTable() {
    const borderColor = Color(0xFFBDC5CE);
    const labelBg = Color(0xFFF1F4F8);

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Column(
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _tableLabelCell('Nama Bengkel :', width: 138, bg: labelBg),
                Expanded(
                  flex: 3,
                  child: _tableInputCell(
                    TextFormField(
                      controller: _workshopController,
                      decoration: _borderlessInputDecoration('Contoh: Berlian Motor'),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                    ),
                  ),
                ),
                _tableLabelCell('Tanggal Order :', width: 130, bg: labelBg),
                Expanded(
                  flex: 2,
                  child: InkWell(
                    onTap: _pickOrderDate,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 11,
                      ),
                      alignment: Alignment.centerLeft,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              formatTanggalIndonesia(_orderDate),
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.calendar_today_rounded,
                            size: 16,
                            color: _navy,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: borderColor),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _tableLabelCell('Nama Pemilik :', width: 138, bg: labelBg),
                Expanded(
                  flex: 3,
                  child: _tableInputCell(
                    TextFormField(
                      controller: _ownerNameController,
                      onChanged: (_) => setState(() {}),
                      decoration: _borderlessInputDecoration('Contoh: Budi Santoso'),
                    ),
                  ),
                ),
                _tableLabelCell('No. Tlp :', width: 130, bg: labelBg),
                Expanded(
                  flex: 2,
                  child: _tableInputCell(
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            onChanged: (_) => setState(() {}),
                            decoration: _borderlessInputDecoration('+62 858-9221-1961'),
                          ),
                        ),
                        _buildWhatsAppActionButton(),
                      ],
                    ),
                    hasRightBorder: false,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: borderColor),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _tableLabelCell('Jenis Produk :', width: 138, bg: labelBg),
                Expanded(
                  child: _tableInputCell(
                    _buildProductCategoryDropdown(isBorderless: true),
                    hasRightBorder: false,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: borderColor),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _tableLabelCell('Alamat :', width: 138, bg: labelBg),
                Expanded(
                  child: _tableInputCell(
                    TextFormField(
                      controller: _addressController,
                      decoration: _borderlessInputDecoration('Contoh: Condet'),
                    ),
                    hasRightBorder: false,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: borderColor),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _tableLabelCell('Lokasi Maps :', width: 138, bg: labelBg),
                Expanded(
                  child: _buildLocationSelectorCell(isBorderless: true),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: borderColor),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _tableLabelCell('Catatan :', width: 138, bg: labelBg),
                Expanded(
                  child: _tableInputCell(
                    TextFormField(
                      controller: _notesController,
                      minLines: 1,
                      maxLines: 3,
                      decoration: _borderlessInputDecoration(
                        'Catatan tambahan (opsional)',
                      ),
                    ),
                    hasRightBorder: false,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tableLabelCell(
    String text, {
    required double width,
    required Color bg,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
      decoration: BoxDecoration(
        color: bg,
        border: const Border(
          right: BorderSide(color: Color(0xFFBDC5CE)),
        ),
      ),
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: _navy,
          decoration: TextDecoration.underline,
        ),
      ),
    );
  }

  Widget _tableInputCell(Widget child, {bool hasRightBorder = true}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        border: hasRightBorder
            ? const Border(right: BorderSide(color: Color(0xFFBDC5CE)))
            : null,
      ),
      alignment: Alignment.centerLeft,
      child: child,
    );
  }

  InputDecoration _borderlessInputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
      border: InputBorder.none,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(vertical: 9),
    );
  }

  Widget _buildLocationSelectorCell({required bool isBorderless}) {
    final hasPin = _latitude != null && _longitude != null;
    final coordsText = hasPin
        ? '${_latitude!.toStringAsFixed(6)}, ${_longitude!.toStringAsFixed(6)}'
        : null;

    final content = Row(
      children: [
        Icon(
          hasPin ? Icons.location_pin : Icons.map_outlined,
          size: 19,
          color: hasPin ? const Color(0xFFB71C1C) : _navy,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: hasPin
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (_locationLabel != null && _locationLabel!.isNotEmpty)
                          ? _locationLabel!
                          : coordsText!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF111827),
                      ),
                    ),
                    Text(
                      'Koordinat: $coordsText',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                )
              : Text(
                  'Belum dipilih — ketuk untuk pilih titik di OpenStreetMap',
                  style: TextStyle(fontSize: 12.5, color: Colors.grey.shade500),
                ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            foregroundColor: _navy,
            side: const BorderSide(color: _navy),
          ),
          onPressed: _pickLocationOnMap,
          icon: const Icon(Icons.my_location_rounded, size: 15),
          label: Text(hasPin ? 'Ubah' : 'Pilih Maps', style: const TextStyle(fontSize: 12)),
        ),
        if (hasPin)
          IconButton(
            tooltip: 'Hapus titik lokasi',
            visualDensity: VisualDensity.compact,
            onPressed: _clearLocation,
            icon: const Icon(Icons.close_rounded, size: 18, color: Color(0xFFC62828)),
          ),
      ],
    );

    if (isBorderless) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: content,
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hasPin ? Icons.location_pin : Icons.map_outlined,
                size: 19,
                color: hasPin ? const Color(0xFFB71C1C) : _navy,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hasPin
                      ? ((_locationLabel != null && _locationLabel!.isNotEmpty)
                          ? _locationLabel!
                          : coordsText!)
                      : 'Lokasi Maps belum dipilih',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: hasPin ? FontWeight.w600 : FontWeight.w400,
                    color: hasPin ? const Color(0xFF111827) : Colors.grey.shade600,
                  ),
                ),
              ),
              if (hasPin)
                IconButton(
                  tooltip: 'Hapus titik lokasi',
                  visualDensity: VisualDensity.compact,
                  onPressed: _clearLocation,
                  icon: const Icon(Icons.close_rounded, size: 18, color: Color(0xFFC62828)),
                ),
            ],
          ),
          if (hasPin) ...[
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.only(left: 27),
              child: Text(
                'Koordinat: $coordsText',
                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
              ),
            ),
          ],
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              foregroundColor: _navy,
              side: const BorderSide(color: _navy),
            ),
            onPressed: _pickLocationOnMap,
            icon: const Icon(Icons.my_location_rounded, size: 15),
            label: Text(
              hasPin ? 'Ubah Titik di Maps' : 'Pilih di Maps (OpenStreetMap)',
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileHeaderFields() {
    return Column(
      children: [
        TextFormField(
          controller: _workshopController,
          decoration: const InputDecoration(
            labelText: 'Nama Bengkel *',
            hintText: 'Contoh: Berlian Motor',
            border: OutlineInputBorder(),
            isDense: true,
            prefixIcon: Icon(Icons.store_rounded, size: 20),
          ),
          validator: (v) =>
              (v == null || v.trim().isEmpty) ? 'Nama bengkel wajib diisi' : null,
        ),
        const SizedBox(height: 10),
        TextFormField(
          controller: _ownerNameController,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Nama Pemilik',
            hintText: 'Contoh: Budi Santoso',
            border: OutlineInputBorder(),
            isDense: true,
            prefixIcon: Icon(Icons.person_outline_rounded, size: 20),
          ),
        ),
        const SizedBox(height: 10),
        _buildProductCategoryDropdown(isBorderless: false),
        const SizedBox(height: 10),
        InkWell(
          onTap: _pickOrderDate,
          borderRadius: BorderRadius.circular(8),
          child: InputDecorator(
            decoration: const InputDecoration(
              labelText: 'Tanggal Order',
              border: OutlineInputBorder(),
              isDense: true,
              prefixIcon: Icon(Icons.calendar_today_rounded, size: 18),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    formatTanggalIndonesia(_orderDate),
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
                const Icon(Icons.arrow_drop_down_rounded),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        TextFormField(
          controller: _addressController,
          decoration: const InputDecoration(
            labelText: 'Alamat',
            hintText: 'Contoh: Condet',
            border: OutlineInputBorder(),
            isDense: true,
            prefixIcon: Icon(Icons.location_on_outlined, size: 20),
          ),
        ),
        const SizedBox(height: 10),
        _buildLocationSelectorCell(isBorderless: false),
        const SizedBox(height: 10),
        TextFormField(
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'No. Tlp',
            hintText: '+62 858-9221-1961',
            border: const OutlineInputBorder(),
            isDense: true,
            prefixIcon: const Icon(Icons.phone_outlined, size: 20),
            suffixIcon: _buildWhatsAppActionButton(),
          ),
        ),
        if (normalizePhoneForWhatsApp(_phoneController.text) != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: const Color(0xFF128C7E),
              ),
              onPressed: () => openWhatsAppChat(context, _phoneController.text),
              icon: const Icon(Icons.chat_rounded, size: 16),
              label: const Text('Chat via WhatsApp'),
            ),
          ),
        const SizedBox(height: 10),
        TextFormField(
          controller: _notesController,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Catatan',
            hintText: 'Catatan tambahan (opsional)',
            border: OutlineInputBorder(),
            isDense: true,
            prefixIcon: Icon(Icons.notes_rounded, size: 20),
          ),
        ),
      ],
    );
  }

  Widget _buildWideItemsTable() {
    const borderColor = Color(0xFFD1D5DB);

    return Table(
      border: TableBorder.all(color: borderColor, width: 0.9),
      columnWidths: const {
        0: FixedColumnWidth(46),
        1: FlexColumnWidth(3.4),
        2: FixedColumnWidth(96),
        3: FixedColumnWidth(156),
        4: FixedColumnWidth(142),
        5: FixedColumnWidth(44),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        const TableRow(
          decoration: BoxDecoration(color: _navy),
          children: [
            _OrderHeaderCell('No', align: TextAlign.center),
            _OrderHeaderCell('Nama Produk', align: TextAlign.center),
            _OrderHeaderCell('Jumlah', align: TextAlign.center),
            _OrderHeaderCell('Harga Satuan', align: TextAlign.center),
            _OrderHeaderCell('Total', align: TextAlign.center),
            _OrderHeaderCell(''),
          ],
        ),
        for (var i = 0; i < _rows.length; i++) _buildWideItemRow(i),
        // Baris footer TOTAL :
        TableRow(
          decoration: const BoxDecoration(color: Color(0xFFEAECEF)),
          children: [
            const SizedBox(height: 44),
            const SizedBox(height: 44),
            const SizedBox(height: 44),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              child: Text(
                'TOTAL :',
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: _navy,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              child: Text(
                formatNumberId(_grandTotal),
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF111827),
                ),
              ),
            ),
            const SizedBox(height: 44),
          ],
        ),
      ],
    );
  }

  TableRow _buildWideItemRow(int index) {
    final row = _rows[index];
    final bg = index.isOdd ? const Color(0xFFFAFAFB) : Colors.white;

    return TableRow(
      decoration: BoxDecoration(color: bg),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(
            '${index + 1}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        InkWell(
          onTap: () => _openProductPicker(index),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    row.hasProduct ? row.productName : 'Pilih produk...',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          row.hasProduct ? FontWeight.w700 : FontWeight.w400,
                      color: row.hasProduct
                          ? const Color(0xFF111827)
                          : Colors.grey.shade500,
                    ),
                  ),
                ),
                Icon(
                  Icons.arrow_drop_down_rounded,
                  size: 20,
                  color: Colors.grey.shade600,
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: TextField(
            controller: row.qtyController,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: '0',
              hintStyle: TextStyle(color: Colors.grey.shade400),
              border: InputBorder.none,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
            ),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          child: TextField(
            controller: row.priceController,
            keyboardType: TextInputType.number,
            inputFormatters: const [ThousandsSeparatorInputFormatter()],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              prefixText: 'Rp ',
              prefixStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Color(0xFF111827),
              ),
              hintText: '0',
              hintStyle: TextStyle(color: Colors.grey.shade400),
              border: InputBorder.none,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
            ),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Text(
            row.lineTotal > 0 ? formatNumberId(row.lineTotal) : '',
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Color(0xFF111827),
            ),
          ),
        ),
        IconButton(
          tooltip: _rows.length > _defaultRowCount ? 'Hapus baris' : 'Kosongkan baris',
          onPressed: row.isCompletelyEmpty && _rows.length <= _defaultRowCount
              ? null
              : () => _removeOrClearRow(index),
          icon: Icon(
            _rows.length > _defaultRowCount
                ? Icons.delete_outline_rounded
                : Icons.close_rounded,
            size: 18,
            color: row.isCompletelyEmpty && _rows.length <= _defaultRowCount
                ? Colors.grey.shade300
                : Colors.grey.shade600,
          ),
        ),
      ],
    );
  }

  Widget _buildMobileItemsList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: const BoxDecoration(
            color: _navy,
            borderRadius: BorderRadius.vertical(top: Radius.circular(10)),
          ),
          child: const Row(
            children: [
              Icon(Icons.list_alt_rounded, color: Colors.white, size: 17),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Daftar Produk Order',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
        for (var i = 0; i < _rows.length; i++) _buildMobileItemCard(i),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFEAECEF),
            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(10)),
            border: Border.all(color: const Color(0xFFD1D5DB)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'TOTAL :',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: _navy,
                ),
              ),
              Text(
                formatRupiah(_grandTotal),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF111827),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMobileItemCard(int index) {
    final row = _rows[index];

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: index.isOdd ? const Color(0xFFFAFAFB) : Colors.white,
        border: const Border(
          left: BorderSide(color: Color(0xFFD1D5DB)),
          right: BorderSide(color: Color(0xFFD1D5DB)),
          bottom: BorderSide(color: Color(0xFFD1D5DB)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _navy.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${index + 1}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _navy,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  onTap: () => _openProductPicker(index),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            row.hasProduct ? row.productName : 'Pilih produk...',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: row.hasProduct
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: row.hasProduct
                                  ? const Color(0xFF111827)
                                  : Colors.grey.shade600,
                            ),
                          ),
                        ),
                        const Icon(Icons.arrow_drop_down_rounded, size: 20),
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: _rows.length > _defaultRowCount ? 'Hapus baris' : 'Kosongkan',
                onPressed: row.isCompletelyEmpty && _rows.length <= _defaultRowCount
                    ? null
                    : () => _removeOrClearRow(index),
                icon: Icon(
                  _rows.length > _defaultRowCount
                      ? Icons.delete_outline_rounded
                      : Icons.close_rounded,
                  size: 18,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              SizedBox(
                width: 82,
                child: TextField(
                  controller: row.qtyController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Jumlah',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: row.priceController,
                  keyboardType: TextInputType.number,
                  inputFormatters: const [ThousandsSeparatorInputFormatter()],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Harga Satuan',
                    prefixText: 'Rp ',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 86,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Total',
                      style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                    ),
                    Text(
                      row.lineTotal > 0 ? formatNumberId(row.lineTotal) : '-',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF111827),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTermsBox() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            SheetOrderTerms.title,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: _navy,
              decoration: TextDecoration.underline,
            ),
          ),
          const SizedBox(height: 4),
          for (var i = 0; i < SheetOrderTerms.items.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                '${i + 1}. ${SheetOrderTerms.items[i]}',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF374151),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSignaturesSection(bool isWide) {
    final sellerPad = SignaturePadField(
      roleLabel: 'Tanda Tangan Penjual',
      signerName: 'Androfa',
      initialSignatureDataUrl: _sellerSignature,
      onChanged: (dataUrl) => _sellerSignature = dataUrl,
    );

    final ownerDisplayName = _ownerNameController.text.trim();
    final buyerPad = SignaturePadField(
      roleLabel: 'Tanda Tangan Pembeli',
      signerName: ownerDisplayName.isNotEmpty
          ? ownerDisplayName
          : '(Otomatis dari Nama Pemilik)',
      initialSignatureDataUrl: _buyerSignature,
      onChanged: (dataUrl) => _buyerSignature = dataUrl,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Tanda Tangan Digital :',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _navy,
            decoration: TextDecoration.underline,
          ),
        ),
        const SizedBox(height: 8),
        if (isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: sellerPad),
              const SizedBox(width: 14),
              Expanded(child: buyerPad),
            ],
          )
        else ...[
          sellerPad,
          const SizedBox(height: 12),
          buyerPad,
        ],
      ],
    );
  }

  Widget _buildFormActions() {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      alignment: WrapAlignment.end,
      children: [
        OutlinedButton.icon(
          onPressed: _isSaving ? null : () => _resetForm(clearEditing: true),
          icon: const Icon(Icons.restart_alt_rounded, size: 18),
          label: const Text('Reset Form'),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: _navy,
            side: const BorderSide(color: _navy),
          ),
          onPressed: _isSaving ? null : _openDraftPreview,
          icon: const Icon(Icons.visibility_outlined, size: 18),
          label: const Text('Pratinjau'),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFB71C1C),
            side: const BorderSide(color: Color(0xFFB71C1C)),
          ),
          onPressed: (_isSaving || _isExportingPdf) ? null : _exportDraftPdf,
          icon: _isExportingPdf
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.picture_as_pdf_rounded, size: 18),
          label: Text(_isExportingPdf ? 'Membuat PDF...' : 'Export PDF'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: _navy,
            foregroundColor: Colors.white,
          ),
          onPressed: _isSaving ? null : _saveOrder,
          icon: const Icon(Icons.save_rounded, size: 18),
          label: Text(
            _editingOrder != null ? 'Perbarui Order' : 'Simpan Order',
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryTab() {
    final filtered = _filteredOrders;

    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: TextField(
            controller: _historySearchController,
            onChanged: (value) => setState(() => _historyQuery = value),
            decoration: InputDecoration(
              hintText: 'Cari nama bengkel, no. order, alamat, atau produk...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _historyQuery.isNotEmpty
                  ? IconButton(
                      onPressed: () {
                        _historySearchController.clear();
                        setState(() => _historyQuery = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    )
                  : null,
              filled: true,
              fillColor: const Color(0xFFF3F4F6),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              isDense: true,
            ),
          ),
        ),
        Expanded(
          child: _buildHistoryContent(filtered),
        ),
      ],
    );
  }

  Widget _buildHistoryContent(List<SheetOrder> filtered) {
    if (_isLoadingHistory) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Memuat riwayat Sheet Order...'),
          ],
        ),
      );
    }

    if (_historyError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_rounded, size: 48, color: Colors.red.shade400),
              const SizedBox(height: 10),
              const Text(
                'Gagal memuat riwayat order',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                _historyError!,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () => _loadOrders(),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }

    if (filtered.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.receipt_long_outlined, size: 52, color: Colors.grey.shade400),
              const SizedBox(height: 12),
              Text(
                _historyQuery.isEmpty
                    ? 'Belum ada Sheet Order tersimpan'
                    : 'Order tidak ditemukan',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                _historyQuery.isEmpty
                    ? 'Buat order baru di tab "Buat Order" lalu simpan.'
                    : 'Coba kata kunci pencarian lain.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade600),
              ),
              if (_historyQuery.isEmpty) ...[
                const SizedBox(height: 14),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: _navy),
                  onPressed: () => _tabController.animateTo(0),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Buat Order Baru'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _loadOrders(showLoader: false),
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        itemCount: filtered.length,
        itemBuilder: (context, index) {
          final order = filtered[index];
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: Color(0xFFE5E7EB)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _navy.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    order.orderNumber,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: _navy,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                ),
                                Text(
                                  order.formattedOrderDate,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              order.workshopName,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF111827),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        order.formattedTotalRupiah,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFB71C1C),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      if (order.ownerName.isNotEmpty)
                        Text(
                          'Pemilik: ${order.ownerName}',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                        ),
                      if (order.address.isNotEmpty)
                        Text(
                          'Alamat: ${order.address}',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                        ),
                      if (order.phone.isNotEmpty)
                        InkWell(
                          onTap: () => openWhatsAppChat(context, order.phone),
                          borderRadius: BorderRadius.circular(4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.chat_rounded,
                                size: 13,
                                color: Color(0xFF128C7E),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                'Telp: ${order.phone}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF128C7E),
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ],
                          ),
                        ),
                      Text(
                        order.displayProductCategory,
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                      ),
                      if (order.hasLocation)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.location_pin,
                              size: 13,
                              color: Color(0xFFB71C1C),
                            ),
                            const SizedBox(width: 2),
                            Text(
                              order.formattedCoordinates!,
                              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
                            ),
                          ],
                        ),
                      Text(
                        '${order.items.length} item • ${order.totalQuantity} pcs',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _navy,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (normalizePhoneForWhatsApp(order.phone) != null)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            foregroundColor: const Color(0xFF128C7E),
                            side: const BorderSide(color: Color(0xFF128C7E)),
                          ),
                          onPressed: () => openWhatsAppChat(context, order.phone),
                          icon: const Icon(Icons.chat_rounded, size: 16),
                          label: const Text('WhatsApp'),
                        ),
                      if (order.hasLocation)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            foregroundColor: const Color(0xFF00695C),
                            side: const BorderSide(color: Color(0xFF00695C)),
                          ),
                          onPressed: () => _openOrderMapLink(order),
                          icon: const Icon(Icons.location_on_outlined, size: 16),
                          label: const Text('Cek Lokasi'),
                        ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () =>
                            showSheetOrderPreviewDialog(context, order: order),
                        icon: const Icon(Icons.visibility_outlined, size: 16),
                        label: const Text('Pratinjau'),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          foregroundColor: const Color(0xFFB71C1C),
                        ),
                        onPressed: _isExportingPdf ? null : () => _exportOrderPdf(order),
                        icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                        label: const Text('PDF'),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => _copySummary(order),
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('Salin'),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => _loadOrderForEdit(order),
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('Edit'),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          foregroundColor: const Color(0xFFC62828),
                        ),
                        onPressed: () => _confirmDeleteOrder(order),
                        icon: const Icon(Icons.delete_outline_rounded, size: 16),
                        label: const Text('Hapus'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _OrderHeaderCell extends StatelessWidget {
  const _OrderHeaderCell(this.text, {this.align = TextAlign.left});

  final String text;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
      child: Text(
        text,
        textAlign: align,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _ProductPickResult {
  const _ProductPickResult.product(this.product) : customName = null;
  const _ProductPickResult.custom(this.customName) : product = null;

  final Product? product;
  final String? customName;
}

class _ProductPickerSheet extends StatefulWidget {
  const _ProductPickerSheet({
    required this.products,
    required this.currentName,
    this.selectedCategory,
  });

  final List<Product> products;
  final String currentName;
  final ProductCategory? selectedCategory;

  @override
  State<_ProductPickerSheet> createState() => _ProductPickerSheetState();
}

class _ProductPickerSheetState extends State<_ProductPickerSheet> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Product> get _filtered {
    final active = widget.products.where((p) {
      if (!p.isActive) return false;
      if (widget.selectedCategory != null &&
          p.category != widget.selectedCategory) {
        return false;
      }
      return true;
    }).toList();
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return active;
    return active.where((p) {
      final hay = [
        p.name,
        p.series,
        p.type,
        p.viscosity,
        p.apiSpec ?? '',
        p.unitVolume,
        p.category.label,
      ].join(' ').toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final items = _filtered;

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.72,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Pilih Produk dari Master Data',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (widget.selectedCategory != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E3A5F).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        widget.selectedCategory!.label,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1E3A5F),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _searchController,
                autofocus: false,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Cari nama produk, SAE, atau ketik nama manual...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: const Color(0xFFF3F4F6),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  isDense: true,
                ),
              ),
            ),
            if (_query.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).pop(
                      _ProductPickResult.custom(_query.trim()),
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: Text('Gunakan nama manual: "${_query.trim()}"'),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        widget.selectedCategory != null
                            ? 'Tidak ada produk aktif di kategori ${widget.selectedCategory!.label}.'
                            : 'Tidak ada produk aktif yang cocok.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final product = items[index];
                        final isSelected = product.name == widget.currentName;
                        return ListTile(
                          leading: ProductImageAvatar(
                            product: product,
                            size: 40,
                            borderRadius: 8,
                          ),
                          title: Text(
                            product.name,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: isSelected
                                  ? const Color(0xFF1E3A5F)
                                  : const Color(0xFF111827),
                            ),
                          ),
                          subtitle: Text(
                            '${product.category.label} • ${product.series} • ${product.packing}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: Text(
                            product.formattedHargaNet,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFB71C1C),
                              fontSize: 13,
                            ),
                          ),
                          onTap: () => Navigator.of(context).pop(
                            _ProductPickResult.product(product),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
