import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../digital_sales/screens/digital_sales_screen.dart';
import '../../products/models/product_model.dart';
import '../../products/repositories/product_repository.dart';
import '../../scanner/screens/barcode_scanner_screen.dart';
import '../../screens/product_form_screen.dart';
import '../providers/cart_provider.dart';
import '../widgets/checkout_bottom_sheet.dart';
import '../widgets/receipt_dialog.dart';

class PosScreen extends StatelessWidget {
  final VoidCallback? onCheckoutSuccess;
  final VoidCallback? onDigitalSaleSuccess;

  const PosScreen({
    super.key,
    this.onCheckoutSuccess,
    this.onDigitalSaleSuccess,
  });

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => CartProvider(),
      child: _PosBody(
        onCheckoutSuccess: onCheckoutSuccess,
        onDigitalSaleSuccess: onDigitalSaleSuccess,
      ),
    );
  }
}

class _PosBody extends StatefulWidget {
  final VoidCallback? onCheckoutSuccess;
  final VoidCallback? onDigitalSaleSuccess;

  const _PosBody({
    this.onCheckoutSuccess,
    this.onDigitalSaleSuccess,
  });

  @override
  State<_PosBody> createState() => _PosBodyState();
}

class _PosBodyState extends State<_PosBody> {
  final ProductRepository _productRepo = ProductRepository();
  final TextEditingController _searchController = TextEditingController();

