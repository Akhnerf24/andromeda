import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/invoice.dart';
import '../models/product.dart';
import '../models/sheet_order.dart';
import '../repositories/invoice_repository.dart';
import '../repositories/sheet_order_repository.dart';
import '../utils/formatters.dart';
import '../utils/invoice_pdf.dart';
import '../utils/whatsapp_launcher.dart';
import '../widgets/invoice_preview_dialog.dart';
import '../widgets/signature_pad_field.dart';

class _InvoiceRowDraft {
  _InvoiceRowDraft({
    this.productId,
    String productName = '',
    String quantityText = '',
    this.unit = 'Botol',
    String unitPriceText = '',
  })  : nameController = TextEditingController(text: productName),
        qtyController = TextEditingController(text: quantityText),
        priceController = TextEditingController(text: unitPriceText);

  String? productId;
  final TextEditingController nameController;
  final TextEditingController qtyController;
  String unit;
  final TextEditingController priceController;

  int get quantity => int.tryParse(qtyController.text.trim()) ?? 0;
  int get unitPrice => parseIntDigits(priceController.text) ?? 0;
  int get lineTotal => (quantity > 0 && unitPrice > 0) ? quantity * unitPrice : 0;

  bool get hasProduct => nameController.text.trim().isNotEmpty;
  bool get isCompletelyEmpty =>
      !hasProduct &&
      qtyController.text.trim().isEmpty &&
      priceController.text.trim().isEmpty;

  void clear() {
    productId = null;
    nameController.clear();
    qtyController.clear();
    unit = 'Botol';
    priceController.clear();
  }

  void dispose() {
    nameController.dispose();
    qtyController.dispose();
    priceController.dispose();
  }
}

class InvoiceScreen extends StatefulWidget {
  const InvoiceScreen({
    super.key,
    required this.products,
    this.invoiceRepository,
    this.orderRepository,
    this.onLockApp,
  });

  final List<Product> products;
  final InvoiceRepository? invoiceRepository;
  final SheetOrderRepository? orderRepository;
  final VoidCallback? onLockApp;

