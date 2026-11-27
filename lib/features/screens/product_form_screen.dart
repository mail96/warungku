import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:warungku/features/products/models/product_model.dart';
import 'package:warungku/features/products/repositories/product_repository.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../scanner/screens/barcode_scanner_screen.dart';

class ProductFormScreen extends StatefulWidget {
  final Product? existingProduct;
  final ProductRepository repository;
  final String? initialBarcode;

  const ProductFormScreen({
    super.key,
    this.existingProduct,
    required this.repository,
    this.initialBarcode,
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

  // Multi-Satuan Grosir / Dus
  bool _hasWholesale = false;
  late final TextEditingController _wholesaleUnitController;
  late final TextEditingController _wholesaleConversionController;
  late final TextEditingController _wholesalePriceController;
  late final TextEditingController _wholesaleBarcodeController;

  bool _isSaving = false;
  bool _isCheckingBarcode = false;
  bool _autoFilledFromBarcode = false;
  Product? _matchedProduct;

  static const _commonUnits = [
    'pcs',
    'kg',
    'liter',
    'bungkus',
    'renteng',
    'botol',
    'dus',
  ];

  static const _commonWholesaleUnits = [
    'dus',
    'renteng',
    'slop',
    'pak',
    'bal',
    'karung',
  ];

  Product? get _effectiveProduct => widget.existingProduct ?? _matchedProduct;
  bool get _isEditing => _effectiveProduct != null;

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
    _barcodeController = TextEditingController(
      text: p?.barcode ?? widget.initialBarcode ?? '',
    );

    // Inisialisasi data multi-satuan grosir
    _hasWholesale = p?.hasWholesale ?? false;
    _wholesaleUnitController =
        TextEditingController(text: p?.wholesaleUnit ?? 'dus');
    _wholesaleConversionController = TextEditingController(
      text: p?.wholesaleConversion != null
          ? p!.wholesaleConversion.toString()
          : '24',
    );
    _wholesalePriceController = TextEditingController(
      text: p?.wholesalePrice != null ? p!.wholesalePrice.toString() : '',
    );
    _wholesaleBarcodeController = TextEditingController(
      text: p?.wholesaleBarcode ?? '',
    );

    // Jika masuk dengan initialBarcode tanpa existingProduct, cek apakah sudah pernah disimpan
    if (widget.initialBarcode != null &&
        widget.initialBarcode!.trim().isNotEmpty &&
        widget.existingProduct == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkBarcodeAndAutofill(widget.initialBarcode!);
      });
    }
  }

  /// Mengecek apakah barcode sudah ada di database produk pemilik warung.
  /// Jika ada, semua kolom (nama, satuan, harga modal, harga jual, stok, dll)
  /// akan otomatis terisi dari data yang pernah disimpan sebelumnya.
  Future<void> _checkBarcodeAndAutofill(String barcode) async {
    final code = barcode.trim();
    if (code.isEmpty) return;

    setState(() => _isCheckingBarcode = true);
    try {
      final found = await widget.repository.findProductByBarcode(code);
      if (!mounted) return;

      if (found != null) {
        setState(() {
          _matchedProduct = found;
          _nameController.text = found.name;
          _unitController.text = found.unit;
          _buyPriceController.text = found.buyPrice.toString();
          _sellPriceController.text = found.sellPrice.toString();
          _stockController.text = found.stock.toString();
          _minStockController.text = found.minStock.toString();
          _autoFilledFromBarcode = true;

          // Isi juga data multi-satuan grosir jika ada
          _hasWholesale = found.hasWholesale;
          if (found.wholesaleUnit != null) {
            _wholesaleUnitController.text = found.wholesaleUnit!;
          }
          if (found.wholesaleConversion != null) {
            _wholesaleConversionController.text =
                found.wholesaleConversion.toString();
          }
          if (found.wholesalePrice != null) {
            _wholesalePriceController.text = found.wholesalePrice.toString();
          }
          if (found.wholesaleBarcode != null) {
            _wholesaleBarcodeController.text = found.wholesaleBarcode!;
          }
        });

        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.check_circle_sharp,
                  color: AppColors.surface,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Barcode cocok! Data "${found.name}" otomatis terisi.',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            backgroundColor: AppColors.ink,
            duration: const Duration(seconds: 3),
          ),
        );
      } else {
        if (_matchedProduct != null && widget.existingProduct == null) {
          setState(() {
            _matchedProduct = null;
            _autoFilledFromBarcode = false;
          });
        }
      }
    } catch (_) {
      // Abaikan jika ada gangguan jaringan sementara saat pencarian barcode
    } finally {
      if (mounted) {
        setState(() => _isCheckingBarcode = false);
      }
    }
  }

  Future<void> _scanBarcode() async {
    final scanned = await BarcodeScannerScreen.scan(
      context,
      title: 'SCAN BARCODE PRODUK',
      subtitle: 'Arahkan ke barcode kemasan untuk mengisi otomatis.',
    );
    if (scanned != null && mounted) {
      setState(() {
        _barcodeController.text = scanned;
      });
      await _checkBarcodeAndAutofill(scanned);
    }
  }

  Future<void> _scanWholesaleBarcode() async {
    final scanned = await BarcodeScannerScreen.scan(
      context,
      title: 'SCAN BARCODE KARDUS / DUS',
      subtitle: 'Arahkan ke barcode kardus grosir.',
    );
    if (scanned != null && mounted) {
      setState(() {
        _wholesaleBarcodeController.text = scanned;
      });
    }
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
    _wholesaleUnitController.dispose();
    _wholesaleConversionController.dispose();
    _wholesalePriceController.dispose();
    _wholesaleBarcodeController.dispose();
    super.dispose();
  }

  int get _buyPrice => int.tryParse(_buyPriceController.text) ?? 0;
  int get _sellPrice => int.tryParse(_sellPriceController.text) ?? 0;
  int get _unitProfit => _sellPrice - _buyPrice;

  int get _wholesalePrice =>
      int.tryParse(_wholesalePriceController.text) ?? 0;
  int get _wholesaleConversion =>
      int.tryParse(_wholesaleConversionController.text) ?? 1;
  int get _wholesaleProfit =>
      _wholesalePrice - (_buyPrice * _wholesaleConversion);

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _isSaving) return;

    setState(() => _isSaving = true);
    try {
      final wholesaleUnit =
          _hasWholesale ? _wholesaleUnitController.text.trim() : null;
      final wholesaleConversion = _hasWholesale
          ? int.tryParse(_wholesaleConversionController.text)
          : null;
      final wholesalePrice =
          _hasWholesale ? int.tryParse(_wholesalePriceController.text) : null;
      final wholesaleBarcode = _hasWholesale &&
              _wholesaleBarcodeController.text.trim().isNotEmpty
          ? _wholesaleBarcodeController.text.trim()
          : null;

      if (_isEditing) {
        final old = _effectiveProduct!;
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
          wholesaleUnit: wholesaleUnit,
          wholesaleConversion: wholesaleConversion,
          wholesalePrice: wholesalePrice,
          wholesaleBarcode: wholesaleBarcode,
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
          wholesaleUnit: wholesaleUnit,
          wholesaleConversion: wholesaleConversion,
          wholesalePrice: wholesalePrice,
          wholesaleBarcode: wholesaleBarcode,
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
          'Barang "${_effectiveProduct!.name}" akan disembunyikan dari kasir dan inventaris. Riwayat penjualan lama tetap aman.',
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
      await widget.repository.archiveProduct(_effectiveProduct!.id);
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
            if (_autoFilledFromBarcode && _effectiveProduct != null) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.paper,
                  border: Border.all(color: AppColors.ink, width: 1.5),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.auto_awesome_sharp,
                      color: AppColors.ink,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'DATA OTOMATIS TERISI DARI RIWAYAT',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Barcode cocok dengan "${_effectiveProduct!.name}" yang sudah pernah disimpan. Anda dapat memperbarui harga atau stok lalu simpan.',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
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
              onFieldSubmitted: (val) => _checkBarcodeAndAutofill(val),
              decoration: InputDecoration(
                hintText: 'Contoh: 8991234567890',
                suffixIcon: _isCheckingBarcode
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.ink,
                          ),
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Cari data barcode',
                            icon: const Icon(Icons.search_sharp, size: 20),
                            onPressed: () => _checkBarcodeAndAutofill(
                              _barcodeController.text,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Scan Barcode Kamera',
                            icon: const Icon(Icons.qr_code_scanner_sharp),
                            onPressed: _scanBarcode,
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 20),
            const Divider(color: AppColors.ink, thickness: 1.5),
            const SizedBox(height: 8),

            // Opsi Multi-Satuan Grosir / Dus
            InkWell(
              onTap: () => setState(() => _hasWholesale = !_hasWholesale),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: _hasWholesale ? AppColors.paper : AppColors.surface,
                  border: Border.all(
                    color: _hasWholesale ? AppColors.ink : AppColors.rule,
                    width: _hasWholesale ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _hasWholesale
                          ? Icons.check_box_sharp
                          : Icons.check_box_outline_blank_sharp,
                      color:
                          _hasWholesale ? AppColors.ink : AppColors.inkSecondary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'JUAL GROSIR / DUS (MULTI-SATUAN)',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Aktifkan jika barang ini bisa dijual per dus / renteng / pak dengan harga grosir lebih murah.',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (_hasWholesale) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.paper,
                  border: Border.all(color: AppColors.ink, width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('SATUAN GROSIR *', style: AppTheme.sectionLabel),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _commonWholesaleUnits.map((u) {
                        final selected =
                            _wholesaleUnitController.text.trim().toLowerCase() ==
                                u;
                        return InkWell(
                          onTap: () => setState(
                              () => _wholesaleUnitController.text = u),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color:
                                  selected ? AppColors.ink : AppColors.surface,
                              border: Border.all(
                                  color: selected
                                      ? AppColors.ink
                                      : AppColors.rule),
                            ),
                            child: Text(
                              u.toUpperCase(),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: selected
                                    ? AppColors.surface
                                    : AppColors.ink,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _wholesaleUnitController,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText:
                            'Nama satuan grosir (misal: dus, renteng, bal)',
                      ),
                      validator: (val) {
                        if (_hasWholesale &&
                            (val == null || val.trim().isEmpty)) {
                          return 'Nama satuan grosir wajib diisi';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),

                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'ISI PER ${_wholesaleUnitController.text.trim().isEmpty ? 'DUS' : _wholesaleUnitController.text.trim().toUpperCase()} *',
                                style: AppTheme.sectionLabel,
                              ),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: _wholesaleConversionController,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly
                                ],
                                style: AppTheme.numberMedium,
                                onChanged: (_) => setState(() {}),
                                decoration: InputDecoration(
                                  suffixText:
                                      _unitController.text.trim().isEmpty
                                          ? 'pcs'
                                          : _unitController.text.trim(),
                                  hintText: '24',
                                ),
                                validator: (val) {
                                  if (!_hasWholesale) return null;
                                  final numVal = int.tryParse(val ?? '');
                                  if (numVal == null || numVal <= 1) {
                                    return 'Minimal isi 2';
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
                              Text(
                                'HARGA JUAL PER ${_wholesaleUnitController.text.trim().isEmpty ? 'DUS' : _wholesaleUnitController.text.trim().toUpperCase()} *',
                                style: AppTheme.sectionLabel,
                              ),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: _wholesalePriceController,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly
                                ],
                                style: AppTheme.numberMedium,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  prefixText: 'Rp ',
                                  hintText: '0',
                                ),
                                validator: (val) {
                                  if (!_hasWholesale) return null;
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

                    // Indikator Laba Grosir
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      color: AppColors.surface,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'ESTIMASI LABA / ${_wholesaleUnitController.text.trim().toUpperCase()}',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: AppColors.inkSecondary,
                            ),
                          ),
                          Text(
                            AppFormatters.rupiah(_wholesaleProfit),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: _wholesaleProfit < 0
                                  ? AppColors.signalRed
                                  : AppColors.emerald,
                              fontFeatures: AppTheme.tabularFigures,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    Text(
                      'BARCODE KARDUS / ${_wholesaleUnitController.text.trim().toUpperCase()} (OPSIONAL)',
                      style: AppTheme.sectionLabel,
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _wholesaleBarcodeController,
                      decoration: InputDecoration(
                        hintText: 'Scan barcode pada kardus grosir',
                        suffixIcon: IconButton(
                          tooltip: 'Scan Barcode Kardus',
                          icon: const Icon(Icons.qr_code_scanner_sharp),
                          onPressed: _scanWholesaleBarcode,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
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
