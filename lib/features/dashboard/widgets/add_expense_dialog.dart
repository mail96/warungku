import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';

class AddExpenseResult {
  final String title;
  final int amount;

  const AddExpenseResult({
    required this.title,
    required this.amount,
  });
}

class AddExpenseDialog extends StatefulWidget {
  const AddExpenseDialog({super.key});

  @override
  State<AddExpenseDialog> createState() => _AddExpenseDialogState();
}

class _AddExpenseDialogState extends State<AddExpenseDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();

  static const _quickPresets = [
    'Plastik Kresek',
    'Token Listrik',
    'Bensin Kulakan',
    'Gas / Es Batu',
  ];

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  void _selectPreset(String preset) {
    setState(() {
      _titleController.text = preset;
    });
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    final amount = int.parse(_amountController.text);
    Navigator.of(context).pop(
      AddExpenseResult(
        title: _titleController.text.trim(),
        amount: amount,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
                  Text('BIAYA OPERASIONAL WARUNG',
                      style: AppTheme.sectionLabel),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Catat\nPengeluaran.',
                style: TextStyle(
                  fontSize: 26,
                  height: 1.05,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.7,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Biaya ini akan otomatis memotong laba kotor menjadi laba bersih hari ini.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.inkSecondary,
                ),
              ),
              const SizedBox(height: 16),
              const Divider(color: AppColors.ink),
              const SizedBox(height: 16),
              Text('PILIH KATEGORI CEPAT', style: AppTheme.sectionLabel),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _quickPresets.map((preset) {
                  final active = _titleController.text.trim() == preset;
                  return InkWell(
                    onTap: () => _selectPreset(preset),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: active ? AppColors.ink : AppColors.paper,
                        border: Border.all(
                          color: active ? AppColors.ink : AppColors.rule,
                        ),
                      ),
                      child: Text(
                        preset.toUpperCase(),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: active ? AppColors.surface : AppColors.ink,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              Text('KETERANGAN PENGELUARAN *', style: AppTheme.sectionLabel),
              const SizedBox(height: 6),
              TextFormField(
                controller: _titleController,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Contoh: Beli plastik kresek ukuran sedang',
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Keterangan wajib diisi';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              Text('NOMINAL BIAYA *', style: AppTheme.sectionLabel),
              const SizedBox(height: 6),
              TextFormField(
                controller: _amountController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: AppTheme.numberMedium,
                decoration: const InputDecoration(
                  prefixText: 'Rp ',
                  hintText: '0',
                ),
                validator: (val) {
                  final parsed = int.tryParse(val ?? '');
                  if (parsed == null || parsed <= 0) {
                    return 'Masukkan nominal lebih dari 0';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 22),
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
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.signalRed,
                      ),
                      child: const Text('SIMPAN BIAYA'),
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
