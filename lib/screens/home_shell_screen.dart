import 'package:flutter/material.dart';

import '../models/product.dart';
import '../repositories/invoice_repository.dart';
import '../repositories/product_repository.dart';
import '../repositories/sheet_order_repository.dart';
import '../services/local_media_repository.dart';
import 'invoice_screen.dart';
import 'master_data_screen.dart';
import 'media_screen.dart';
import 'sheet_order_screen.dart';

/// Shell utama aplikasi dengan Bottom Navigation Bar yang memisahkan
/// menu **Master Produk**, **Sheet Order**, **Invoice**, dan **Media**.
class HomeShellScreen extends StatefulWidget {
  const HomeShellScreen({
    super.key,
    this.productRepository,
    this.orderRepository,
    this.invoiceRepository,
    this.mediaRepository,
    this.onLockApp,
  });

  final ProductRepository? productRepository;
  final SheetOrderRepository? orderRepository;
  final InvoiceRepository? invoiceRepository;
  final MediaRepository? mediaRepository;
  final VoidCallback? onLockApp;

  @override
  State<HomeShellScreen> createState() => _HomeShellScreenState();
}

class _HomeShellScreenState extends State<HomeShellScreen> {
  int _selectedIndex = 0;
  List<Product> _products = const [];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          MasterDataScreen(
            repository: widget.productRepository,
            onLockApp: widget.onLockApp,
            onProductsChanged: (items) {
              if (!mounted) return;
              setState(() => _products = items);
            },
          ),
          SheetOrderScreen(
            products: _products,
            repository: widget.orderRepository,
            onLockApp: widget.onLockApp,
          ),
          InvoiceScreen(
            products: _products,
            invoiceRepository: widget.invoiceRepository,
            orderRepository: widget.orderRepository,
            onLockApp: widget.onLockApp,
          ),
          MediaScreen(
            repository: widget.mediaRepository,
            onLockApp: widget.onLockApp,
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: Color(0xFFE5E7EB), width: 1),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          backgroundColor: Colors.white,
          indicatorColor: const Color(0xFFB71C1C).withOpacity(0.14),
          onDestinationSelected: (index) {
            setState(() => _selectedIndex = index);
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(
                Icons.inventory_2_rounded,
                color: Color(0xFFB71C1C),
              ),
              label: 'Master Produk',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(
                Icons.receipt_long_rounded,
                color: Color(0xFF1E3A5F),
              ),
              label: 'Sheet Order',
            ),
            NavigationDestination(
              icon: Icon(Icons.description_outlined),
              selectedIcon: Icon(
                Icons.description_rounded,
                color: Color(0xFFC62828),
              ),
              label: 'Invoice',
            ),
            NavigationDestination(
              icon: Icon(Icons.video_library_outlined),
              selectedIcon: Icon(
                Icons.video_library_rounded,
                color: Color(0xFF00695C),
              ),
              label: 'Media',
            ),
          ],
        ),
      ),
    );
  }
}
