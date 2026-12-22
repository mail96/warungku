import 'package:flutter/material.dart';
import 'package:warungku/features/products/models/product_model.dart';
import 'package:warungku/features/products/repositories/product_repository.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../inventory/screens/stock_history_screen.dart';
import '../scanner/screens/barcode_scanner_screen.dart';
import '../store/store_access_scope.dart';
import '../suppliers/screens/suppliers_screen.dart';
import '../widgets/restock_dialog.dart';
import 'product_form_screen.dart';

enum _InventoryFilter { all, lowStock }

class ProductListScreen extends StatefulWidget {
  const ProductListScreen({super.key});

  @override
  State<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends State<ProductListScreen> {
  final ProductRepository _repository = ProductRepository();
  final TextEditingController _searchController = TextEditingController();

  List<Product> _allProducts = [];
  bool _isLoading = true;
  String? _errorMessage;
  String _searchQuery = '';
  _InventoryFilter _activeFilter = _InventoryFilter.all;

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadProducts() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final items = await _repository.fetchActiveProducts();
      if (!mounted) return;
      setState(() {
        _allProducts = items;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Gagal memuat data stok. Periksa koneksi internet.';
        _isLoading = false;
      });
    }
  }

  List<Product> get _lowStockProducts {
    final list = _allProducts.where((p) => p.isLowStock).toList();
    // Urutkan stok 0 (habis) paling atas, lalu sisa stok paling sedikit
    list.sort((a, b) => a.stock.compareTo(b.stock));
    return list;
  }

  List<Product> get _visibleProducts {
    final base = _activeFilter == _InventoryFilter.lowStock
        ? _lowStockProducts
        : _allProducts;

    if (_searchQuery.isEmpty) return base;

    final q = _searchQuery.toLowerCase();
    return base.where((p) {
      final matchName = p.name.toLowerCase().contains(q);
      final matchBarcode = p.barcode?.toLowerCase().contains(q) ?? false;
      return matchName || matchBarcode;
    }).toList();
  }

  Future<void> _scanBarcodeToSearch() async {
    final scanned = await BarcodeScannerScreen.scan(
      context,
      title: 'SCAN CARI STOK',
      subtitle: 'Arahkan ke barcode kemasan untuk mencari stok barang.',
    );
    if (scanned != null && mounted) {
      _searchController.text = scanned;
      setState(() => _searchQuery = scanned);
    }
  }

  Future<void> _openForm({Product? product}) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ProductFormScreen(
          existingProduct: product,
          repository: _repository,
        ),
      ),
    );

    if (changed == true) {
      await _loadProducts();
    }
  }

  Future<void> _openSuppliers() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const SuppliersScreen()),
    );
  }

  Future<void> _openStockHistory() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => const StockHistoryScreen(),
      ),
    );
  }

  Future<void> _openRestock(Product product) async {
    final result = await showDialog<RestockResult>(
      context: context,
      builder: (_) => RestockDialog(product: product),
    );

    if (result == null) return;

    try {
      await _repository.restockProduct(
        productId: product.id,
        addedQty: result.addedQty,
        newBuyPrice: result.newBuyPrice,
        newSellPrice: result.newSellPrice,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Stok "${product.name}" bertambah +${result.addedQty} ${product.unit}.',
          ),
        ),
      );
      await _loadProducts();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal restock: $e'),
          backgroundColor: AppColors.signalRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final access = StoreAccessScope.of(context);
    final lowCount = _lowStockProducts.length;
    final visible = _visibleProducts;

    return Scaffold(
      body: Column(
        children: [
          // 1. Header Metrik Grid (Total SKU vs Stok Kritis)
          Container(
            color: AppColors.surface,
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('TOTAL JENIS BARANG',
                              style: AppTheme.sectionLabel),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${_allProducts.length} SKU',
                              style: AppTheme.numberLarge,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const VerticalDivider(width: 1, color: AppColors.ink),
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          _activeFilter = _InventoryFilter.lowStock;
                        });
                      },
                      child: Container(
                        color: lowCount > 0
                            ? AppColors.signalRedTint
                            : AppColors.surface,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'STOK MENIPIS',
                              style: AppTheme.sectionLabel.copyWith(
                                color: lowCount > 0
                                    ? AppColors.signalRed
                                    : AppColors.inkSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '$lowCount PERLU KULAKAN',
                                style: AppTheme.numberLarge.copyWith(
                                  fontSize: 18,
                                  color: lowCount > 0
                                      ? AppColors.signalRed
                                      : AppColors.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(color: AppColors.ink, thickness: 1),

          // 2. Kolom Pencarian Cepat
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    onChanged: (val) =>
                        setState(() => _searchQuery = val.trim()),
                    decoration: InputDecoration(
                      hintText: 'Cari nama sembako atau barcode...',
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
                  onTap: _scanBarcodeToSearch,
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.paper,
                      border: Border.all(color: AppColors.ink),
                    ),
                    child: const Icon(
                      Icons.qr_code_scanner_sharp,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: _openStockHistory,
                  tooltip: 'Riwayat perubahan stok',
                  icon: const Icon(
                    Icons.history_sharp,
                    color: AppColors.ink,
                  ),
                  style: IconButton.styleFrom(
                    side: const BorderSide(color: AppColors.ink),
                    minimumSize: const Size(48, 48),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.zero,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: access.isOwner ? _openSuppliers : null,
                  icon: const Icon(Icons.storefront_sharp, size: 18),
                  label: const Text('SUPPLIER'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.ink,
                    side: const BorderSide(color: AppColors.ink),
                    minimumSize: const Size(88, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 3. Tab Filter (Semua vs Stok Menipis)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: _FilterTabButton(
                    label: 'SEMUA (${_allProducts.length})',
                    isSelected: _activeFilter == _InventoryFilter.all,
                    isAlert: false,
                    onTap: () {
                      setState(() => _activeFilter = _InventoryFilter.all);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _FilterTabButton(
                    label: 'STOK MENIPIS ($lowCount)',
                    isSelected: _activeFilter == _InventoryFilter.lowStock,
                    isAlert: lowCount > 0,
                    onTap: () {
                      setState(() => _activeFilter = _InventoryFilter.lowStock);
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Divider(color: AppColors.ink, thickness: 1),

          // 4. Daftar Barang Grid Editorial
          Expanded(
            child: _buildBody(visible),
          ),
        ],
      ),
      floatingActionButton: access.isOwner
          ? FloatingActionButton.extended(
              heroTag: 'inventory_add_product',
              onPressed: () => _openForm(),
              backgroundColor: AppColors.ink,
              foregroundColor: AppColors.surface,
              elevation: 0,
              shape:
                  const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
              icon: const Icon(Icons.add_sharp),
              label: const Text(
                'BARANG BARU',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildBody(List<Product> visible) {
    final access = StoreAccessScope.of(context);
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
                onPressed: _loadProducts,
                child: const Text('COBA MUAT ULANG'),
              ),
            ],
          ),
        ),
      );
    }

    if (visible.isEmpty) {
      final isLowTab = _activeFilter == _InventoryFilter.lowStock;
      return RefreshIndicator(
        color: AppColors.ink,
        onRefresh: _loadProducts,
        child: ListView(
          padding: const EdgeInsets.all(32),
          children: [
            const SizedBox(height: 40),
            Text(
              isLowTab && _searchQuery.isEmpty
                  ? 'SEMUA STOK AMAN'
                  : 'TIDAK ADA DATA BARANG',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isLowTab && _searchQuery.isEmpty
                  ? 'Tidak ada barang yang berada di bawah batas minimum stok saat ini.'
                  : 'Tekan tombol "+ BARANG BARU" di pojok kanan bawah untuk mulai mencatat sembako.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.inkSecondary,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.ink,
      onRefresh: _loadProducts,
      child: ListView.separated(
        padding: const EdgeInsets.only(bottom: 88),
        itemCount: visible.length,
        separatorBuilder: (_, __) => const Divider(color: AppColors.rule),
        itemBuilder: (context, index) {
          final item = visible[index];
          return _ProductEditorialRow(
            index: index + 1,
            product: item,
            onTapEdit: access.isOwner ? () => _openForm(product: item) : null,
            onTapRestock: access.isOwner ? () => _openRestock(item) : null,
          );
        },
      ),
    );
  }
}

class _FilterTabButton extends StatelessWidget {
  final String label;
  final bool isSelected;
  final bool isAlert;
  final VoidCallback onTap;

  const _FilterTabButton({
    required this.label,
    required this.isSelected,
    required this.isAlert,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isSelected
        ? (isAlert ? AppColors.signalRed : AppColors.ink)
        : AppColors.surface;
    final textColor = isSelected
        ? AppColors.surface
        : (isAlert ? AppColors.signalRed : AppColors.ink);
    final borderColor = isAlert ? AppColors.signalRed : AppColors.ink;

    return InkWell(
      onTap: onTap,
      child: Container(
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bgColor,
          border: Border.all(color: borderColor, width: 1),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.6,
            color: textColor,
            fontFeatures: AppTheme.tabularFigures,
          ),
        ),
      ),
    );
  }
}

class _ProductEditorialRow extends StatelessWidget {
  final int index;
  final Product product;
  final VoidCallback? onTapEdit;
  final VoidCallback? onTapRestock;

  const _ProductEditorialRow({
    required this.index,
    required this.product,
    required this.onTapEdit,
    required this.onTapRestock,
  });

  @override
  Widget build(BuildContext context) {
    final isLow = product.isLowStock;
    final isZero = product.isOutOfStock;

    return InkWell(
      onTap: onTapEdit,
      child: Container(
        color: isLow ? AppColors.signalRedTint : AppColors.surface,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Kolom Kiri: Detail Nama & Harga
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        index.toString().padLeft(2, '0'),
                        style: AppTheme.sectionLabel.copyWith(
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (isZero)
                        _StatusBadge(
                          text: 'STOK HABIS',
                          filled: true,
                        )
                      else if (isLow)
                        _StatusBadge(
                          text: 'MENIPIS',
                          filled: false,
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    product.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Text(
                        'Jual: ${AppFormatters.rupiah(product.sellPrice)}/${product.unit}',
                        style: AppTheme.numberMedium.copyWith(fontSize: 13),
                      ),
                      Text(
                        'Modal: ${AppFormatters.rupiah(product.buyPrice)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.inkSecondary,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                      Text(
                        'Laba: +${AppFormatters.rupiah(product.unitProfit)}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.emerald,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                      if (product.hasWholesale)
                        Text(
                          'Grosir: ${AppFormatters.rupiah(product.wholesalePrice!)}/${product.wholesaleUnit}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),

            // Kolom Kanan: Indikator Angka Stok & Tombol Restock Cepat
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  product.stockDisplay,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: isLow ? AppColors.signalRed : AppColors.ink,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
                Text(
                  'Min: ${product.minStock}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.inkSecondary,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
                const SizedBox(height: 8),
                if (onTapRestock != null)
                  InkWell(
                    onTap: onTapRestock,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isLow ? AppColors.signalRed : AppColors.surface,
                        border: Border.all(
                          color: isLow ? AppColors.signalRed : AppColors.ink,
                        ),
                      ),
                      child: Text(
                        '+ RESTOCK',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          color: isLow ? AppColors.surface : AppColors.ink,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String text;
  final bool filled;

  const _StatusBadge({required this.text, required this.filled});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: filled ? AppColors.signalRed : AppColors.surface,
        border: Border.all(color: AppColors.signalRed),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
          color: filled ? AppColors.surface : AppColors.signalRed,
        ),
      ),
    );
  }
}
