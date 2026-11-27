import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'Package:warungku/features/products/models/product_model.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';

class RestockResult {
  final int addedQty;
  final int newBuyPrice;
  final int? newSellPrice;

  const RestockResult({
    required this.addedQty,
    required this.newBuyPrice,
    this.newSellPrice,
  });
}

class RestockDialog extends StatefulWidget {
  final Product product;

  const RestockDialog({super.key, required this.product});

  @override
  State<RestockDialog> createState() => _RestockDialogState();
}

class _RestockDialogState extends State<RestockDialog> {
  final _formKey = GlobalKey<FormState>();
  final _qtyController = TextEditingController(text: '10');
  late final TextEditingController _buyPriceController;
  late final TextEditingController _sellPriceController;

  bool _isWholesaleMode = false;

  @override
  void initState() {
    super.initState();
    // Default mode: jika punya grosir, tetap mulai dengan default satuan dasar
    _buyPriceController = TextEditingController(
      text: widget.product.buyPrice.toString(),
    );
    _sellPriceController = TextEditingController(
      text: widget.product.sellPrice.toString(),
    );
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _buyPriceController.dispose();
    _sellPriceController.dispose();
    super.dispose();
  }

  int get _inputQty => int.tryParse(_qtyController.text) ?? 0;
  int get _inputBuyPrice => int.tryParse(_buyPriceController.text) ?? 0;
  int get _inputSellPrice => int.tryParse(_sellPriceController.text) ?? 0;

  int get _effectiveAddedQty {
    if (_isWholesaleMode && widget.product.hasWholesale) {
      return _inputQty * (widget.product.wholesaleConversion ?? 1);
    }
    return _inputQty;
  }

  int get _effectiveBuyPricePerUnit {
    if (_isWholesaleMode && widget.product.hasWholesale) {
      final conv = widget.product.wholesaleConversion ?? 1;
      return conv > 0 ? (_inputBuyPrice ~/ conv) : _inputBuyPrice;
    }
    return _inputBuyPrice;
  }

  void _toggleWholesaleMode(bool wholesale) {
    if (_isWholesaleMode == wholesale) return;

    setState(() {
      _isWholesaleMode = wholesale;
      if (wholesale && widget.product.hasWholesale) {
        _qtyController.text = '2';
        final defaultWholesaleCost =
            widget.product.buyPrice * (widget.product.wholesaleConversion ?? 1);
        _buyPriceController.text = defaultWholesaleCost.toString();
        _sellPriceController.text =
            (widget.product.wholesalePrice ?? widget.product.sellPrice)
                .toString();
      } else {
        _qtyController.text = '10';
        _buyPriceController.text = widget.product.buyPrice.toString();
        _sellPriceController.text = widget.product.sellPrice.toString();
      }
    });
  }

  void _setQuickQty(int value) {
    setState(() {
      _qtyController.text = value.toString();
    });
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    Navigator.of(context).pop(
      RestockResult(
        addedQty: _effectiveAddedQty,
        newBuyPrice: _effectiveBuyPricePerUnit,
        newSellPrice: !_isWholesaleMode &&
                _inputSellPrice != widget.product.sellPrice
            ? _inputSellPrice
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final projectedStock = p.stock + _effectiveAddedQty;
    final totalPurchaseCost = _inputQty * _inputBuyPrice;
    final activeUnit = _isWholesaleMode && p.hasWholesale
        ? p.wholesaleUnit!.toUpperCase()
        : p.unit.toUpperCase();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    color: AppColors.signalRed,
                  ),
                  const SizedBox(width: 8),
                  const Text('KULAKAN / TAMBAH STOK',
                      style: AppTheme.sectionLabel),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                p.name,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Sisa stok saat ini: ${p.stockDisplay} (Min: ${p.minStock})',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: p.isLowStock
                      ? AppColors.signalRed
                      : AppColors.inkSecondary,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
              const SizedBox(height: 14),

              // Pilihan Kulakan Satuan Eceran vs Grosir (jika produk punya konfigurasi grosir)
              if (p.hasWholesale) ...[
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => _toggleWholesaleMode(false),
                        child: Container(
                          height: 38,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: !_isWholesaleMode
                                ? AppColors.ink
                                : AppColors.surface,
                            border: Border.all(color: AppColors.ink),
                          ),
                          child: Text(
                            'ECERAN (${p.unit.toUpperCase()})',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: !_isWholesaleMode
                                  ? AppColors.surface
                                  : AppColors.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: InkWell(
                        onTap: () => _toggleWholesaleMode(true),
                        child: Container(
                          height: 38,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _isWholesaleMode
                                ? AppColors.ink
                                : AppColors.surface,
                            border: Border.all(color: AppColors.ink),
                          ),
                          child: Text(
                            'GROSIR (${p.wholesaleUnit!.toUpperCase()})',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: _isWholesaleMode
                                  ? AppColors.surface
                                  : AppColors.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
              ],

              const Divider(color: AppColors.ink),
              const SizedBox(height: 14),

              Text('JUMLAH MASUK ($activeUnit)',
                  style: AppTheme.sectionLabel),
              const SizedBox(height: 8),
              Row(
                children: (_isWholesaleMode
                        ? [1, 2, 5, 10]
                        : [5, 10, 20, 50])
                    .map((preset) {
                  final active = _inputQty == preset;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                          right: preset == (_isWholesaleMode ? 10 : 50)
                              ? 0
                              : 6),
                      child: InkWell(
                        onTap: () => _setQuickQty(preset),
                        child: Container(
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: active ? AppColors.ink : AppColors.paper,
                            border: Border.all(color: AppColors.ink),
                          ),
                          child: Text(
                            '+$preset',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: active ? AppColors.surface : AppColors.ink,
                              fontFeatures: AppTheme.tabularFigures,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _qtyController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: AppTheme.numberMedium,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  suffixText: activeUnit,
                ),
                validator: (val) {
                  final parsed = int.tryParse(val ?? '');
                  if (parsed == null || parsed <= 0) {
                    return 'Masukkan jumlah minimal 1';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              Text('HARGA MODAL KULAKAN / $activeUnit',
                  style: AppTheme.sectionLabel),
              const SizedBox(height: 6),
              TextFormField(
                controller: _buyPriceController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: AppTheme.numberMedium,
                decoration: const InputDecoration(prefixText: 'Rp '),
                onChanged: (_) => setState(() {}),
                validator: (val) {
                  if (int.tryParse(val ?? '') == null) {
                    return 'Wajib diisi';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.paper,
                  border: Border.all(color: AppColors.rule),
                ),
                child: Column(
                  children: [
                    if (_isWholesaleMode && p.hasWholesale) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Konversi ke Satuan Dasar',
                              style: TextStyle(fontSize: 12)),
                          Text(
                            '+$_effectiveAddedQty ${p.unit}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.emerald,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Modal Satuan Eceran',
                              style: TextStyle(fontSize: 12)),
                          Text(
                            AppFormatters.rupiah(_effectiveBuyPricePerUnit),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                      const Divider(color: AppColors.rule, height: 12),
                    ],
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Stok Setelah Kulakan',
                            style: TextStyle(fontSize: 13)),
                        Text(
                          '${AppFormatters.number(projectedStock)} ${p.unit}',
                          style: AppTheme.numberMedium,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Total Modal Belanja',
                            style: TextStyle(fontSize: 13)),
                        Text(
                          AppFormatters.rupiah(totalPurchaseCost),
                          style: AppTheme.numberMedium,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('BATAL'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _submit,
                      child: const Text('SIMPAN STOK'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
