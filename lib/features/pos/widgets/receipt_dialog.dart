import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../providers/cart_provider.dart';

class ReceiptDialog extends StatelessWidget {
  final CheckoutReceipt receipt;

  const ReceiptDialog({super.key, required this.receipt});

  @override
  Widget build(BuildContext context) {
    final shortCode = receipt.transactionId.substring(0, 8).toUpperCase();
    final isKasbon = receipt.isKasbon;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  color: isKasbon ? AppColors.signalRed : AppColors.emerald,
                ),
                const SizedBox(width: 8),
                Text(
                  'TRANSAKSI TERCATAT • #$shortCode',
                  style: AppTheme.sectionLabel,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              isKasbon
                  ? 'Kasbon\nTercatat.'
                  : 'Pembayaran\nBerhasil.',
              style: const TextStyle(
                fontSize: 28,
                height: 1.05,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.8,
              ),
            ),
            const SizedBox(height: 16),
            const Divider(color: AppColors.ink, thickness: 1.5),
            const SizedBox(height: 14),

            _ReceiptRow(
              label: 'Total Belanja (${receipt.totalItems} item)',
              value: AppFormatters.rupiah(receipt.totalAmount),
            ),
            const SizedBox(height: 8),

            if (isKasbon) ...[
              _ReceiptRow(
                label: 'Nama Pelanggan',
                value: receipt.customerName ?? 'Pelanggan',
              ),
              const SizedBox(height: 8),
              _ReceiptRow(
                label: 'Uang Muka / DP',
                value: AppFormatters.rupiah(receipt.paymentAmount),
              ),
              const SizedBox(height: 14),
              const Divider(color: AppColors.rule),
              const SizedBox(height: 14),

              // Sorotan Sisa Kasbon
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.signalRedTint,
                  border: Border.all(color: AppColors.signalRed),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('SISA KASBON', style: AppTheme.sectionLabel),
                    Text(
                      AppFormatters.rupiah(
                        receipt.remainingDebt ??
                            (receipt.totalAmount - receipt.paymentAmount),
                      ),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.signalRed,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              _ReceiptRow(
                label: 'Tunai Diterima',
                value: AppFormatters.rupiah(receipt.paymentAmount),
              ),
              const SizedBox(height: 14),
              const Divider(color: AppColors.rule),
              const SizedBox(height: 14),

              // Sorotan Kembalian
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.paper,
                  border: Border.all(color: AppColors.ink),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('KEMBALIAN', style: AppTheme.sectionLabel),
                    Text(
                      AppFormatters.rupiah(receipt.changeAmount),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.emerald,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 10),
            Text(
              'Laba kotor transaksi ini: +${AppFormatters.rupiah(receipt.totalProfit)}',
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.inkSecondary,
                fontFeatures: AppTheme.tabularFigures,
              ),
            ),
            const SizedBox(height: 20),

            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('TRANSAKSI BARU'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  final String label;
  final String value;

  const _ReceiptRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.inkSecondary,
          ),
        ),
        Text(
          value,
          style: AppTheme.numberMedium,
        ),
      ],
    );
  }
}