  @override
  State<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends State<InvoiceScreen>
    with SingleTickerProviderStateMixin {
  static const int _defaultRowCount = 5;
  static const Color _darkAppBar = Color(0xFF1E242B);
  static const Color _accent = Color(0xFFB71C1C);

  late final TabController _tabController;
  late final InvoiceRepository _repository;
  late final SheetOrderRepository _orderRepository;

  final _formKey = GlobalKey<FormState>();
  final _invoiceNoController = TextEditingController();
  final _companyNameController =
      TextEditingController(text: InvoiceDefaults.companyName);
  final _companyAddressController =
      TextEditingController(text: InvoiceDefaults.companyAddress);
  final _customerNameController = TextEditingController();
  final _customerAddressController = TextEditingController();
  final _customerPhoneController = TextEditingController();
  final _customerBankAccountController = TextEditingController();
  final _notesController = TextEditingController(text: 'Cash');
  final _cityController = TextEditingController(text: InvoiceDefaults.city);
  final _marketingNameController =
      TextEditingController(text: InvoiceDefaults.marketingLabel);
  final _customerSignerController =
      TextEditingController(text: InvoiceDefaults.customerLabel);
  final _historySearchController = TextEditingController();

  DateTime _shipDate = DateTime.now();
  DateTime? _dueDate;
  InvoiceStatus _paymentStatus = InvoiceStatus.unpaid;
  DateTime? _paidAt;
  String? _linkedSheetOrderId;
  String? _linkedSheetOrderNumber;
  String? _marketingSignature;
  String? _customerSignature;
  Invoice? _editingInvoice;
  List<_InvoiceRowDraft> _rows = [];

  List<Invoice> _invoices = [];
  bool _isLoadingHistory = true;
  bool _isSaving = false;
  bool _isExportingPdf = false;
  String? _historyError;
  String _historyQuery = '';
  String _statusFilter = 'all';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _repository = widget.invoiceRepository ?? SupabaseInvoiceRepository();
    _orderRepository = widget.orderRepository ?? SupabaseSheetOrderRepository();
    _rows = List.generate(_defaultRowCount, (_) => _InvoiceRowDraft());
    _invoiceNoController.text = Invoice.generateInvoiceNumber(date: _shipDate);
    _loadInvoices();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _invoiceNoController.dispose();
    _companyNameController.dispose();
    _companyAddressController.dispose();
    _customerNameController.dispose();
    _customerAddressController.dispose();
    _customerPhoneController.dispose();
    _customerBankAccountController.dispose();
    _notesController.dispose();
    _cityController.dispose();
    _marketingNameController.dispose();
    _customerSignerController.dispose();
    _historySearchController.dispose();
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  bool get _isCash => _dueDate == null;
  int get _subtotal => _rows.fold(0, (sum, row) => sum + row.lineTotal);
  int get _totalItems =>
      _rows.fold(0, (sum, row) => sum + (row.hasProduct ? row.quantity : 0));
  InvoiceDiscount get _discount => Invoice.calculateDiscount(
        subtotalAmount: _subtotal,
        isCash: _isCash,
      );
  int get _grandTotal => _subtotal - _discount.amount;

  bool _matchesStatusFilter(Invoice inv, String filter) {
    switch (filter) {
      case 'unpaid':
        return inv.paymentStatus == InvoiceStatus.unpaid && !inv.isOverdue;
      case 'overdue':
        return inv.isOverdue;
      case 'partial':
        return inv.paymentStatus == InvoiceStatus.partial && !inv.isOverdue;
      case 'paid':
        return inv.paymentStatus == InvoiceStatus.paid;
      case 'cancelled':
        return inv.paymentStatus == InvoiceStatus.cancelled;
      default:
        return true;
    }
  }

  int _countForStatusFilter(String filter) {
    if (filter == 'all') return _invoices.length;
    return _invoices.where((inv) => _matchesStatusFilter(inv, filter)).length;
  }

  List<Invoice> get _filteredInvoices {
    final q = _historyQuery.trim().toLowerCase();
    return _invoices.where((inv) {
      if (!_matchesStatusFilter(inv, _statusFilter)) return false;
      if (q.isEmpty) return true;
      final hay = [
        inv.invoiceNumber,
        inv.sheetOrderNumber ?? '',
        inv.customerName,
        inv.customerAddress,
        inv.customerPhone,
        inv.customerBankAccount,
        inv.notes,
        inv.displayStatusLabel,
        inv.paymentStatus.label,
        ...inv.items.map((e) => e.productName),
      ].join(' ').toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  String _formatError(Object error) {
    if (error is PostgrestException) {
      if (error.code == '23505') {
        return 'Nomor Invoice sudah digunakan. Silakan ubah nomor invoice.';
      }
      return error.message;
    }
    return error.toString();
  }

  Future<void> _loadInvoices({bool showLoader = true}) async {
    if (showLoader) {
      setState(() {
        _isLoadingHistory = true;
        _historyError = null;
      });
    } else {
      setState(() => _historyError = null);
    }

    try {
      final list = await _repository.fetchInvoices();
      if (!mounted) return;
      setState(() {
        _invoices = list;
        _isLoadingHistory = false;
        if (_editingInvoice == null && _linkedSheetOrderId == null) {
          _invoiceNoController.text = Invoice.nextInvoiceNumber(
            list.map((e) => e.invoiceNumber),
            date: _shipDate,
          );
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoadingHistory = false;
        _historyError = _formatError(error);
      });
    }
  }

  void _disposeRowsLater(List<_InvoiceRowDraft> oldRows) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final row in oldRows) {
        row.dispose();
      }
    });
  }

  void _resetForm({bool clearEditing = true}) {
    final oldRows = _rows;
    final today = DateTime.now();
    setState(() {
      if (clearEditing) _editingInvoice = null;
      _linkedSheetOrderId = null;
      _linkedSheetOrderNumber = null;
      _companyNameController.text = InvoiceDefaults.companyName;
      _companyAddressController.text = InvoiceDefaults.companyAddress;
      _invoiceNoController.text = Invoice.nextInvoiceNumber(
        _invoices.map((e) => e.invoiceNumber),
        date: today,
      );
      _customerNameController.clear();
      _customerAddressController.clear();
      _customerPhoneController.clear();
      _customerBankAccountController.clear();
      _shipDate = today;
      _dueDate = null;
      _paymentStatus = InvoiceStatus.unpaid;
      _paidAt = null;
      _notesController.text = 'Cash';
      _cityController.text = InvoiceDefaults.city;
      _marketingNameController.text = InvoiceDefaults.marketingLabel;
      _customerSignerController.text = InvoiceDefaults.customerLabel;
      _marketingSignature = null;
      _customerSignature = null;
      _rows = List.generate(_defaultRowCount, (_) => _InvoiceRowDraft());
    });
    _disposeRowsLater(oldRows);
  }

  void _applySheetOrder(SheetOrder order) {
    final oldRows = _rows;
    final newRows = order.items
        .map(
          (item) => _InvoiceRowDraft(
            productId: item.productId,
            productName: item.productName,
            quantityText: item.quantity.toString(),
            unit: 'Botol',
            unitPriceText: formatNumberId(item.unitPrice),
          ),
        )
        .toList();
    while (newRows.length < _defaultRowCount) {
      newRows.add(_InvoiceRowDraft());
    }

    final today = DateTime.now();
    setState(() {
      _editingInvoice = null;
      _linkedSheetOrderId = _isUuid(order.id) ? order.id : null;
      _linkedSheetOrderNumber = order.orderNumber;
      _companyNameController.text = InvoiceDefaults.companyName;
      _companyAddressController.text = InvoiceDefaults.companyAddress;
      _invoiceNoController.text = Invoice.nextInvoiceNumber(
        _invoices.map((e) => e.invoiceNumber),
        date: today,
      );
      _customerNameController.text = order.workshopName;
      _customerAddressController.text = order.address;
      _customerPhoneController.text = order.phone;
      _customerBankAccountController.clear();
      _shipDate = today;
      _dueDate = null;
      _paymentStatus = InvoiceStatus.unpaid;
      _paidAt = null;
      _notesController.text = Invoice.buildNotesFromDates(
        shipDate: today,
        dueDate: null,
      );
      _customerSignerController.text = order.ownerName.trim().isNotEmpty
          ? order.ownerName.trim()
          : InvoiceDefaults.customerLabel;
      _customerSignature = order.buyerSignature;
      _rows = newRows;
    });
    _disposeRowsLater(oldRows);
    _tabController.animateTo(0);
    _showSnackBar(
      'Data dari Sheet Order ${order.orderNumber} dimuat. Semua kolom tetap dapat diubah.',
    );
  }

  Future<void> _openSheetOrderPicker() async {
    List<SheetOrder> orders;
    try {
      orders = await _orderRepository.fetchOrders();
    } catch (error) {
      if (!mounted) return;
      _showSnackBar(
        'Gagal memuat daftar Sheet Order: ${_formatError(error)}',
        isError: true,
      );
      return;
    }

    if (!mounted) return;
    final selected = await showModalBottomSheet<SheetOrder>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _SheetOrderPickerSheet(orders: orders),
    );
    if (selected != null) {
      _applySheetOrder(selected);
    }
  }

  void _loadInvoiceForEdit(Invoice invoice) {
    final oldRows = _rows;
    final newRows = invoice.items
        .map(
          (item) => _InvoiceRowDraft(
            productId: item.productId,
            productName: item.productName,
            quantityText: item.quantity.toString(),
            unit: item.unit,
            unitPriceText: formatNumberId(item.unitPrice),
          ),
        )
        .toList();
    while (newRows.length < _defaultRowCount) {
      newRows.add(_InvoiceRowDraft());
    }

    setState(() {
      _editingInvoice = invoice;
      _linkedSheetOrderId = invoice.sheetOrderId;
      _linkedSheetOrderNumber = invoice.sheetOrderNumber;
      _invoiceNoController.text = invoice.invoiceNumber;
      _companyNameController.text = invoice.companyName;
      _companyAddressController.text = invoice.companyAddress;
      _customerNameController.text = invoice.customerName;
      _customerAddressController.text = invoice.customerAddress;
      _customerPhoneController.text = invoice.customerPhone;
      _customerBankAccountController.text = invoice.customerBankAccount;
      _shipDate = invoice.shipDate;
      _dueDate = invoice.dueDate;
      _paymentStatus = invoice.paymentStatus;
      _paidAt = invoice.paidAt;
      _notesController.text = invoice.notes;
      _cityController.text = invoice.city;
      _marketingNameController.text = invoice.marketingName;
      _customerSignerController.text = invoice.customerSignerName;
      _marketingSignature = invoice.marketingSignature;
      _customerSignature = invoice.customerSignature;
      _rows = newRows;
    });
    _disposeRowsLater(oldRows);
    _tabController.animateTo(0);
  }

