import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/supabase_config.dart';
import 'repositories/invoice_repository.dart';
import 'repositories/product_repository.dart';
import 'repositories/sheet_order_repository.dart';
import 'screens/home_shell_screen.dart';
import 'services/local_media_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: SupabaseConfig.url,
    anonKey: SupabaseConfig.publishableKey,
  );

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({
    super.key,
    this.repository,
    this.orderRepository,
    this.invoiceRepository,
    this.mediaRepository,
  });

  final ProductRepository? repository;
  final SheetOrderRepository? orderRepository;
  final InvoiceRepository? invoiceRepository;
  final MediaRepository? mediaRepository;

  @override
  Widget build(BuildContext context) {
    final isInMemory = repository is InMemoryProductRepository;
    final effectiveOrderRepo = orderRepository ??
        (isInMemory ? InMemorySheetOrderRepository() : null);
    final effectiveInvoiceRepo = invoiceRepository ??
        (isInMemory ? InMemoryInvoiceRepository() : null);
    final effectiveMediaRepo = mediaRepository ??
        (isInMemory ? InMemoryMediaRepository() : null);

    return MaterialApp(
      title: 'CASTELUBE - ANDROFA',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFB71C1C),
        ),
        scaffoldBackgroundColor: const Color(0xFFF4F6F8),
        useMaterial3: true,
      ),
      home: HomeShellScreen(
        productRepository: repository,
        orderRepository: effectiveOrderRepo,
        invoiceRepository: effectiveInvoiceRepo,
        mediaRepository: effectiveMediaRepo,
      ),
    );
  }
}
