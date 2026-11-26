import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../providers/cart_provider.dart';

class CheckoutBottomSheet extends StatefulWidget {
  final CartProvider cart;

  const CheckoutBottomSheet({super.key, required this.cart});

  @override
  State<CheckoutBottomSheet> createState() => _CheckoutBottomSheetState();
}

class _CheckoutBottomSheetState extends State<CheckoutBottomSheet> {
  late final TextEditingController _paymentController;
  bool _isSubmitting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    // Default ke uang pas agar transaksi cepat selesai dalam 1 ketukan
    _paymentController = TextEditingController(
      text: widget.cart.totalAmount.toString(),
    );
  }

  @override
  void dispose() {
    _paymentController.dispose();
    super.dispose();
  }

  int get _paymentAmount => int.tryParse(_paymentController.text) ?? 0;
  int get _totalAmount => widget.cart.totalAmount;
  int get _changeAmount => _paymentAmount - _totalAmount;
  bool get _isEnough => _paymentAmount >= _totalAmount && _totalAmount > 0;

  List<int> _buildQuickCashOptions(int total) {
    final options = <int>{total};
    final next5k = ((total ~/ 5000) + 1) * 5000;
    final next10k = ((total ~/ 10000) + 1) * 10000;
    final next50k = ((total ~/ 50000) + 1) * 50000;
    final next100k = ((total ~/ 100000) + 1) * 100000;

    options.addAll([next5k, next10k, next50k, next100k]);
    final sorted = options.toList()..sort();
    return sorted.take(4).toList();
  }

  void _selectCash(int amount) {
    setState(() {
      _paymentController.text = amount.toString();
      _errorText = null;
    });
  }

  Future<void> _confirmPayment() async {
    if (!_isEnough || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _errorText = null;
    });

    try {
      final receipt = await widget.cart.submitCheckout(
        paymentAmount: _paymentAmount,
      );
      if (!mounted) return;
      Navigator.of(context).pop(receipt);
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorText = e.message;
        _isSubmitting = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorText =
            'Gagal memproses pembayaran. Periksa koneksi internet Anda.';
        _isSubmitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final quickOptions = _buildQuickCashOptions(_totalAmount);

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(
          top: BorderSide(color: AppColors.ink, width: 2),
        ),
      ),
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      color: AppColors.signalRed,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'KONFIRMASI PEMBAYARAN TUNAI',
                      style: AppTheme.sectionLabel,
                    ),
                  ],
                ),
                IconButton(
                  onPressed:
                      _isSubmitting ? null : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_sharp, color: AppColors.ink),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Ringkasan Total Tagihan
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.paper,
                border: Border.all(color: AppColors.ink, width: 1.5),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('TOTAL TAGIHAN', style: AppTheme.sectionLabel),
                      const SizedBox(height: 2),
                      Text(
                        '${widget.cart.totalUniqueItems} jenis (${widget.cart.totalQty} item)',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    AppFormatters.rupiah(_totalAmount),
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      color: AppColors.ink,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Tombol Cepat Pecahan Uang Tunai
            Text('PILIH NOMINAL UANG DITERIMA', style: AppTheme.sectionLabel),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 3.4,
              children: quickOptions.map((amount) {
                final isExact = amount == _totalAmount;
                final isSelected = _paymentAmount == amount;
                return InkWell(
                  onTap: _isSubmitting ? null : () => _selectCash(amount),
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isSelected ? AppColors.ink : AppColors.paper,
                      border: Border.all(color: AppColors.ink),
                    ),
                    child: Text(
                      isExact
                          ? 'PAS (${AppFormatters.rupiah(amount)})'
                          : AppFormatters.rupiah(amount),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: isSelected ? AppColors.surface : AppColors.ink,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),

            // Input Manual Nominal Tunai
            Text('ATAU KETIK NOMINAL BAYAR', style: AppTheme.sectionLabel),
            const SizedBox(height: 6),
            TextField(
              controller: _paymentController,
              enabled: !_isSubmitting,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                fontFeatures: AppTheme.tabularFigures,
              ),
              decoration: const InputDecoration(
                prefixText: 'Rp ',
                hintText: '0',
              ),
              onChanged: (_) => setState(() => _errorText = null),
            ),
            const SizedBox(height: 14),

            // Kotak Kalkulasi Kembalian / Kurang Bayar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: _isEnough ? AppColors.surface : AppColors.signalRedTint,
                border: Border.all(
                  color: _isEnough ? AppColors.emerald : AppColors.signalRed,
                  width: 1.5,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _isEnough ? 'UANG KEMBALIAN' : 'UANG BAYAR KURANG',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                      color:
                          _isEnough ? AppColors.emerald : AppColors.signalRed,
                    ),
                  ),
                  Text(
                    AppFormatters.rupiah(_changeAmount.abs()),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color:
                          _isEnough ? AppColors.emerald : AppColors.signalRed,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                ],
              ),
            ),

            if (_errorText != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                color: AppColors.signalRedTint,
                child: Text(
                  _errorText!,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.signalRed,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 18),

            FilledButton(
              onPressed: (_isEnough && !_isSubmitting) ? _confirmPayment : null,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.signalRed,
                disabledBackgroundColor: AppColors.rule,
              ),
              child: _isSubmitting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.surface,
                      ),
                    )
                  : const Text('SELESAIKAN TRANSAKSI'),
            ),
          ],
        ),
      ),
    );
  }
}
