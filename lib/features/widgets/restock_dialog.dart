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

  @override
  void initState() {
    super.initState();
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

  int get _addedQty => int.tryParse(_qtyController.text) ?? 0;
  int get _buyPrice => int.tryParse(_buyPriceController.text) ?? 0;
  int get _sellPrice => int.tryParse(_sellPriceController.text) ?? 0;

  void _setQuickQty(int value) {
    setState(() {
      _qtyController.text = value.toString();
    });
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    Navigator.of(context).pop(
      RestockResult(
        addedQty: _addedQty,
        newBuyPrice: _buyPrice,
        newSellPrice:
            _sellPrice != widget.product.sellPrice ? _sellPrice : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final projectedStock = p.stock + _addedQty;
    final totalPurchaseCost = _addedQty * _buyPrice;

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
                  Text('KULAKAN / TAMBAH STOK', style: AppTheme.sectionLabel),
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
                'Sisa stok saat ini: ${p.stock} ${p.unit} (Batas min: ${p.minStock})',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: p.isLowStock
                      ? AppColors.signalRed
                      : AppColors.inkSecondary,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
              const SizedBox(height: 16),
              const Divider(color: AppColors.ink),
              const SizedBox(height: 16),
              Text('JUMLAH MASUK (${p.unit.toUpperCase()})',
                  style: AppTheme.sectionLabel),
              const SizedBox(height: 8),
              Row(
                children: [5, 10, 20, 50].map((preset) {
                  final active = _addedQty == preset;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: preset == 50 ? 0 : 6),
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
                validator: (val) {
                  final parsed = int.tryParse(val ?? '');
                  if (parsed == null || parsed <= 0) {
                    return 'Masukkan jumlah minimal 1';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('MODAL / ${p.unit.toUpperCase()}',
                            style: AppTheme.sectionLabel),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _buyPriceController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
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
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('JUAL / ${p.unit.toUpperCase()}',
                            style: AppTheme.sectionLabel),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _sellPriceController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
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
                      ],
                    ),
                  ),
                ],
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
