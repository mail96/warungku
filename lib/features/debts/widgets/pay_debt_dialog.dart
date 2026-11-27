import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../models/debt_model.dart';
import '../repositories/debt_repository.dart';

class PayDebtDialog extends StatefulWidget {
  final CustomerDebt debt;
  final DebtRepository repository;

  const PayDebtDialog({
    super.key,
    required this.debt,
    required this.repository,
  });

  @override
  State<PayDebtDialog> createState() => _PayDebtDialogState();
}

class _PayDebtDialogState extends State<PayDebtDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  final TextEditingController _notesController = TextEditingController();
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    // Default isi nominal ke sisa hutang penuh (bayar lunas)
    _amountController = TextEditingController(
      text: widget.debt.remainingAmount.toString(),
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  int get _enteredAmount => int.tryParse(_amountController.text) ?? 0;

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _isSaving) return;

    setState(() => _isSaving = true);
    try {
      await widget.repository.recordPayment(
        debt: widget.debt,
        paymentAmount: _enteredAmount,
        notes: _notesController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mencatat pembayaran: $e'),
          backgroundColor: AppColors.signalRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final remaining = widget.debt.remainingAmount;

    return AlertDialog(
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      titlePadding: const EdgeInsets.all(20),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      actionsPadding: const EdgeInsets.all(16),
      title: Row(
        children: [
          Container(width: 8, height: 8, color: AppColors.emerald),
          const SizedBox(width: 8),
          Text('BAYAR / CICIL KASBON', style: AppTheme.sectionLabel),
        ],
      ),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                color: AppColors.paper,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.debt.description,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Sisa yang harus dibayar:',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.inkSecondary,
                          ),
                        ),
                        Text(
                          AppFormatters.rupiah(remaining),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.signalRed,
                            fontSize: 14,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amountController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Nominal Bayar (Rp) *',
                  hintText: '0',
                  prefixText: 'Rp ',
                ),
                validator: (val) {
                  final parsed = int.tryParse(val ?? '') ?? 0;
                  if (parsed <= 0) return 'Nominal harus lebih dari 0';
                  if (parsed > remaining) {
                    return 'Tidak boleh melebihi sisa kasbon (${AppFormatters.rupiah(remaining)})';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [
                  ActionChip(
                    label: Text('Lunas (${AppFormatters.rupiah(remaining)})'),
                    onPressed: () {
                      setState(() {
                        _amountController.text = remaining.toString();
                      });
                    },
                  ),
                  if (remaining > 10000)
                    ActionChip(
                      label: const Text('10.000'),
                      onPressed: () {
                        setState(() => _amountController.text = '10000');
                      },
                    ),
                  if (remaining > 20000)
                    ActionChip(
                      label: const Text('20.000'),
                      onPressed: () {
                        setState(() => _amountController.text = '20000');
                      },
                    ),
                  if (remaining > 50000)
                    ActionChip(
                      label: const Text('50.000'),
                      onPressed: () {
                        setState(() => _amountController.text = '50000');
                      },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _notesController,
                decoration: const InputDecoration(
                  labelText: 'Catatan (Opsional)',
                  hintText: 'Contoh: Titip lewat tetangga / tunai',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('BATAL'),
        ),
        FilledButton(
          onPressed: _isSaving ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.emerald,
            minimumSize: const Size(120, 44),
          ),
          child: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.surface,
                  ),
                )
              : const Text('CATAT BAYAR'),
        ),
      ],
    );
  }
}
