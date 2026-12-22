import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../models/customer_model.dart';
import '../models/debt_model.dart';
import '../repositories/debt_repository.dart';
import '../widgets/add_debt_dialog.dart';
import '../widgets/customer_form_dialog.dart';
import '../widgets/pay_debt_dialog.dart';
import '../../store/store_access_scope.dart';

class CustomerDebtDetailScreen extends StatefulWidget {
  final Customer customer;
  final DebtRepository repository;

  const CustomerDebtDetailScreen({
    super.key,
    required this.customer,
    required this.repository,
  });

  @override
  State<CustomerDebtDetailScreen> createState() =>
      _CustomerDebtDetailScreenState();
}

class _CustomerDebtDetailScreenState extends State<CustomerDebtDetailScreen> {
  late Customer _currentCustomer;
  List<CustomerDebt> _debts = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _currentCustomer = widget.customer;
    _loadDebts();
  }

  Future<void> _loadDebts() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final list =
          await widget.repository.fetchCustomerDebts(_currentCustomer.id);
      if (!mounted) return;
      setState(() {
        _debts = list;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Gagal memuat catatan kasbon pelanggan.';
        _isLoading = false;
      });
    }
  }

  int get _totalDebt => _debts
      .where((debt) => !debt.isCancelled)
      .fold(0, (sum, d) => sum + d.amount);
  int get _totalPaid => _debts
      .where((debt) => !debt.isCancelled)
      .fold(0, (sum, d) => sum + d.paidAmount);
  int get _totalRemaining => _totalDebt - _totalPaid;

  void _copyWhatsAppReminder() {
    final remaining = _totalRemaining;
    final unpaidItems =
        _debts.where((d) => !d.isPaid && !d.isCancelled).toList();

    final buffer = StringBuffer();
    buffer.writeln('Halo ${_currentCustomer.name},');
    buffer.writeln(
        'Salam dari Warung. Mengingatkan rincian catatan bon belanja:');
    buffer.writeln('--------------------------------');

    for (int i = 0; i < unpaidItems.length; i++) {
      final item = unpaidItems[i];
      final dateStr = DateFormat('d MMM yyyy', 'id_ID').format(item.createdAt);
      buffer.writeln('${i + 1}. $dateStr: ${item.description}');
      buffer.writeln(
        '   Total: ${AppFormatters.rupiah(item.amount)} (Sisa: ${AppFormatters.rupiah(item.remainingAmount)})',
      );
    }

    buffer.writeln('--------------------------------');
    buffer.writeln('TOTAL SISA KASBON: ${AppFormatters.rupiah(remaining)}');
    buffer.writeln('\nTerima kasih banyak atas kerjasamanya ya 🙏');

    Clipboard.setData(ClipboardData(text: buffer.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Pesan rincian bon disalin ke clipboard! Siap ditempel ke WhatsApp.',
        ),
      ),
    );
  }

  Future<void> _openAddDebt() async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => AddDebtDialog(
        presetCustomer: _currentCustomer,
        repository: widget.repository,
      ),
    );

    if (changed == true) {
      await _loadDebts();
    }
  }

  Future<void> _openPayDebt(CustomerDebt debt) async {
    final paid = await showDialog<bool>(
      context: context,
      builder: (_) => PayDebtDialog(
        debt: debt,
        repository: widget.repository,
      ),
    );

    if (paid == true) {
      await _loadDebts();
    }
  }

  Future<void> _viewPaymentHistory(CustomerDebt debt) async {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      builder: (ctx) {
        return FutureBuilder<List<DebtPayment>>(
          future: widget.repository.fetchDebtPayments(debt.id),
          builder: (context, snapshot) {
            final payments = snapshot.data ?? [];
            final isLoading =
                snapshot.connectionState == ConnectionState.waiting;

            return Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.ink, width: 2)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('RIWAYAT PEMBAYARAN BON',
                          style: AppTheme.sectionLabel),
                      IconButton(
                        icon: const Icon(Icons.close_sharp),
                        onPressed: () => Navigator.of(ctx).pop(),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                  const Divider(color: AppColors.ink),
                  Text(
                    debt.description,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  if (isLoading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (payments.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        'Belum ada riwayat pembayaran / cicilan untuk bon ini.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.inkSecondary),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 250),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: payments.length,
                        separatorBuilder: (_, __) =>
                            const Divider(color: AppColors.rule),
                        itemBuilder: (_, idx) {
                          final p = payments[idx];
                          final timeStr =
                              DateFormat('d MMM yyyy, HH:mm', 'id_ID')
                                  .format(p.createdAt);
                          return Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    timeStr,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.inkSecondary,
                                    ),
                                  ),
                                  if (p.notes != null && p.notes!.isNotEmpty)
                                    Text(
                                      p.notes!,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                ],
                              ),
                              Text(
                                '+${AppFormatters.rupiah(p.amount)}',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.emerald,
                                  fontFeatures: AppTheme.tabularFigures,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _editCustomer() async {
    final updated = await showDialog<Customer>(
      context: context,
      builder: (_) => CustomerFormDialog(
        existingCustomer: _currentCustomer,
        repository: widget.repository,
      ),
    );

    if (updated != null && mounted) {
      setState(() => _currentCustomer = updated);
    }
  }

  Future<void> _confirmDeleteCustomer() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Data Pelanggan?'),
        content: Text(
          'Hapus "${_currentCustomer.name}"? Semua riwayat kasbonnya juga akan terhapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('BATAL'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.signalRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('HAPUS'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await widget.repository.deleteCustomer(_currentCustomer.id);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menghapus pelanggan: $e'),
          backgroundColor: AppColors.signalRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOwner = StoreAccessScope.of(context).isOwner;
    final remaining = _totalRemaining;
    final hasDebt = remaining > 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _currentCustomer.name.toUpperCase(),
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (isOwner)
            IconButton(
              tooltip: 'Edit Pelanggan',
              icon: const Icon(Icons.edit_sharp),
              onPressed: _editCustomer,
            ),
          if (isOwner)
            IconButton(
              tooltip: 'Hapus Pelanggan',
              icon: const Icon(Icons.delete_outline_sharp),
              onPressed: _confirmDeleteCustomer,
            ),
        ],
      ),
      body: Column(
        children: [
          // 1. Profil & Kontak
          Container(
            color: AppColors.surface,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.phone_iphone_sharp,
                              size: 14, color: AppColors.inkSecondary),
                          const SizedBox(width: 4),
                          Text(
                            _currentCustomer.phone?.isNotEmpty == true
                                ? _currentCustomer.phone!
                                : 'Tidak ada nomor HP',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      if (_currentCustomer.address?.isNotEmpty == true) ...[
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            const Icon(Icons.location_on_outlined,
                                size: 14, color: AppColors.inkSecondary),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                _currentCustomer.address!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.inkSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (hasDebt)
                  OutlinedButton.icon(
                    onPressed: _copyWhatsAppReminder,
                    icon: const Icon(Icons.copy_sharp, size: 16),
                    label: const Text('SALIN BON WA'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.ink,
                      side: const BorderSide(color: AppColors.ink),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(color: AppColors.ink, thickness: 1),

          // 2. Banner Sisa Kasbon
          Container(
            color: hasDebt ? AppColors.signalRedTint : AppColors.surface,
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hasDebt ? 'TOTAL SISA KASBON' : 'STATUS KASBON',
                        style: AppTheme.sectionLabel.copyWith(
                          color:
                              hasDebt ? AppColors.signalRed : AppColors.emerald,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          hasDebt
                              ? AppFormatters.rupiah(remaining)
                              : 'LUNAS SEMPURNA',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: hasDebt
                                ? AppColors.signalRed
                                : AppColors.emerald,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Total Bon: ${AppFormatters.rupiah(_totalDebt)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.inkSecondary,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Terbayar: ${AppFormatters.rupiah(_totalPaid)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.emerald,
                        fontWeight: FontWeight.w700,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(color: AppColors.ink, thickness: 1),

          // 3. Daftar Riwayat Kasbon
          Expanded(child: _buildDebtList()),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'customer_debt_add',
        onPressed: _openAddDebt,
        backgroundColor: AppColors.signalRed,
        foregroundColor: AppColors.surface,
        elevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        icon: const Icon(Icons.add_sharp),
        label: const Text(
          'TAMBAH BON',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
    );
  }

  Widget _buildDebtList() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_errorMessage!,
                style: const TextStyle(color: AppColors.signalRed)),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _loadDebts,
              child: const Text('MUAT ULANG'),
            ),
          ],
        ),
      );
    }

    if (_debts.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Belum ada catatan bon/kasbon untuk pelanggan ini.\nTekan tombol "+ TAMBAH BON" di bawah.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.inkSecondary),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadDebts,
      color: AppColors.ink,
      child: ListView.separated(
        padding: const EdgeInsets.only(bottom: 84),
        itemCount: _debts.length,
        separatorBuilder: (_, __) => const Divider(color: AppColors.rule),
        itemBuilder: (context, index) {
          final debt = _debts[index];
          final dateStr =
              DateFormat('d MMM yyyy, HH:mm', 'id_ID').format(debt.createdAt);
          final dueDateStr = debt.dueDate != null
              ? DateFormat('d MMM yyyy', 'id_ID').format(debt.dueDate!)
              : null;

          return Container(
            color: debt.isPaid ? AppColors.surface : AppColors.paper,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      dateStr,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.inkSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    _DebtStatusBadge(debt: debt),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  debt.description,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (dueDateStr != null) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.event_outlined,
                          size: 13, color: AppColors.inkSecondary),
                      const SizedBox(width: 4),
                      Text(
                        'Jatuh tempo: $dueDateStr',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Total: ${AppFormatters.rupiah(debt.amount)} • Terbayar: ${AppFormatters.rupiah(debt.paidAmount)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.inkSecondary,
                              fontFeatures: AppTheme.tabularFigures,
                            ),
                          ),
                          if (!debt.isPaid && !debt.isCancelled)
                            Text(
                              'Sisa: ${AppFormatters.rupiah(debt.remainingAmount)}',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppColors.signalRed,
                                fontFeatures: AppTheme.tabularFigures,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (debt.paidAmount > 0)
                          IconButton(
                            tooltip: 'Lihat Riwayat Bayar',
                            icon: const Icon(Icons.history_sharp, size: 20),
                            onPressed: () => _viewPaymentHistory(debt),
                          ),
                        if (!debt.isPaid)
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.emerald,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              minimumSize: const Size(80, 36),
                            ),
                            onPressed: () => _openPayDebt(debt),
                            child: const Text(
                              'BAYAR',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DebtStatusBadge extends StatelessWidget {
  final CustomerDebt debt;

  const _DebtStatusBadge({required this.debt});

  @override
  Widget build(BuildContext context) {
    if (debt.isCancelled) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.paper,
          border: Border.all(color: AppColors.inkSecondary),
        ),
        child: const Text(
          'DIBATALKAN',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: AppColors.inkSecondary,
          ),
        ),
      );
    }

    if (debt.isPaid) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.emeraldTint,
          border: Border.all(color: AppColors.emerald),
        ),
        child: const Text(
          'LUNAS',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: AppColors.emerald,
          ),
        ),
      );
    }

    if (debt.isPartial) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.paper,
          border: Border.all(color: AppColors.signalRed),
        ),
        child: const Text(
          'DICICIL',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: AppColors.signalRed,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.signalRedTint,
        border: Border.all(color: AppColors.signalRed),
      ),
      child: const Text(
        'BELUM BAYAR',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: AppColors.signalRed,
        ),
      ),
    );
  }
}