  List<Product> _products = [];
  bool _isLoading = true;
  String? _errorMessage;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final items = await _productRepo.fetchActiveProducts();
      if (!mounted) return;
      context.read<CartProvider>().syncWithLatestProducts(items);
      setState(() {
        _products = items;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Gagal memuat katalog barang. Periksa koneksi internet.';
        _isLoading = false;
      });
    }
  }

  List<Product> get _filteredProducts {
    if (_searchQuery.isEmpty) return _products;
    final q = _searchQuery.toLowerCase();
    return _products.where((p) {
      final matchName = p.name.toLowerCase().contains(q);
      final matchBarcode = p.barcode?.toLowerCase().contains(q) ?? false;
      return matchName || matchBarcode;
    }).toList();
  }

  void _handleAddProduct(CartProvider cart, Product product,
      {bool isWholesale = false}) {
    if (product.stock <= 0) {
      _showToast('Stok "${product.name}" sedang habis.');
      return;
    }

    final unitLabel =
        isWholesale ? (product.wholesaleUnit ?? 'dus') : product.unit;
    final needed = isWholesale ? (product.wholesaleConversion ?? 1) : 1;
    final currentUsed = cart.totalBaseUnitsInCart(product.id);
    final remaining = product.stock - currentUsed;

    if (remaining < needed) {
      _showToast(
          'Stok "${product.name}" tidak cukup untuk menambah 1 $unitLabel (sisa $remaining ${product.unit}).');
      return;
    }

    final added = cart.addProduct(product, isWholesale: isWholesale);
    if (!added) {
      _showToast(
          'Maksimal stok "${product.name}" (${product.stock} ${product.unit}).');
    }
  }

  void _showToast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _openDigitalSales() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => DigitalSalesScreen(
          onSuccessfulSale: widget.onDigitalSaleSuccess,
        ),
      ),
    );
  }

  Future<void> _openBarcodeScanner(CartProvider cart) async {
    final scanned = await BarcodeScannerScreen.scan(
      context,
      title: 'SCAN BARCODE KASIR',
      subtitle:
          'Arahkan ke barcode kemasan barang untuk langsung dimasukkan ke keranjang kasir.',
    );

    if (scanned == null || !mounted) return;

    final found = _products.where((p) =>
        (p.barcode != null && p.barcode!.trim() == scanned.trim()) ||
        (p.wholesaleBarcode != null &&
            p.wholesaleBarcode!.trim() == scanned.trim()));

    if (found.isNotEmpty) {
      final product = found.first;
      final isWholesaleScan = product.wholesaleBarcode != null &&
          product.wholesaleBarcode!.trim() == scanned.trim();

      _handleAddProduct(cart, product, isWholesale: isWholesaleScan);
      final unitName =
          isWholesaleScan ? (product.wholesaleUnit ?? 'dus') : product.unit;
      _showToast('Produk ditambahkan: "${product.name}" (1 $unitName)');
    } else {
      // Barcode belum terdaftar di katalog
      final registerNow = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Barcode Belum Terdaftar'),
          content: Text(
            'Barcode "$scanned" belum terdaftar di katalog sembako. Daftarkan produk ini sekarang?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('BATAL'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('DAFTARKAN BARU'),
            ),
          ],
        ),
      );

      if (registerNow == true && mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ProductFormScreen(
              repository: _productRepo,
              initialBarcode: scanned,
            ),
          ),
        );
        await _loadCatalog();
      }
    }
  }

  Future<void> _openCheckout(CartProvider cart) async {
    if (cart.isEmpty) return;

    final receipt = await showModalBottomSheet<CheckoutReceipt>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      builder: (_) => CheckoutBottomSheet(cart: cart),
    );

    if (receipt == null || !mounted) return;

    // Segarkan katalog stok terbaru & beri tahu HomeShell
    await _loadCatalog();
    widget.onCheckoutSuccess?.call();

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ReceiptDialog(receipt: receipt),
    );
  }

  void _showCartDetailModal(CartProvider cart) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      builder: (ctx) {
        return ChangeNotifierProvider.value(
          value: cart,
          child: Consumer<CartProvider>(
            builder: (context, activeCart, _) {
              return Container(
                decoration: const BoxDecoration(
                  border: Border(
                    top: BorderSide(color: AppColors.ink, width: 2),
                  ),
                ),
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'KERANJANG BELANJA (${activeCart.totalQty} ITEM)',
                          style: AppTheme.sectionLabel,
                        ),
                        if (!activeCart.isEmpty)
                          TextButton(
                            onPressed: () {
                              activeCart.clearCart();
                              Navigator.of(ctx).pop();
                            },
                            child: const Text(
                              'KOSONGKAN',
                              style: TextStyle(
                                color: AppColors.signalRed,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const Divider(color: AppColors.ink),
                    if (activeCart.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'Keranjang kosong.',
                          textAlign: TextAlign.center,
                        ),
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 320),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: activeCart.items.length,
                          separatorBuilder: (_, __) =>
                              const Divider(color: AppColors.rule),
                          itemBuilder: (_, idx) {
                            final item = activeCart.items[idx];
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.product.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14,
                                          ),
                                        ),
                                        Text(
                                          '${AppFormatters.rupiah(item.unitPrice)} x ${item.qty} ${item.unitLabel}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: AppColors.inkSecondary,
                                            fontFeatures:
                                                AppTheme.tabularFigures,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    AppFormatters.rupiah(item.subtotal),
                                    style: AppTheme.numberMedium,
                                  ),
                                  const SizedBox(width: 10),
                                  _QtyStepper(
                                    qty: item.qty,
                                    canIncrement:
                                        (activeCart.totalBaseUnitsInCart(
                                                    item.product.id) +
                                                item.baseUnitsPerItem) <=
                                            item.product.stock,
                                    onDecrement: () =>
                                        activeCart.decrementItem(item.cartKey),
                                    onIncrement: () => _handleAddProduct(
                                        activeCart, item.product,
                                        isWholesale: item.isWholesale),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: activeCart.isEmpty
                          ? null
                          : () {
                              Navigator.of(ctx).pop();
                              _openCheckout(activeCart);
                            },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.signalRed,
                      ),
                      child: Text(
                        'LANJUT BAYAR • ${AppFormatters.rupiah(activeCart.totalAmount)}',
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final visible = _filteredProducts;

    return Scaffold(
      body: Column(
        children: [
          // 1. Bilah Pencarian Cepat Kasir
          Container(
            color: AppColors.surface,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    onChanged: (val) =>
                        setState(() => _searchQuery = val.trim()),
                    decoration: InputDecoration(
                      hintText: 'Ketik nama barang atau barcode...',
                      prefixIcon:
                          const Icon(Icons.search_sharp, color: AppColors.ink),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_sharp,
                                  color: AppColors.ink),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () => _openBarcodeScanner(cart),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.ink,
                      border: Border.all(color: AppColors.ink),
                    ),
                    child: const Icon(
                      Icons.qr_code_scanner_sharp,
                      color: AppColors.surface,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: _loadCatalog,
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.paper,
                      border: Border.all(color: AppColors.ink),
                    ),
                    child:
                        const Icon(Icons.refresh_sharp, color: AppColors.ink),
                  ),
                ),
              ],
            ),
          ),
          const Divider(color: AppColors.ink, thickness: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: OutlinedButton.icon(
              onPressed: _openDigitalSales,
              icon: const Icon(Icons.phone_android_sharp),
              label: const Align(
                alignment: Alignment.centerLeft,
                child: Text('PENJUALAN DIGITAL / JASA'),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.ink,
                side: const BorderSide(color: AppColors.ink),
                alignment: Alignment.centerLeft,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
            ),
          ),

          // 2. Daftar Katalog Barang
          Expanded(
            child: _buildCatalogList(cart, visible),
          ),

          // 3. Dock Keranjang & Tombol Bayar (Sticky Bottom)
          if (!cart.isEmpty)
            Container(
              decoration: const BoxDecoration(
                color: AppColors.ink,
                border: Border(
                  top: BorderSide(color: AppColors.ink, width: 1.5),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => _showCartDetailModal(cart),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                '${cart.totalQty} ITEM DI KERANJANG',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.2,
                                  color: AppColors.rule,
                                  fontFeatures: AppTheme.tabularFigures,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.keyboard_arrow_up_sharp,
                                size: 16,
                                color: AppColors.rule,
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            AppFormatters.rupiah(cart.totalAmount),
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: AppColors.surface,
                              fontFeatures: AppTheme.tabularFigures,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 148,
                    height: 48,
                    child: FilledButton(
                      onPressed: () => _openCheckout(cart),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.signalRed,
                        foregroundColor: AppColors.surface,
                      ),
                      child: const Text('BAYAR →'),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCatalogList(CartProvider cart, List<Product> visible) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.ink),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.signalRed),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: _loadCatalog,
                child: const Text('MUAT ULANG KATALOG'),
              ),
            ],
          ),
        ),
      );
    }

    if (visible.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _products.isEmpty
                ? 'Belum ada barang di inventaris.\nTambahkan produk lewat tab STOK terlebih dahulu.'
                : 'Barang "$_searchQuery" tidak ditemukan.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.inkSecondary,
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.ink,
      onRefresh: _loadCatalog,
      child: ListView.separated(
        itemCount: visible.length,
        separatorBuilder: (_, __) => const Divider(color: AppColors.rule),
        itemBuilder: (context, index) {
          final product = visible[index];
          final inCartQty = cart.quantityOf(product.id);
          final isOut = product.isOutOfStock;

          return InkWell(
            onTap: isOut ? null : () => _handleAddProduct(cart, product),
            child: Container(
              color: inCartQty > 0
                  ? AppColors.paper
                  : (isOut ? AppColors.signalRedTint : AppColors.surface),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.name,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color:
                                isOut ? AppColors.inkSecondary : AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Text(
                              '${AppFormatters.rupiah(product.sellPrice)} / ${product.unit}',
                              style: AppTheme.numberMedium.copyWith(
                                fontSize: 13,
                                color: isOut
                                    ? AppColors.inkSecondary
                                    : AppColors.ink,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                isOut
                                    ? 'STOK HABIS'
                                    : 'Sisa: ${product.stockDisplay}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: product.isLowStock
                                      ? AppColors.signalRed
                                      : AppColors.inkSecondary,
                                  fontFeatures: AppTheme.tabularFigures,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (product.hasWholesale) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Grosir: ${AppFormatters.rupiah(product.wholesalePrice!)} / ${product.wholesaleUnit} (isi ${product.wholesaleConversion})',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.emerald,
                              fontFeatures: AppTheme.tabularFigures,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (isOut)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.signalRed),
                      ),
                      child: const Text(
                        'HABIS',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.signalRed,
                        ),
                      ),
                    )
                  else if (product.hasWholesale)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: () => _handleAddProduct(cart, product,
                              isWholesale: false),
                          child: Container(
                            height: 38,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              border: Border.all(color: AppColors.ink),
                            ),
                            child: Text(
                              '+${product.unit.toUpperCase()}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => _handleAddProduct(cart, product,
                              isWholesale: true),
                          child: Container(
                            height: 38,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.ink,
                              border: Border.all(color: AppColors.ink),
                            ),
                            child: Text(
                              '+${product.wholesaleUnit!.toUpperCase()}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.surface,
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  else if (inCartQty == 0)
                    Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        border: Border.all(color: AppColors.ink),
                      ),
                      child: const Text(
                        '+ TAMBAH',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    )
                  else
                    _QtyStepper(
                      qty: inCartQty,
                      canIncrement:
                          (cart.totalBaseUnitsInCart(product.id) + 1) <=
                              product.stock,
                      onDecrement: () => cart.decrementProduct(product.id),
                      onIncrement: () => _handleAddProduct(cart, product),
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

class _QtyStepper extends StatelessWidget {
  final int qty;
  final int? maxStock;
  final bool? canIncrement;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  const _QtyStepper({
    required this.qty,
    this.maxStock,
    this.canIncrement,
    required this.onDecrement,
    required this.onIncrement,
  });

  @override
  Widget build(BuildContext context) {
    final allowIncrement =
        canIncrement ?? (maxStock != null ? qty < maxStock! : true);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onDecrement,
          child: Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border.all(color: AppColors.ink),
            ),
            child:
                const Icon(Icons.remove_sharp, size: 18, color: AppColors.ink),
          ),
        ),
        Container(
          width: 40,
          height: 44,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: AppColors.ink,
            border: Border.symmetric(
              horizontal: BorderSide(color: AppColors.ink),
            ),
          ),
          child: Text(
            '$qty',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.surface,
              fontFeatures: AppTheme.tabularFigures,
            ),
          ),
        ),
        InkWell(
          onTap: allowIncrement ? onIncrement : null,
          child: Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: allowIncrement ? AppColors.surface : AppColors.paper,
              border: Border.all(
                color: allowIncrement ? AppColors.ink : AppColors.rule,
              ),
            ),
            child: Icon(
              Icons.add_sharp,
              size: 18,
              color: allowIncrement ? AppColors.ink : AppColors.rule,
            ),
          ),
        ),
      ],
    );
  }
}
