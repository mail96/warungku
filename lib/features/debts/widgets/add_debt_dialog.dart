import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../models/customer_model.dart';
import '../repositories/debt_repository.dart';
import 'customer_form_dialog.dart';

class AddDebtDialog extends StatefulWidget {
  final Customer? presetCustomer;
  final DebtRepository repository;

  const AddDebtDialog({
    super.key,
    this.presetCustomer,
    required this.repository,
  });

  @override
  State<AddDebtDialog> createState() => _AddDebtDialogState();
}

class _AddDebtDialogState extends State<AddDebtDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _paidController = TextEditingController(text: '0');
  final _descriptionController = TextEditingController();

  List<Customer> _customers = [];
  Customer? _selectedCustomer;
  DateTime? _dueDate;
  bool _isLoadingCustomers = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _selectedCustomer = widget.presetCustomer;
    _loadCustomers();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _paidController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _loadCustomers() async {
    try {
      final list = await widget.repository.fetchAllCustomers();
      if (!mounted) return;
      setState(() {
        _customers = list;
        _isLoadingCustomers = false;
        if (_selectedCustomer != null) {
          // Sync with loaded list
          final found = list.where((c) => c.id == _selectedCustomer!.id);
          if (found.isNotEmpty) _selectedCustomer = found.first;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingCustomers = false);
    }
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? now.add(const Duration(days: 7)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.ink,
              onPrimary: AppColors.surface,
              surface: AppColors.surface,
              onSurface: AppColors.ink,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() => _dueDate = picked);
    }
  }

  Future<void> _quickAddNewCustomer() async {
    final created = await showDialog<Customer>(
      context: context,
      builder: (_) => CustomerFormDialog(repository: widget.repository),
    );

    if (created != null && mounted) {
      setState(() {
        _customers.insert(0, created);
        _selectedCustomer = created;
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _isSaving) return;
    if (_selectedCustomer == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih pelanggan terlebih dahulu'),
          backgroundColor: AppColors.signalRed,
        ),
      );
      return;
    }

    final amount = int.tryParse(_amountController.text) ?? 0;
    final initialPaid = int.tryParse(_paidController.text) ?? 0;

    setState(() => _isSaving = true);
    try {
      await widget.repository.createDebt(
        customerId: _selectedCustomer!.id,
        description: _descriptionController.text.trim(),
        amount: amount,
        initialPaid: initialPaid,
        dueDate: _dueDate,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mencatat kasbon: $e'),
          backgroundColor: AppColors.signalRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      titlePadding: const EdgeInsets.all(20),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      actionsPadding: const EdgeInsets.all(16),
      title: Row(
        children: [
          Container(width: 8, height: 8, color: AppColors.signalRed),
          const SizedBox(width: 8),
          Text('CATAT KASBON BARU', style: AppTheme.sectionLabel),
        ],
      ),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Informasi catatan manual
              Container(
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 12),
                color: AppColors.paper,
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline, size: 16, color: AppColors.inkSecondary),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Form ini untuk catatan buku bon manual (tidak memotong stok barang). Jika ingin stok barang terpotong otomatis, gunakan menu KASIR lalu pilih metode KASBON.',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.inkSecondary,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // 1. Pemilih Pelanggan
              if (widget.presetCustomer == null) ...[
                Row(
                  children: [
                    Expanded(
                      child: _isLoadingCustomers
                          ? const LinearProgressIndicator()
                          : DropdownButtonFormField<Customer>(
                              initialValue: _selectedCustomer,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Pilih Pelanggan *',
                              ),
                              items: _customers.map((c) {
                                return DropdownMenuItem(
                                  value: c,
                                  child: Text(
                                    c.name +
                                        (c.phone != null
                                            ? ' (${c.phone})'
                                            : ''),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              }).toList(),
                              onChanged: (val) {
                                setState(() => _selectedCustomer = val);
                              },
                              validator: (val) => val == null
                                  ? 'Pelanggan wajib dipilih'
                                  : null,
                            ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Tambah Pelanggan Baru',
                      icon: const Icon(Icons.person_add_alt_1_sharp),
                      onPressed: _quickAddNewCustomer,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
              ],

              // 2. Keterangan Belanjaan / Bon
              TextFormField(
                controller: _descriptionController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Rincian Barang / Bon *',
                  hintText: 'Contoh: Beras 5kg, Telur 1kg, Minyak 2L',
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Rincian barang/bon wajib diisi';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),

              // 3. Nominal Total Kasbon
              TextFormField(
                controller: _amountController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Total Nilai Bon (Rp) *',
                  hintText: '0',
                  prefixText: 'Rp ',
                ),
                validator: (val) {
                  final parsed = int.tryParse(val ?? '') ?? 0;
                  if (parsed <= 0) return 'Nominal harus lebih dari 0';
                  return null;
                },
              ),
              const SizedBox(height: 14),

              // 4. Pembayaran Awal / DP (Opsional)
              TextFormField(
                controller: _paidController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Uang Muka / Bayar Awal (Opsional)',
                  hintText: '0',
                  prefixText: 'Rp ',
                ),
                validator: (val) {
                  final dp = int.tryParse(val ?? '') ?? 0;
                  final total = int.tryParse(_amountController.text) ?? 0;
                  if (dp < 0) return 'DP tidak boleh negatif';
                  if (total > 0 && dp > total) {
                    return 'DP tidak boleh melebihi total nilai bon';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),

              // 5. Jatuh Tempo
              InkWell(
                onTap: _pickDueDate,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.paper,
                    border: Border.all(color: AppColors.rule),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Jatuh Tempo (Opsional)',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.inkSecondary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _dueDate == null
                                ? 'Belum ditentukan'
                                : DateFormat('EEEE, d MMM yyyy', 'id_ID')
                                    .format(_dueDate!),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                      if (_dueDate != null)
                        IconButton(
                          icon: const Icon(Icons.close_sharp, size: 18),
                          onPressed: () => setState(() => _dueDate = null),
                        )
                      else
                        const Icon(Icons.calendar_month_sharp, size: 20),
                    ],
                  ),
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
          onPressed: _isSaving ? null : _save,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.signalRed,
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
              : const Text('SIMPAN KASBON'),
        ),
      ],
    );
  }
}
