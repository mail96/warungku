import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:warungku/features/products/models/product_model.dart';
import 'package:warungku/features/products/repositories/product_repository.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';

class ProductFormScreen extends StatefulWidget {
  final Product? existingProduct;
  final ProductRepository repository;

  const ProductFormScreen({
    super.key,
    this.existingProduct,
    required this.repository,
  });

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _unitController;
  late final TextEditingController _buyPriceController;
  late final TextEditingController _sellPriceController;
  late final TextEditingController _stockController;
  late final TextEditingController _minStockController;
  late final TextEditingController _barcodeController;

  bool _isSaving = false;

  static const _commonUnits = [
    'pcs',
    'kg',
    'liter',
    'bungkus',
    'renteng',
    'botol',
    'dus',
  ];

  bool get _isEditing => widget.existingProduct != null;

  @override
  void initState() {
    super.initState();
    final p = widget.existingProduct;
    _nameController = TextEditingController(text: p?.name ?? '');
    _unitController = TextEditingController(text: p?.unit ?? 'pcs');
    _buyPriceController = TextEditingController(
      text: p != null ? p.buyPrice.toString() : '',
    );
    _sellPriceController = TextEditingController(
      text: p != null ? p.sellPrice.toString() : '',
    );
    _stockController = TextEditingController(
      text: p != null ? p.stock.toString() : '0',
    );
    _minStockController = TextEditingController(
      text: p != null ? p.minStock.toString() : '5',
    );
    _barcodeController = TextEditingController(text: p?.barcode ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _unitController.dispose();
    _buyPriceController.dispose();
    _sellPriceController.dispose();
    _stockController.dispose();
    _minStockController.dispose();
    _barcodeController.dispose();
    super.dispose();
  }

  int get _buyPrice => int.tryParse(_buyPriceController.text) ?? 0;
  int get _sellPrice => int.tryParse(_sellPriceController.text) ?? 0;
  int get _unitProfit => _sellPrice - _buyPrice;

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _isSaving) return;

