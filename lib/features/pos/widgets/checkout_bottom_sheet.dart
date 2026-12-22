import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../debts/models/customer_model.dart';
import '../../debts/repositories/debt_repository.dart';
import '../../debts/widgets/customer_form_dialog.dart';
import '../providers/cart_provider.dart';

enum _PaymentMode { cash, kasbon }

class CheckoutBottomSheet extends StatefulWidget {
  final CartProvider cart;

  const CheckoutBottomSheet({super.key, required this.cart});

  @override
  State<CheckoutBottomSheet> createState() => _CheckoutBottomSheetState();
}

class _CheckoutBottomSheetState extends State<CheckoutBottomSheet> {
  final DebtRepository _debtRepo = DebtRepository();

  _PaymentMode _mode = _PaymentMode.cash;
  final TextEditingController _paymentController = TextEditingController();
  final TextEditingController _dpController = TextEditingController(text: '0');

  List<Customer> _customers = [];
  Customer? _selectedCustomer;
  DateTime? _dueDate;
  bool _isLoadingCustomers = false;

  bool _isSubmitting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _paymentController.text = widget.cart.totalAmount.toString();
  }

  @override
  void dispose() {
    _paymentController.dispose();
    _dpController.dispose();
    super.dispose();
  }

  int get _paymentAmount => int.tryParse(_paymentController.text) ?? 0;
  int get _dpAmount => int.tryParse(_dpController.text) ?? 0;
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

  Future<void> _loadCustomers() async {
    setState(() => _isLoadingCustomers = true);
    try {
      final list = await _debtRepo.fetchAllCustomers();
      if (!mounted) return;
      setState(() {
        _customers = list;
        _isLoadingCustomers = false;
        if (list.isNotEmpty && _selectedCustomer == null) {
          _selectedCustomer = list.first;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingCustomers = false);
    }
  }

  Future<void> _quickAddNewCustomer() async {
    final created = await showDialog<Customer>(
      context: context,
      builder: (_) => CustomerFormDialog(repository: _debtRepo),
    );

    if (created != null && mounted) {
      setState(() {
        _customers.insert(0, created);
        _selectedCustomer = created;
      });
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

  Future<void> _confirmPayment() async {
    if (_isSubmitting) return;

    if (_mode == _PaymentMode.cash) {
      if (!_isEnough) return;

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
    } else {
      // Mode Kasbon
      if (_selectedCustomer == null) {
        setState(() => _errorText = 'Pilih pelanggan yang berhutang');
        return;
      }
      if (_dpAmount > _totalAmount) {
        setState(
            () => _errorText = 'Nominal DP tidak boleh melebihi total belanja');
        return;
      }

      // Snapshot data keranjang SEBELUM checkout dijalankan (karena submitCheckout akan mengosongkan keranjang)
      final totalToBill = _totalAmount;
      final dpToPay = _dpAmount;
      final itemsSummary = widget.cart.items
          .map((e) => '${e.product.name} (${e.qty} ${e.unitLabel})')
          .join(', ');

      final desc = itemsSummary.isNotEmpty
          ? 'Kasir POS: $itemsSummary'
          : 'Belanja Kasir POS';

      setState(() {
        _isSubmitting = true;
        _errorText = null;
      });

      try {
        // 1. Potong stok & catat transaksi penjualan di DB
        final rawReceipt = await widget.cart.submitCheckout(
          paymentAmount: totalToBill,
        );

        // 2. Catat hutang ke tabel customer_debts
        await _debtRepo.createDebt(
          customerId: _selectedCustomer!.id,
          description: desc,
          amount: totalToBill,
          initialPaid: dpToPay,
          transactionId: rawReceipt.transactionId,
          dueDate: _dueDate,
        );

        final receipt = CheckoutReceipt(
          transactionId: rawReceipt.transactionId,
          totalAmount: rawReceipt.totalAmount,
          totalProfit: rawReceipt.totalProfit,
          paymentAmount: dpToPay,
          changeAmount: 0,
          totalItems: rawReceipt.totalItems,
          isKasbon: true,
          customerName: _selectedCustomer!.name,
          remainingDebt: totalToBill - dpToPay,
        );

        if (!mounted) return;
        Navigator.of(context).pop(receipt);
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _errorText = 'Gagal mencatat kasbon: $e';
          _isSubmitting = false;
        });
      }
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
                      color: _mode == _PaymentMode.cash
                          ? AppColors.emerald
                          : AppColors.signalRed,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _mode == _PaymentMode.cash
                          ? 'PEMBAYARAN TUNAI'
                          : 'KASBON / BON PELANGGAN',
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

            // Tab Pemilih Metode: TUNAI vs KASBON
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() {
                      _mode = _PaymentMode.cash;
                      _errorText = null;
                    }),
                    child: Container(
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _mode == _PaymentMode.cash
                            ? AppColors.ink
                            : AppColors.surface,
                        border: Border.all(color: AppColors.ink),
                      ),
                      child: Text(
                        'TUNAI (CASH)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _mode == _PaymentMode.cash
                              ? AppColors.surface
                              : AppColors.ink,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        _mode = _PaymentMode.kasbon;
                        _errorText = null;
                      });
                      if (_customers.isEmpty) {
                        _loadCustomers();
                      }
                    },
                    child: Container(
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _mode == _PaymentMode.kasbon
                            ? AppColors.signalRed
                            : AppColors.surface,
                        border: Border.all(
                          color: _mode == _PaymentMode.kasbon
                              ? AppColors.signalRed
                              : AppColors.ink,
                        ),
                      ),
                      child: Text(
                        'KASBON / BON',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _mode == _PaymentMode.kasbon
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
                      Text('TOTAL BELANJA', style: AppTheme.sectionLabel),
                      const SizedBox(height: 2),
                      Text(
                        '${widget.cart.totalQty} barang (${widget.cart.totalUniqueItems} jenis)',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    AppFormatters.rupiah(_totalAmount),
                    style: AppTheme.numberLarge.copyWith(
                      color: AppColors.ink,
                      fontSize: 22,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            if (_mode == _PaymentMode.cash) ...[
              // === TAMPILAN TUNAI ===
              TextField(
                controller: _paymentController,
                keyboardType: TextInputType.number,
                autofocus: true,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() => _errorText = null),
                decoration: const InputDecoration(
                  labelText: 'Nominal Uang Diterima (Rp) *',
                  hintText: '0',
                  prefixText: 'Rp ',
                ),
              ),
              const SizedBox(height: 10),

              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: quickOptions.map((opt) {
                  final isPas = opt == _totalAmount;
                  final isSelected = opt == _paymentAmount;

                  return InkWell(
                    onTap: () => _selectCash(opt),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected ? AppColors.ink : AppColors.surface,
                        border: Border.all(color: AppColors.ink),
                      ),
                      child: Text(
                        isPas
                            ? 'UANG PAS'
                            : AppFormatters.rupiah(opt)
                                .replaceAll('Rp', '')
                                .trim(),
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

              // Rincian Kembalian Tunai
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color:
                      _isEnough ? AppColors.surface : AppColors.signalRedTint,
                  border: Border.all(
                    color: _isEnough ? AppColors.rule : AppColors.signalRed,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _isEnough ? 'KEMBALIAN' : 'KURANG BAYAR',
                      style: AppTheme.sectionLabel.copyWith(
                        color: _isEnough
                            ? AppColors.inkSecondary
                            : AppColors.signalRed,
                      ),
                    ),
                    Text(
                      _isEnough
                          ? AppFormatters.rupiah(_changeAmount)
                          : '-${AppFormatters.rupiah(_totalAmount - _paymentAmount)}',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color:
                            _isEnough ? AppColors.emerald : AppColors.signalRed,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              // === TAMPILAN KASBON ===
              Row(
                children: [
                  Expanded(
                    child: _isLoadingCustomers
                        ? const LinearProgressIndicator()
                        : DropdownButtonFormField<Customer>(
                            value: _selectedCustomer,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Pilih Pelanggan Kasbon *',
                            ),
                            items: _customers.map((c) {
                              return DropdownMenuItem(
                                value: c,
                                child: Text(
                                  c.name +
                                      (c.phone != null ? ' (${c.phone})' : ''),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }).toList(),
                            onChanged: (val) {
                              setState(() {
                                _selectedCustomer = val;
                                _errorText = null;
                              });
                            },
                          ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Tambah Pelanggan Baru',
                    icon: const Icon(Icons.person_add_sharp),
                    onPressed: _quickAddNewCustomer,
                  ),
                ],
              ),
              const SizedBox(height: 14),

              TextField(
                controller: _dpController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() => _errorText = null),
                decoration: const InputDecoration(
                  labelText: 'Uang Muka / DP Sekarang (Rp)',
                  hintText: '0',
                  prefixText: 'Rp ',
                  helperText:
                      'Jika pelanggan belum bayar sama sekali, biarkan 0.',
                ),
              ),
              const SizedBox(height: 10),

              // Rincian Sisa Kasbon
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.signalRedTint,
                  border: Border.all(color: AppColors.signalRed),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('SISA MASUK BUKU BON',
                        style: AppTheme.sectionLabel),
                    Text(
                      AppFormatters.rupiah(
                        (_totalAmount - _dpAmount).clamp(0, _totalAmount),
                      ),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.signalRed,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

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

            if (_errorText != null) ...[
              const SizedBox(height: 12),
              Text(
                _errorText!,
                style: const TextStyle(
                  color: AppColors.signalRed,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],

            const SizedBox(height: 16),

            // Tombol Konfirmasi Selesai
            FilledButton(
              onPressed: _isSubmitting
                  ? null
                  : (_mode == _PaymentMode.cash
                      ? (_isEnough ? _confirmPayment : null)
                      : (_selectedCustomer != null ? _confirmPayment : null)),
              style: FilledButton.styleFrom(
                backgroundColor: _mode == _PaymentMode.cash
                    ? AppColors.signalRed
                    : AppColors.ink,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: _isSubmitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.surface,
                      ),
                    )
                  : Text(
                      _mode == _PaymentMode.cash
                          ? 'SELESAIKAN PEMBAYARAN TUNAI'
                          : 'SIMPAN KASBON PELANGGAN',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