  Future<void> _pickShipDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _shipDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      helpText: 'Pilih Tanggal Kirim',
    );
    if (picked == null) return;
    setState(() {
      _shipDate = picked;
      if (_dueDate != null && _dueDate!.isBefore(picked)) {
        _dueDate = picked;
      }
      _notesController.text = Invoice.buildNotesFromDates(
        shipDate: _shipDate,
        dueDate: _dueDate,
      );
    });
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? _shipDate,
      firstDate: _shipDate,
      lastDate: DateTime(2035),
      helpText: 'Pilih Tanggal Jatuh Tempo',
    );
    if (picked == null) return;
    setState(() {
      _dueDate = picked;
      _notesController.text = Invoice.buildNotesFromDates(
        shipDate: _shipDate,
        dueDate: _dueDate,
      );
    });
  }

  void _clearDueDate() {
    setState(() {
      _dueDate = null;
      _notesController.text = 'Cash';
    });
  }

  Future<void> _pickProductForRow(int index) async {
    final picked = await showModalBottomSheet<Product>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _InvoiceProductPickerSheet(products: widget.products),
    );
    if (picked == null) return;
    setState(() {
      final row = _rows[index];
      row.productId = _isUuid(picked.id) ? picked.id : null;
      row.nameController.text = picked.name;
      row.priceController.text =
          picked.hargaNet != null ? formatNumberId(picked.hargaNet!) : '0';
      row.unit = _defaultUnitFromProduct(picked);
    });
  }

  String _defaultUnitFromProduct(Product product) {
    final pack = product.packUnit.toLowerCase();
    if (pack.contains('drum')) return 'Drum';
    if (pack.contains('pail')) return 'Pail';
    if (pack.contains('galon')) return 'Galon';
    return 'Botol';
  }

  void _addRow() {
    setState(() => _rows.add(_InvoiceRowDraft()));
  }

  void _removeOrClearRow(int index) {
    if (_rows.length > _defaultRowCount) {
      late final _InvoiceRowDraft removed;
      setState(() => removed = _rows.removeAt(index));
      _disposeRowsLater([removed]);
    } else {
      setState(() => _rows[index].clear());
    }
  }

  bool _isUuid(String value) {
    return RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(value);
  }

  List<InvoiceItem> _collectValidItems() {
    final items = <InvoiceItem>[];
    var lineNo = 1;
    for (final row in _rows) {
      if (row.hasProduct && row.quantity > 0) {
        final unitPrice = row.unitPrice;
        items.add(
          InvoiceItem(
            productId: row.productId,
            lineNo: lineNo,
            productName: row.nameController.text.trim(),
            quantity: row.quantity,
            unit: row.unit,
            unitPrice: unitPrice,
            lineTotal: row.quantity * unitPrice,
          ),
        );
        lineNo++;
      }
    }
    return items;
  }

  Invoice _buildDraftInvoice() {
    final items = _collectValidItems();
    final subtotal = items.fold<int>(0, (sum, item) => sum + item.lineTotal);
    final discount = Invoice.calculateDiscount(
      subtotalAmount: subtotal,
      isCash: _isCash,
    );
    return Invoice(
      id: _editingInvoice?.id ?? '',
      invoiceNumber: _invoiceNoController.text.trim().isEmpty
          ? Invoice.nextInvoiceNumber(
              _invoices.map((e) => e.invoiceNumber),
              date: _shipDate,
            )
          : _invoiceNoController.text.trim(),
      sheetOrderId: _linkedSheetOrderId,
      sheetOrderNumber: _linkedSheetOrderNumber,
      companyName: _companyNameController.text.trim().isEmpty
          ? InvoiceDefaults.companyName
          : _companyNameController.text.trim(),
      companyAddress: _companyAddressController.text.trim(),
      customerName: _customerNameController.text.trim(),
      customerAddress: _customerAddressController.text.trim(),
      customerPhone: _customerPhoneController.text.trim(),
      customerBankAccount: _customerBankAccountController.text.trim(),
      shipDate: _shipDate,
      dueDate: _dueDate,
      paymentStatus: _paymentStatus,
      paidAt: _paymentStatus == InvoiceStatus.paid
          ? (_paidAt ?? DateTime.now())
          : null,
      notes: _notesController.text.trim().isEmpty
          ? (_isCash ? 'Cash' : '')
          : _notesController.text.trim(),
      city: _cityController.text.trim().isEmpty
          ? InvoiceDefaults.city
          : _cityController.text.trim(),
      marketingName: _marketingNameController.text.trim().isEmpty
          ? InvoiceDefaults.marketingLabel
          : _marketingNameController.text.trim(),
      customerSignerName: _customerSignerController.text.trim().isEmpty
          ? InvoiceDefaults.customerLabel
          : _customerSignerController.text.trim(),
      marketingSignature: _marketingSignature,
      customerSignature: _customerSignature,
      subtotalAmount: subtotal,
      discountPercent: discount.percent,
      discountAmount: discount.amount,
      grandTotal: subtotal - discount.amount,
      items: items,
    );
  }

  Future<void> _exportPdf(Invoice invoice) async {
    setState(() => _isExportingPdf = true);
    try {
      await downloadInvoicePdf(invoice, minRows: _defaultRowCount);
      if (!mounted) return;
      _showSnackBar(
        'PDF ${buildInvoicePdfFileName(invoice)} siap diunduh / dibagikan.',
      );
    } catch (error) {
      if (!mounted) return;
      _showSnackBar('Gagal export PDF Invoice: $error', isError: true);
    } finally {
      if (mounted) setState(() => _isExportingPdf = false);
    }
  }

  void _openDraftPreview() {
    final draft = _buildDraftInvoice();
    showInvoicePreviewDialog(
      context,
      invoice: draft.copyWith(
        customerName: draft.customerName.isEmpty ? '-' : draft.customerName,
      ),
      minRows: _defaultRowCount,
    );
  }

  Future<void> _saveInvoice() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final items = _collectValidItems();
    if (items.isEmpty) {
      _showSnackBar(
        'Tambahkan minimal 1 barang dengan jumlah lebih dari 0.',
        isError: true,
      );
      return;
    }

    final draft = _buildDraftInvoice();
    setState(() => _isSaving = true);
    try {
      final isUpdating = _editingInvoice != null;
      final saved = isUpdating
          ? await _repository.updateInvoice(draft)
          : await _repository.createInvoice(draft);
      if (!mounted) return;
      setState(() {
        if (isUpdating) {
          _invoices = [
            for (final inv in _invoices)
              if (inv.id == saved.id) saved else inv,
          ];
        } else {
          _invoices = [saved, ..._invoices];
        }
        _isSaving = false;
      });
      _resetForm();
      _showSnackBar(
        isUpdating
            ? 'Invoice ${saved.invoiceNumber} diperbarui.'
            : 'Invoice ${saved.invoiceNumber} tersimpan ke Supabase.',
      );
      await showInvoicePreviewDialog(context, invoice: saved);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showSnackBar(
        'Gagal menyimpan Invoice: ${_formatError(error)}',
        isError: true,
      );
    }
  }

  Future<void> _updateInvoiceStatus(
    Invoice invoice,
    InvoiceStatus newStatus,
  ) async {
    if (newStatus == invoice.paymentStatus) return;
    if (newStatus == InvoiceStatus.cancelled) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Batalkan Invoice?'),
          content: Text(
            'Status Invoice ${invoice.invoiceNumber} untuk "${invoice.customerName}" akan diubah menjadi Dibatalkan.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Tidak'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF616161),
              ),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Batalkan Invoice'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    setState(() => _isSaving = true);
    try {
      final updated = await _repository.updateInvoiceStatus(
        invoice.id,
        newStatus,
      );
      if (!mounted) return;
      setState(() {
        _invoices = [
          for (final inv in _invoices)
            if (inv.id == updated.id) updated else inv,
        ];
        if (_editingInvoice?.id == updated.id) {
          _editingInvoice = updated;
          _paymentStatus = updated.paymentStatus;
          _paidAt = updated.paidAt;
        }
        _isSaving = false;
      });
      _showSnackBar(
        'Status ${updated.invoiceNumber} diubah menjadi ${updated.displayStatusLabel}.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showSnackBar(
        'Gagal mengubah status Invoice: ${_formatError(error)}',
        isError: true,
      );
    }
  }

  Future<void> _confirmDeleteInvoice(Invoice invoice) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Invoice?'),
        content: Text(
          'Invoice ${invoice.invoiceNumber} untuk "${invoice.customerName}" akan dihapus dari Supabase.',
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
      await _repository.deleteInvoice(invoice.id);
      if (!mounted) return;
      setState(() {
        _invoices = _invoices.where((i) => i.id != invoice.id).toList();
        if (_editingInvoice?.id == invoice.id) _editingInvoice = null;
        _isSaving = false;
      });
      _showSnackBar('Invoice ${invoice.invoiceNumber} dihapus.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showSnackBar('Gagal menghapus invoice: ${_formatError(error)}', isError: true);
    }
  }

  Future<void> _copySummary(Invoice invoice) async {
    await Clipboard.setData(ClipboardData(text: invoice.buildSummaryText()));
    _showSnackBar('Ringkasan ${invoice.invoiceNumber} disalin ke clipboard.');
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
              'Sales Invoice',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            Text(
              '${InvoiceDefaults.companyName} • Supabase',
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
            tooltip: 'Muat Ulang Riwayat Invoice',
            onPressed: _isSaving ? null : () => _loadInvoices(),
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
              icon: Icon(Icons.description_outlined, size: 18),
              text: 'Buat Invoice',
            ),
            Tab(
              icon: const Icon(Icons.history_rounded, size: 18),
              text: 'Riwayat (${_invoices.length})',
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
                _buildFormTab(),
                _buildHistoryTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormTab() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 760;
        final hPad = isWide ? 20.0 : 10.0;

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 2 pilihan pembuatan: Invoice Baru atau Ambil dari ID Sheet Order
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF1E3A5F),
                          ),
                          onPressed: _isSaving ? null : () => _resetForm(),
                          icon: const Icon(Icons.note_add_outlined, size: 18),
                          label: const Text('Buat Invoice Baru'),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _accent,
                            side: const BorderSide(color: _accent),
                            backgroundColor: Colors.white,
                          ),
                          onPressed: _isSaving ? null : _openSheetOrderPicker,
                          icon: const Icon(Icons.receipt_long_rounded, size: 18),
                          label: const Text('Ambil dari Sheet Order'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (_editingInvoice != null) _buildEditingBanner(),
                    if (_linkedSheetOrderNumber != null &&
                        _editingInvoice == null)
                      _buildLinkedOrderBanner(),
                    // Kertas Invoice
                    Container(
                      padding: EdgeInsets.all(isWide ? 20 : 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFD1D5DB)),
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
                          // Logo Invoice kedua (terlampir)
                          Image.asset(
                            'assets/images/castelube_invoice_logo.png',
                            height: isWide ? 48 : 38,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Text(
                              'CASTELUBE High Performance Lubricant',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          isWide
                              ? _buildWideHeaderBox()
                              : _buildMobileHeaderFields(),
                          const SizedBox(height: 10),
                          _buildDiscountBanner(),
                          const SizedBox(height: 10),
                          _buildPaymentStatusSelector(),
                          const SizedBox(height: 12),
                          isWide
                              ? _buildWideItemsTable()
                              : _buildMobileItemsList(),
                          const SizedBox(height: 10),
                          Wrap(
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
                                'Jumlah >>>> $_totalItems Item',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          // Kota & tanggal kirim
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              SizedBox(
                                width: 120,
                                child: TextFormField(
                                  controller: _cityController,
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontStyle: FontStyle.italic,
                                  ),
                                  decoration: const InputDecoration(
                                    labelText: 'Kota',
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 7,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                ', ${formatTanggalIndonesia(_shipDate)}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontStyle: FontStyle.italic,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _buildSignaturesSection(isWide),
                          const SizedBox(height: 18),
                          _buildFormActions(),
                        ],
                      ),
                    ),
                  ],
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
      margin: const EdgeInsets.only(bottom: 10),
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
              'Mengedit Invoice ${_editingInvoice!.invoiceNumber}',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFFE65100),
              ),
            ),
          ),
          TextButton(
            onPressed: () => _resetForm(),
            child: const Text('Batal Edit'),
          ),
        ],
      ),
    );
  }

  Widget _buildLinkedOrderBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFE3F2FD),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF90CAF9)),
      ),
      child: Row(
        children: [
          const Icon(Icons.link_rounded, color: Color(0xFF1565C0), size: 19),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Diisi dari Sheet Order: $_linkedSheetOrderNumber (semua kolom tetap editable)',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF0D47A1),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Lepas tautan Sheet Order',
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() {
              _linkedSheetOrderId = null;
              _linkedSheetOrderNumber = null;
            }),
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _buildWideHeaderBox() {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Colors.black87, width: 1.4),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Kiri: PT, Alamat, Tanggal Kirim, Jatuh Tempo & No. Rekening
            Expanded(
              flex: 44,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: const BoxDecoration(
                  border: Border(
                    right: BorderSide(color: Colors.black54, width: 0.9),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextFormField(
                      controller: _companyNameController,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Nama PT',
                        isDense: true,
                        border: OutlineInputBorder(),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _companyAddressController,
                      maxLines: 2,
                      style: const TextStyle(fontSize: 12),
                      decoration: const InputDecoration(
                        labelText: 'Alamat PT',
                        isDense: true,
                        border: OutlineInputBorder(),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _datePickerRow(
                      label: 'Tanggal Kirim :',
                      value: formatTanggalIndonesia(_shipDate),
                      onTap: _pickShipDate,
                    ),
                    const SizedBox(height: 6),
                    _datePickerRow(
                      label: 'Tanggal Jatuh Tempo :',
                      value: _dueDate != null
                          ? formatTanggalIndonesia(_dueDate!)
                          : 'Kosong (Cash)',
                      isMuted: _dueDate == null,
                      onTap: _pickDueDate,
                      onClear: _dueDate != null ? _clearDueDate : null,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _customerBankAccountController,
                      style: const TextStyle(fontSize: 12),
                      decoration: const InputDecoration(
                        labelText: 'No. Rekening',
                        hintText: 'BCA 1234567890 a.n. Pemilik',
                        isDense: true,
                        border: OutlineInputBorder(),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Kanan: Invoice No, Pelanggan, Alamat, HP, Keterangan
            Expanded(
              flex: 56,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  children: [
                    _labeledField(
                      'Sales Invoice No',
                      TextFormField(
                        controller: _invoiceNoController,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                        decoration: _compactDeco('CL-AF-01.202612'),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _labeledField(
                      'Pelanggan *',
                      TextFormField(
                        controller: _customerNameController,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                        decoration: _compactDeco('BERLIAN MOTOR'),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _labeledField(
                      'Alamat',
                      TextFormField(
                        controller: _customerAddressController,
                        style: const TextStyle(fontSize: 12.5),
                        decoration: _compactDeco('Jl. Raya Condet No. 84'),
                      ),
                    ),
                    const SizedBox(height: 6),
                    _labeledField(
                      'HP',
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _customerPhoneController,
                              keyboardType: TextInputType.phone,
                              onChanged: (_) => setState(() {}),
                              style: const TextStyle(fontSize: 12.5),
                              decoration: _compactDeco('0858-9221-1961'),
                            ),
                          ),
                          _waButton(_customerPhoneController.text),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    _labeledField(
                      'Keterangan',
                      TextFormField(
                        controller: _notesController,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                        decoration: _compactDeco('Cash / Tempo 30 hari'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileHeaderFields() {
    return Column(
      children: [
        TextFormField(
          controller: _companyNameController,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
          decoration: const InputDecoration(
            labelText: 'Nama PT',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _companyAddressController,
          maxLines: 2,
          style: const TextStyle(fontSize: 12.5),
          decoration: const InputDecoration(
            labelText: 'Alamat PT',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _invoiceNoController,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          decoration: const InputDecoration(
            labelText: 'Sales Invoice No *',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          validator: (v) => (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _customerNameController,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          decoration: const InputDecoration(
            labelText: 'Pelanggan *',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          validator: (v) => (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _customerAddressController,
          decoration: const InputDecoration(
            labelText: 'Alamat Pelanggan',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _customerPhoneController,
          keyboardType: TextInputType.phone,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'HP',
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon: _waButton(_customerPhoneController.text),
          ),
        ),
        const SizedBox(height: 8),
        _datePickerRow(
          label: 'Tanggal Kirim :',
          value: formatTanggalIndonesia(_shipDate),
          onTap: _pickShipDate,
        ),
        const SizedBox(height: 6),
        _datePickerRow(
          label: 'Jatuh Tempo :',
          value: _dueDate != null
              ? formatTanggalIndonesia(_dueDate!)
              : 'Kosong (Cash)',
          isMuted: _dueDate == null,
          onTap: _pickDueDate,
          onClear: _dueDate != null ? _clearDueDate : null,
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _customerBankAccountController,
          decoration: const InputDecoration(
            labelText: 'No. Rekening',
            hintText: 'BCA 1234567890 a.n. Pemilik',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _notesController,
          decoration: const InputDecoration(
            labelText: 'Keterangan',
            hintText: 'Cash / Tempo 30 hari',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
      ],
    );
  }

  Widget _waButton(String phone) {
    final valid = normalizePhoneForWhatsApp(phone) != null;
    return IconButton(
      tooltip: valid ? 'Chat WhatsApp' : 'Isi nomor HP valid',
      visualDensity: VisualDensity.compact,
      onPressed: valid ? () => openWhatsAppChat(context, phone) : null,
      icon: Icon(
        Icons.chat_rounded,
        size: 19,
        color: valid ? const Color(0xFF128C7E) : Colors.grey.shade400,
      ),
    );
  }

  Widget _labeledField(String label, Widget field) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 112,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
        const Text(': ', style: TextStyle(fontSize: 12)),
        Expanded(child: field),
      ],
    );
  }

  InputDecoration _compactDeco(String hint) {
    return InputDecoration(
      hintText: hint,
      isDense: true,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
    );
  }

  Widget _datePickerRow({
    required String label,
    required String value,
    required VoidCallback onTap,
    VoidCallback? onClear,
    bool isMuted = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFCBD5E1)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.calendar_today_rounded,
              size: 15,
              color: Color(0xFF1E3A5F),
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                fontStyle: FontStyle.italic,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isMuted ? const Color(0xFF2E7D32) : const Color(0xFF111827),
                ),
              ),
            ),
            if (onClear != null)
              IconButton(
                tooltip: 'Kosongkan jatuh tempo (set Cash)',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: onClear,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 17,
                  color: Color(0xFFC62828),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDiscountBanner() {
    final discount = _discount;
    final hasDisc = discount.hasDiscount;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: hasDisc ? const Color(0xFFE8F5E9) : const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: hasDisc ? const Color(0xFFA5D6A7) : const Color(0xFFD1D5DB),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            hasDisc ? Icons.local_offer_rounded : Icons.info_outline_rounded,
            size: 17,
            color: hasDisc ? const Color(0xFF1B5E20) : const Color(0xFF4B5563),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_isCash ? 'Status: Cash' : 'Status: Tempo'} • ${discount.label}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: hasDisc
                        ? const Color(0xFF1B5E20)
                        : const Color(0xFF374151),
                  ),
                ),
                const SizedBox(height: 1),
                const Text(
                  'Skema diskon: ≥ Rp 1 jt = 1% (Cash) • Rp 8–16 jt = 2% (Cash +1% = 3%) • ≥ Rp 17 jt = 5% (Cash).',
                  style: TextStyle(fontSize: 10.8, color: Color(0xFF4B5563)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _statusFgColor(InvoiceStatus status, {required bool isOverdue}) {
    if (isOverdue) return const Color(0xFFC62828);
    switch (status) {
      case InvoiceStatus.paid:
        return const Color(0xFF2E7D32);
      case InvoiceStatus.partial:
        return const Color(0xFF1565C0);
      case InvoiceStatus.cancelled:
        return const Color(0xFF616161);
      case InvoiceStatus.unpaid:
        return const Color(0xFFE65100);
    }
  }

  Color _statusBgColor(InvoiceStatus status, {required bool isOverdue}) {
    if (isOverdue) return const Color(0xFFFFEBEE);
    switch (status) {
      case InvoiceStatus.paid:
        return const Color(0xFFE8F5E9);
      case InvoiceStatus.partial:
        return const Color(0xFFE3F2FD);
      case InvoiceStatus.cancelled:
        return const Color(0xFFEEEEEE);
      case InvoiceStatus.unpaid:
        return const Color(0xFFFFF8E1);
    }
  }

  Widget _buildPaymentStatusSelector() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final isDraftOverdue = _dueDate != null &&
        (_paymentStatus == InvoiceStatus.unpaid ||
            _paymentStatus == InvoiceStatus.partial) &&
        DateTime(_dueDate!.year, _dueDate!.month, _dueDate!.day).isBefore(today);
    final fg = _statusFgColor(_paymentStatus, isOverdue: isDraftOverdue);
    final bg = _statusBgColor(_paymentStatus, isOverdue: isDraftOverdue);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: fg.withOpacity(0.35)),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.payments_outlined, size: 18, color: fg),
              const SizedBox(width: 7),
              Text(
                'Status Invoice :',
                style: TextStyle(
                  fontSize: 12.2,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ],
          ),
          SizedBox(
            width: 190,
            child: DropdownButtonFormField<InvoiceStatus>(
              value: _paymentStatus,
              isExpanded: true,
              isDense: true,
              decoration: const InputDecoration(
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(),
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              ),
              items: InvoiceStatus.values
                  .map(
                    (s) => DropdownMenuItem<InvoiceStatus>(
                      value: s,
                      child: Text(
                        s.label,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (val) {
                if (val == null) return;
                setState(() {
                  _paymentStatus = val;
                  if (val == InvoiceStatus.paid) {
                    _paidAt ??= DateTime.now();
                  } else {
                    _paidAt = null;
                  }
                });
              },
            ),
          ),
          if (isDraftOverdue)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFC62828),
                borderRadius: BorderRadius.circular(5),
              ),
              child: const Text(
                'Otomatis: Jatuh Tempo',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            )
          else if (_paymentStatus == InvoiceStatus.paid && _paidAt != null)
            Text(
              'Tgl Lunas: ${formatTanggalIndonesia(_paidAt!)}',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildWideItemsTable() {
    return Column(
      children: [
        Table(
          border: TableBorder.all(color: Colors.black87, width: 0.9),
          columnWidths: const {
            0: FixedColumnWidth(40),
            1: FlexColumnWidth(3.2),
            2: FixedColumnWidth(76),
            3: FixedColumnWidth(104),
            4: FixedColumnWidth(134),
            5: FixedColumnWidth(122),
            6: FixedColumnWidth(42),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            const TableRow(
              decoration: BoxDecoration(color: Color(0xFFF3F4F6)),
              children: [
                _InvTh('No'),
                _InvTh('Nama Barang'),
                _InvTh('Jumlah'),
                _InvTh('Satuan'),
                _InvTh('Harga'),
                _InvTh('Total'),
                _InvTh(''),
              ],
            ),
            for (var i = 0; i < _rows.length; i++) _buildWideRow(i),
          ],
        ),
        _buildTotalsBlock(),
      ],
    );
  }

  TableRow _buildWideRow(int index) {
    final row = _rows[index];
    return TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            '${index + 1}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: row.nameController,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 12.5),
                  decoration: const InputDecoration(
                    hintText: 'Nama barang...',
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Pilih dari Master Produk',
                visualDensity: VisualDensity.compact,
                onPressed: () => _pickProductForRow(index),
                icon: const Icon(
                  Icons.inventory_2_outlined,
                  size: 17,
                  color: Color(0xFF1E3A5F),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: TextField(
            controller: row.qtyController,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            decoration: const InputDecoration(
              hintText: '0',
              border: InputBorder.none,
              isDense: true,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: row.unit,
              isExpanded: true,
              isDense: true,
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF111827),
              ),
              items: InvoiceDefaults.units
                  .map(
                    (u) => DropdownMenuItem<String>(
                      value: u,
                      child: Center(child: Text(u)),
                    ),
                  )
                  .toList(),
              onChanged: (val) {
                if (val != null) setState(() => row.unit = val);
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: TextField(
            controller: row.priceController,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.right,
            inputFormatters: const [ThousandsSeparatorInputFormatter()],
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            decoration: const InputDecoration(
              hintText: '0',
              border: InputBorder.none,
              isDense: true,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Text(
            row.lineTotal > 0 ? formatNumberId(row.lineTotal) : '',
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(
          tooltip: _rows.length > _defaultRowCount ? 'Hapus baris' : 'Kosongkan',
          onPressed: row.isCompletelyEmpty && _rows.length <= _defaultRowCount
              ? null
              : () => _removeOrClearRow(index),
          icon: Icon(
            _rows.length > _defaultRowCount
                ? Icons.delete_outline_rounded
                : Icons.close_rounded,
            size: 17,
          ),
        ),
      ],
    );
  }

  Widget _buildMobileItemsList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < _rows.length; i++) _buildMobileItemCard(i),
        const SizedBox(height: 8),
        _buildTotalsBlock(),
      ],
    );
  }

  Widget _buildMobileItemCard(int index) {
    final row = _rows[index];
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: index.isOdd ? const Color(0xFFFAFAFB) : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFD1D5DB)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 12,
                backgroundColor: const Color(0xFF1E3A5F).withOpacity(0.1),
                child: Text(
                  '${index + 1}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1E3A5F),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: row.nameController,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'Nama Barang',
                    isDense: true,
                    border: OutlineInputBorder(),
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Pilih dari Master Produk',
                onPressed: () => _pickProductForRow(index),
                icon: const Icon(
                  Icons.inventory_2_outlined,
                  size: 19,
                  color: Color(0xFF1E3A5F),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed:
                    row.isCompletelyEmpty && _rows.length <= _defaultRowCount
                        ? null
                        : () => _removeOrClearRow(index),
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              SizedBox(
                width: 68,
                child: TextField(
                  controller: row.qtyController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Jml',
                    border: OutlineInputBorder(),
                    isDense: true,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 96,
                child: DropdownButtonFormField<String>(
                  value: row.unit,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Satuan',
                    border: OutlineInputBorder(),
                    isDense: true,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                  ),
                  items: InvoiceDefaults.units
                      .map(
                        (u) => DropdownMenuItem<String>(
                          value: u,
                          child: Text(u, style: const TextStyle(fontSize: 12.5)),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => row.unit = val);
                  },
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: row.priceController,
                  keyboardType: TextInputType.number,
                  inputFormatters: const [ThousandsSeparatorInputFormatter()],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Harga',
                    border: OutlineInputBorder(),
                    isDense: true,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  ),
                ),
              ),
            ],
          ),
          if (row.lineTotal > 0) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'Subtotal: Rp ${formatNumberId(row.lineTotal)}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTotalsBlock() {
    final discount = _discount;
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        border: Border.all(color: Colors.black87, width: 1.0),
      ),
      child: Column(
        children: [
          _summaryRow('Total :', formatNumberId(_subtotal)),
          if (discount.hasDiscount)
            Container(
              color: const Color(0xFFE8F5E9),
              child: _summaryRow(
                'Diskon (${formatPercent(discount.percent)}) :',
                '-${formatNumberId(discount.amount)}',
                color: const Color(0xFF2E7D32),
              ),
            ),
          const Divider(height: 1, color: Colors.black87),
          _summaryRow(
            'Grand Total :',
            formatNumberId(_grandTotal),
            bold: true,
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(
    String label,
    String value, {
    bool bold = false,
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: bold ? 14 : 12.5,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: color ?? Colors.black87,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 15 : 13,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
              color: color ?? Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSignaturesSection(bool isWide) {
    final marketingPad = SignaturePadField(
      roleLabel: 'Hormat Kami,',
      signerName: _marketingNameController.text.trim().isEmpty
          ? 'Marketing'
          : _marketingNameController.text.trim(),
      initialSignatureDataUrl: _marketingSignature,
      onChanged: (d) => _marketingSignature = d,
      nameWidget: TextField(
        controller: _marketingNameController,
        textAlign: TextAlign.center,
        decoration: _compactDeco('Marketing'),
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
      ),
    );

    final customerPad = SignaturePadField(
      roleLabel: 'Customer',
      signerName: _customerSignerController.text.trim().isEmpty
          ? 'Customer'
          : _customerSignerController.text.trim(),
      initialSignatureDataUrl: _customerSignature,
      onChanged: (d) => _customerSignature = d,
      nameWidget: TextField(
        controller: _customerSignerController,
        textAlign: TextAlign.center,
        decoration: _compactDeco('Customer'),
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
      ),
    );

    if (isWide) {
      return Row(
        children: [
          Expanded(child: marketingPad),
          const SizedBox(width: 14),
          Expanded(child: customerPad),
        ],
      );
    }
    return Column(
      children: [
        marketingPad,
        const SizedBox(height: 10),
        customerPad,
      ],
    );
  }

  Widget _buildFormActions() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.end,
      children: [
        OutlinedButton.icon(
          onPressed: _isSaving ? null : () => _resetForm(),
          icon: const Icon(Icons.restart_alt_rounded, size: 18),
          label: const Text('Reset'),
        ),
        OutlinedButton.icon(
          onPressed: _isSaving ? null : _openDraftPreview,
          icon: const Icon(Icons.visibility_outlined, size: 18),
          label: const Text('Pratinjau'),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: _accent,
            side: const BorderSide(color: _accent),
          ),
          onPressed: (_isSaving || _isExportingPdf)
              ? null
              : () => _exportPdf(_buildDraftInvoice()),
          icon: _isExportingPdf
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.picture_as_pdf_rounded, size: 18),
          label: Text(_isExportingPdf ? 'Membuat PDF...' : 'Export PDF'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1E3A5F)),
          onPressed: _isSaving ? null : _saveInvoice,
          icon: const Icon(Icons.save_rounded, size: 18),
          label: Text(
            _editingInvoice != null ? 'Perbarui Invoice' : 'Simpan Invoice',
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryTab() {
    final filtered = _filteredInvoices;
    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _historySearchController,
                onChanged: (v) => setState(() => _historyQuery = v),
                decoration: InputDecoration(
                  hintText:
                      'Cari no. invoice, pelanggan, status, sheet order, atau barang...',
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
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final entry in const [
                      ('all', 'Semua'),
                      ('unpaid', 'Belum Lunas'),
                      ('overdue', 'Jatuh Tempo'),
                      ('partial', 'Sebagian'),
                      ('paid', 'Lunas'),
                      ('cancelled', 'Dibatalkan'),
                    ]) ...[
                      ChoiceChip(
                        label: Text(
                          '${entry.$2} (${_countForStatusFilter(entry.$1)})',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        selected: _statusFilter == entry.$1,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) =>
                            setState(() => _statusFilter = entry.$1),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _isLoadingHistory
              ? const Center(child: CircularProgressIndicator())
              : _historyError != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _historyError!,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: () => _loadInvoices(),
                              child: const Text('Coba Lagi'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : filtered.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.description_outlined,
                                  size: 52,
                                  color: Colors.grey.shade400,
                                ),
                                const SizedBox(height: 10),
                                const Text(
                                  'Belum ada Invoice tersimpan',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Buat invoice baru atau ambil data dari Sheet Order di tab "Buat Invoice".',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.grey.shade600),
                                ),
                              ],
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: () => _loadInvoices(showLoader: false),
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
                            itemCount: filtered.length,
                            itemBuilder: (context, index) =>
                                _buildHistoryCard(filtered[index]),
                          ),
                        ),
        ),
      ],
    );
  }

  Widget _buildHistoryCard(Invoice inv) {
    final statusFg =
        _statusFgColor(inv.paymentStatus, isOverdue: inv.isOverdue);
    final statusBg =
        _statusBgColor(inv.paymentStatus, isOverdue: inv.isOverdue);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFE5E7EB)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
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
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E3A5F).withOpacity(0.1),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              inv.invoiceNumber,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1E3A5F),
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: inv.isCash
                                  ? const Color(0xFFE8F5E9)
                                  : const Color(0xFFFFF8E1),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              inv.hasDiscount
                                  ? '${inv.isCash ? 'Cash' : 'Tempo'} • Diskon ${inv.formattedDiscountPercent}'
                                  : (inv.isCash ? 'Cash' : inv.notes),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: inv.isCash
                                    ? const Color(0xFF2E7D32)
                                    : const Color(0xFFE65100),
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: statusBg,
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                color: statusFg.withOpacity(0.45),
                              ),
                            ),
                            child: Text(
                              inv.displayStatusLabel,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: statusFg,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        inv.customerName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  inv.formattedGrandTotalRupiah,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: _accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Wrap(
              spacing: 10,
              runSpacing: 4,
              children: [
                Text(
                  'Kirim: ${inv.formattedShipDate}',
                  style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
                ),
                Text(
                  '${inv.totalQuantity} Item',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (inv.paymentStatus == InvoiceStatus.paid &&
                    inv.paidAt != null)
                  Text(
                    'Lunas: ${inv.formattedPaidAt}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF2E7D32),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (inv.sheetOrderNumber != null &&
                    inv.sheetOrderNumber!.isNotEmpty)
                  Text(
                    'Ref SO: ${inv.sheetOrderNumber}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF1565C0),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (inv.paymentStatus != InvoiceStatus.paid &&
                    inv.paymentStatus != InvoiceStatus.cancelled)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: const Color(0xFF2E7D32),
                    ),
                    onPressed: _isSaving
                        ? null
                        : () => _updateInvoiceStatus(inv, InvoiceStatus.paid),
                    icon: const Icon(Icons.check_circle_outline_rounded, size: 15),
                    label: const Text('Tandai Lunas'),
                  ),
                PopupMenuButton<InvoiceStatus>(
                  tooltip: 'Ubah Status Invoice',
                  enabled: !_isSaving,
                  onSelected: (status) => _updateInvoiceStatus(inv, status),
                  itemBuilder: (context) => [
                    for (final s in InvoiceStatus.values)
                      PopupMenuItem<InvoiceStatus>(
                        value: s,
                        child: Row(
                          children: [
                            Icon(
                              s == inv.paymentStatus
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_off_rounded,
                              size: 16,
                              color: _statusFgColor(s, isOverdue: false),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              s.label,
                              style: TextStyle(
                                fontWeight: s == inv.paymentStatus
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  child: AbsorbPointer(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: statusFg,
                        side: BorderSide(color: statusFg.withOpacity(0.6)),
                      ),
                      onPressed: () {},
                      icon: const Icon(Icons.flag_outlined, size: 15),
                      label: const Text('Status'),
                    ),
                  ),
                ),
                if (normalizePhoneForWhatsApp(inv.customerPhone) != null)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: const Color(0xFF128C7E),
                      side: const BorderSide(color: Color(0xFF128C7E)),
                    ),
                    onPressed: () => openWhatsAppChat(context, inv.customerPhone),
                    icon: const Icon(Icons.chat_rounded, size: 15),
                    label: const Text('WhatsApp'),
                  ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () =>
                      showInvoicePreviewDialog(context, invoice: inv),
                  icon: const Icon(Icons.visibility_outlined, size: 15),
                  label: const Text('Pratinjau'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: _accent,
                  ),
                  onPressed: _isExportingPdf ? null : () => _exportPdf(inv),
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 15),
                  label: const Text('PDF'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => _copySummary(inv),
                  icon: const Icon(Icons.copy_rounded, size: 15),
                  label: const Text('Salin'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => _loadInvoiceForEdit(inv),
                  icon: const Icon(Icons.edit_outlined, size: 15),
                  label: const Text('Edit'),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: const Color(0xFFC62828),
                  ),
                  onPressed: () => _confirmDeleteInvoice(inv),
                  icon: const Icon(Icons.delete_outline_rounded, size: 15),
                  label: const Text('Hapus'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InvTh extends StatelessWidget {
  const _InvTh(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _SheetOrderPickerSheet extends StatefulWidget {
  const _SheetOrderPickerSheet({required this.orders});

  final List<SheetOrder> orders;

  @override
  State<_SheetOrderPickerSheet> createState() => _SheetOrderPickerSheetState();
}

class _SheetOrderPickerSheetState extends State<_SheetOrderPickerSheet> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<SheetOrder> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.orders;
    return widget.orders.where((o) {
      final hay = [
        o.orderNumber,
        o.workshopName,
        o.ownerName,
        o.address,
        o.phone,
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
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Pilih Sheet Order sebagai Sumber Data',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Cari No. Order, nama bengkel, atau pemilik...',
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
            const SizedBox(height: 8),
            Expanded(
              child: items.isEmpty
                  ? const Center(
                      child: Text('Belum ada Sheet Order yang cocok.'),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final order = items[index];
                        return ListTile(
                          title: Text(
                            '${order.orderNumber} • ${order.workshopName}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${order.formattedOrderDate} • ${order.items.length} item (${order.totalQuantity} pcs)',
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: Text(
                            order.formattedTotalRupiah,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFB71C1C),
                              fontSize: 12.5,
                            ),
                          ),
                          onTap: () => Navigator.of(context).pop(order),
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

class _InvoiceProductPickerSheet extends StatefulWidget {
  const _InvoiceProductPickerSheet({required this.products});

  final List<Product> products;

  @override
  State<_InvoiceProductPickerSheet> createState() =>
      _InvoiceProductPickerSheetState();
}

class _InvoiceProductPickerSheetState extends State<_InvoiceProductPickerSheet> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Product> get _filtered {
    final active = widget.products.where((p) => p.isActive).toList();
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return active;
    return active.where((p) {
      final hay = [p.name, p.category.label, p.series, p.viscosity, p.packing]
          .join(' ')
          .toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final items = _filtered;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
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
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Pilih Barang dari Master Produk',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Cari nama produk, kategori, SAE...',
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
            const SizedBox(height: 8),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: items.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final p = items[index];
                  return ListTile(
                    title: Text(
                      p.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${p.category.label} • ${p.packing}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: Text(
                      p.formattedHargaNet,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFB71C1C),
                      ),
                    ),
                    onTap: () => Navigator.of(context).pop(p),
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