    setState(() => _isSaving = true);
    try {
      if (_isEditing) {
        final old = widget.existingProduct!;
        final updated = Product(
          id: old.id,
          userId: old.userId,
          name: _nameController.text.trim(),
          barcode: _barcodeController.text.trim().isEmpty
              ? null
              : _barcodeController.text.trim(),
          unit: _unitController.text.trim().isEmpty
              ? 'pcs'
              : _unitController.text.trim(),
          buyPrice: _buyPrice,
          sellPrice: _sellPrice,
          stock: int.parse(_stockController.text),
          minStock: int.parse(_minStockController.text),
          isActive: old.isActive,
          createdAt: old.createdAt,
          updatedAt: DateTime.now(),
        );
        await widget.repository.updateProduct(updated);
      } else {
        await widget.repository.createProduct(
          name: _nameController.text.trim(),
          barcode: _barcodeController.text.trim(),
          unit: _unitController.text.trim(),
          buyPrice: _buyPrice,
          sellPrice: _sellPrice,
          stock: int.parse(_stockController.text),
          minStock: int.parse(_minStockController.text),
        );
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan barang: $e'),
          backgroundColor: AppColors.signalRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _confirmArchive() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Hapus Barang dari Daftar?',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Text(
          'Barang "${widget.existingProduct!.name}" akan disembunyikan dari kasir dan inventaris. Riwayat penjualan lama tetap aman.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('BATAL'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.signalRed,
              minimumSize: const Size(110, 44),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('HAPUS'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isSaving = true);
    try {
      await widget.repository.archiveProduct(widget.existingProduct!.id);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menghapus barang: $e'),
          backgroundColor: AppColors.signalRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoss = _sellPrice > 0 && _unitProfit < 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'EDIT BARANG' : 'TAMBAH BARANG BARU'),
        actions: [
          if (_isEditing)
            IconButton(
              tooltip: 'Hapus Barang',
              onPressed: _isSaving ? null : _confirmArchive,
              icon: const Icon(
                Icons.delete_outline_sharp,
                color: AppColors.signalRed,
              ),
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('NAMA BARANG SEMBAKO *', style: AppTheme.sectionLabel),
            const SizedBox(height: 6),
            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                hintText: 'Contoh: Beras Ramos 5kg / Minyak Kita 1L',
              ),
              validator: (val) {
                if (val == null || val.trim().isEmpty) {
                  return 'Nama barang wajib diisi';
                }
                return null;
              },
            ),
            const SizedBox(height: 18),

            Text('SATUAN JUAL *', style: AppTheme.sectionLabel),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _commonUnits.map((unit) {
                final selected =
                    _unitController.text.trim().toLowerCase() == unit;
                return InkWell(
                  onTap: () {
                    setState(() => _unitController.text = unit);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? AppColors.ink : AppColors.surface,
                      border: Border.all(
                        color: selected ? AppColors.ink : AppColors.rule,
                      ),
                    ),
                    child: Text(
                      unit.toUpperCase(),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: selected ? AppColors.surface : AppColors.ink,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _unitController,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Atau ketik satuan lain (misal: karung, ikat)',
              ),
              validator: (val) {
                if (val == null || val.trim().isEmpty) {
                  return 'Satuan wajib diisi';
                }
                return null;
              },
            ),
            const SizedBox(height: 18),

            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('HARGA MODAL *', style: AppTheme.sectionLabel),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _buyPriceController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        style: AppTheme.numberMedium,
                        decoration: const InputDecoration(
                          prefixText: 'Rp ',
                          hintText: '0',
                        ),
                        onChanged: (_) => setState(() {}),
                        validator: (val) {
                          if (int.tryParse(val ?? '') == null) {
                            return 'Wajib diisi';
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('HARGA JUAL *', style: AppTheme.sectionLabel),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _sellPriceController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        style: AppTheme.numberMedium,
                        decoration: const InputDecoration(
                          prefixText: 'Rp ',
                          hintText: '0',
                        ),
                        onChanged: (_) => setState(() {}),
                        validator: (val) {
                          if (int.tryParse(val ?? '') == null) {
                            return 'Wajib diisi';
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Indikator Laba per Unit Real-Time
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isLoss ? AppColors.signalRedTint : AppColors.surface,
                border: Border.all(
                  color: isLoss ? AppColors.signalRed : AppColors.rule,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    isLoss ? 'PERINGATAN: JUAL RUGI' : 'ESTIMASI LABA / UNIT',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                      color:
                          isLoss ? AppColors.signalRed : AppColors.inkSecondary,
                    ),
                  ),
                  Text(
                    AppFormatters.rupiah(_unitProfit),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: isLoss ? AppColors.signalRed : AppColors.emerald,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('STOK SAAT INI *', style: AppTheme.sectionLabel),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _stockController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        style: AppTheme.numberMedium,
                        validator: (val) {
                          if (int.tryParse(val ?? '') == null) {
                            return 'Wajib diisi';
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('BATAS STOK MIN *', style: AppTheme.sectionLabel),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _minStockController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        style: AppTheme.numberMedium,
                        validator: (val) {
                          if (int.tryParse(val ?? '') == null) {
                            return 'Wajib diisi';
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Sistem akan memberi tanda merah otomatis jika stok kurang dari atau sama dengan Batas Stok Min.',
              style: TextStyle(fontSize: 12, color: AppColors.inkSecondary),
            ),
            const SizedBox(height: 18),

            Text('KODE BARCODE (OPSIONAL)', style: AppTheme.sectionLabel),
            const SizedBox(height: 6),
            TextFormField(
              controller: _barcodeController,
              decoration: const InputDecoration(
                hintText: 'Contoh: 8991234567890',
              ),
            ),
            const SizedBox(height: 28),

            FilledButton(
              onPressed: _isSaving ? null : _save,
              child: _isSaving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.surface,
                      ),
                    )
                  : Text(_isEditing ? 'SIMPAN PERUBAHAN' : 'SIMPAN BARANG'),
            ),
          ],
        ),
      ),
    );
  }
}
