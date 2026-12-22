import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../models/cash_closure.dart';
import '../repositories/cash_closure_repository.dart';

class CashClosureDialog extends StatefulWidget {
  const CashClosureDialog({
    super.key,
    required this.date,
    required this.totalCashIn,
    required this.totalExpenses,
    this.existingClosure,
  });

  final DateTime date;
  final int totalCashIn;
  final int totalExpenses;
  final CashClosure? existingClosure;

  @override
  State<CashClosureDialog> createState() => _CashClosureDialogState();
}

class _CashClosureDialogState extends State<CashClosureDialog> {
  final _formKey = GlobalKey<FormState>();
  final _openingCashController = TextEditingController();
  final _countedCashController = TextEditingController();
  final _notesController = TextEditingController();
  final _repository = CashClosureRepository();
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingClosure;
    _openingCashController.text = (existing?.openingCash ?? 0).toString();
    _countedCashController.text = (existing?.countedCash ?? 0).toString();
    _notesController.text = existing?.notes ?? '';
  }

  @override
  void dispose() {
    _openingCashController.dispose();
    _countedCashController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  int get _openingCash => int.tryParse(_openingCashController.text) ?? 0;
  int get _countedCash => int.tryParse(_countedCashController.text) ?? 0;
  int get _expectedCash =>
      _openingCash + widget.totalCashIn - widget.totalExpenses;

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _isSaving) return;
    setState(() => _isSaving = true);

    try {
      final saved = await _repository.saveClosure(
        closureDate: widget.date,
        openingCash: _openingCash,
        totalCashIn: widget.totalCashIn,
        totalExpenses: widget.totalExpenses,
        countedCash: _countedCash,
        notes: _notesController.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(saved);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan penutupan kas: $e'),
          backgroundColor: AppColors.signalRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateLabel =
        DateFormat('d MMMM yyyy', 'id_ID').format(widget.date).toUpperCase();
    final difference = _countedCash - _expectedCash;

    return AlertDialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      title: const Text(
        'TUTUP KAS HARIAN',
        style: TextStyle(fontWeight: FontWeight.w900),
      ),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  dateLabel,
                  style: AppTheme.sectionLabel,
                ),
                const SizedBox(height: 16),
                _SummaryRow(
                  label: 'Kas masuk tunai',
                  value: AppFormatters.rupiah(widget.totalCashIn),
                ),
                _SummaryRow(
                  label: 'Pengeluaran',
                  value: AppFormatters.rupiah(widget.totalExpenses),
                ),
                const Divider(color: AppColors.ink),
                TextFormField(
                  controller: _openingCashController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Kas awal / saldo laci',
                    prefixText: 'Rp ',
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Kas awal wajib diisi';
                    }
                    return null;
                  },
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _countedCashController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Uang fisik dihitung',
                    prefixText: 'Rp ',
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Jumlah uang fisik wajib diisi';
                    }
                    return null;
                  },
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  color: AppColors.paper,
                  child: Column(
                    children: [
                      _SummaryRow(
                        label: 'Kas seharusnya',
                        value: AppFormatters.rupiah(_expectedCash),
                      ),
                      _SummaryRow(
                        label: 'Selisih',
                        value: AppFormatters.rupiah(difference.abs()),
                        valueColor: difference == 0
                            ? AppColors.emerald
                            : AppColors.signalRed,
                        prefix: difference > 0
                            ? '+'
                            : difference < 0
                                ? '-'
                                : '',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notesController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Catatan (opsional)',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('BATAL'),
        ),
        FilledButton(
          onPressed: _isSaving ? null : _save,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.ink,
            foregroundColor: AppColors.surface,
          ),
          child: Text(_isSaving ? 'MENYIMPAN...' : 'SIMPAN PENUTUPAN'),
        ),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.prefix = '',
  });

  final String label;
  final String value;
  final Color? valueColor;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12)),
          Text(
            '$prefix$value',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: valueColor ?? AppColors.ink,
              fontFeatures: AppTheme.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}
