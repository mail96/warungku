import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../models/dashboard_models.dart';
import '../repositories/dashboard_repository.dart';
import '../repositories/expense_repository.dart';
import '../widgets/add_expense_dialog.dart';

enum _LedgerTab { transactions, expenses }

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final DashboardRepository _dashboardRepo = DashboardRepository();
  final ExpenseRepository _expenseRepo = ExpenseRepository();

  late DateTime _selectedDate;
  DailySummary? _summary;
  bool _isLoading = true;
  String? _errorMessage;
  _LedgerTab _activeTab = _LedgerTab.transactions;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
    _loadSummary();
  }

  bool get _isToday {
    final now = DateTime.now();
    return _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
  }

  Future<void> _loadSummary() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final data = await _dashboardRepo.fetchDailySummary(_selectedDate);
      if (!mounted) return;
      setState(() {
        _summary = data;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Gagal memuat laporan keuangan. Periksa koneksi internet.';
        _isLoading = false;
      });
    }
  }

  void _changeDate(int deltaDays) {
    final candidate = _selectedDate.add(Duration(days: deltaDays));
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (candidate.isAfter(today)) return;

    setState(() {
      _selectedDate = candidate;
    });
    _loadSummary();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2024, 1, 1),
      lastDate: today,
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

    if (picked == null) return;
    setState(() {
      _selectedDate = DateTime(picked.year, picked.month, picked.day);
    });
    await _loadSummary();
  }

  Future<void> _openAddExpense() async {
    final result = await showDialog<AddExpenseResult>(
      context: context,
      builder: (_) => const AddExpenseDialog(),
    );

    if (result == null) return;

    try {
      await _expenseRepo.addExpense(
        title: result.title,
        amount: result.amount,
        customDate: _selectedDate,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Pengeluaran "${result.title}" (${AppFormatters.rupiah(result.amount)}) dicatat.',
          ),
        ),
      );
      setState(() => _activeTab = _LedgerTab.expenses);
      await _loadSummary();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mencatat pengeluaran: $e'),
          backgroundColor: AppColors.signalRed,
        ),
      );
    }
  }

  Future<void> _confirmDeleteExpense(ExpenseItem expense) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Hapus Catatan Pengeluaran?',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Text(
          'Hapus "${expense.title}" senilai ${AppFormatters.rupiah(expense.amount)}? Laba bersih akan dihitung ulang.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('BATAL'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.signalRed,
              minimumSize: const Size(110, 44),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('HAPUS'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await _expenseRepo.deleteExpense(expense.id);
      if (!mounted) return;
      await _loadSummary();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menghapus pengeluaran: $e'),
          backgroundColor: AppColors.signalRed,
        ),
      );
    }
  }

  void _showTransactionDetail(DailyTransaction tx) {
    final shortCode = tx.id.substring(0, 8).toUpperCase();
    final timeStr = DateFormat('HH:mm', 'id_ID').format(tx.createdAt);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: AppColors.ink, width: 2),
          ),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'STRUK #$shortCode • PUKUL $timeStr',
                  style: AppTheme.sectionLabel,
                ),
                IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close_sharp, color: AppColors.ink),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(color: AppColors.ink),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: tx.items.length,
                separatorBuilder: (_, __) =>
                    const Divider(color: AppColors.rule),
                itemBuilder: (_, index) {
                  final item = tx.items[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.productName,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${item.qty} ${item.unit} × ${AppFormatters.rupiah(item.sellPriceAtSale)} (Modal: ${AppFormatters.rupiah(item.buyPriceAtSale)})',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.inkSecondary,
                                  fontFeatures: AppTheme.tabularFigures,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              AppFormatters.rupiah(item.subtotalSell),
                              style:
                                  AppTheme.numberMedium.copyWith(fontSize: 13),
                            ),
                            Text(
                              'Laba: +${AppFormatters.rupiah(item.subtotalProfit)}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.emerald,
                                fontFeatures: AppTheme.tabularFigures,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const Divider(color: AppColors.ink, thickness: 1.5),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Total Omzet Struk', style: TextStyle(fontSize: 13)),
                Text(
                  AppFormatters.rupiah(tx.totalAmount),
                  style: AppTheme.numberMedium,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Total Modal (HPP)', style: TextStyle(fontSize: 13)),
                Text(
                  AppFormatters.rupiah(tx.totalCost),
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.inkSecondary,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Laba Kotor Struk',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                Text(
                  '+${AppFormatters.rupiah(tx.totalProfit)}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.emerald,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final formattedDate = DateFormat('EEEE, d MMM yyyy', 'id_ID')
        .format(_selectedDate)
        .toUpperCase();

    return Scaffold(
      body: Column(
        children: [
          // 1. Bilah Navigasi Tanggal Editorial
          Container(
            color: AppColors.surface,
            height: 48,
            child: Row(
              children: [
                InkWell(
                  onTap: () => _changeDate(-1),
                  child: const SizedBox(
                    width: 48,
                    height: 48,
                    child: Icon(Icons.chevron_left_sharp, color: AppColors.ink),
                  ),
                ),
                const VerticalDivider(width: 1, color: AppColors.rule),
                Expanded(
                  child: InkWell(
                    onTap: _pickDate,
                    child: Center(
                      child: Text(
                        _isToday ? '$formattedDate • HARI INI' : formattedDate,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.0,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                  ),
                ),
                const VerticalDivider(width: 1, color: AppColors.rule),
                InkWell(
                  onTap: _isToday ? null : () => _changeDate(1),
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Icon(
                      Icons.chevron_right_sharp,
                      color: _isToday ? AppColors.rule : AppColors.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(color: AppColors.ink, thickness: 1),

          // 2. Konten Utama
          Expanded(
            child: _buildBody(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddExpense,
        backgroundColor: AppColors.signalRed,
        foregroundColor: AppColors.surface,
        elevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        icon: const Icon(Icons.remove_circle_outline_sharp),
        label: const Text(
          'CATAT BIAYA',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.ink),
      );
    }

    if (_errorMessage != null || _summary == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _errorMessage ?? 'Terjadi kesalahan memuat data.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.signalRed),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: _loadSummary,
                child: const Text('MUAT ULANG LAPORAN'),
              ),
            ],
          ),
        ),
      );
    }

    final summary = _summary!;
    final isLoss = summary.isNetLoss;

    return RefreshIndicator(
      color: AppColors.ink,
      onRefresh: _loadSummary,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 88),
        children: [
          // Kartu Sorotan Utama: Laba Bersih Harian
          Container(
            color: isLoss ? AppColors.signalRedTint : AppColors.surface,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          color:
                              isLoss ? AppColors.signalRed : AppColors.emerald,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isLoss ? 'RUGI BERSIH HARIAN' : 'LABA BERSIH HARIAN',
                          style: AppTheme.sectionLabel.copyWith(
                            color: isLoss
                                ? AppColors.signalRed
                                : AppColors.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '${summary.transactionCount} TRANSAKSI',
                      style: AppTheme.sectionLabel.copyWith(
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  isLoss
                      ? '-${AppFormatters.rupiah(summary.netProfit.abs())}'
                      : AppFormatters.rupiah(summary.netProfit),
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.0,
                    color: isLoss ? AppColors.signalRed : AppColors.emerald,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Rumus: Laba Kotor (${AppFormatters.rupiah(summary.totalGrossProfit)}) − Operasional (${AppFormatters.rupiah(summary.totalExpenses)})',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.inkSecondary,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ],
            ),
          ),
          const Divider(color: AppColors.ink, thickness: 1),

          // Grid 3 Kolom: Omzet | Modal (HPP) | Operasional
          Container(
            color: AppColors.surface,
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: _MetricCell(
                      label: 'OMZET',
                      value: AppFormatters.rupiah(summary.totalOmzet),
                      valueColor: AppColors.ink,
                    ),
                  ),
                  const VerticalDivider(width: 1, color: AppColors.rule),
                  Expanded(
                    child: _MetricCell(
                      label: 'MODAL (HPP)',
                      value: AppFormatters.rupiah(summary.totalHpp),
                      valueColor: AppColors.inkSecondary,
                    ),
                  ),
                  const VerticalDivider(width: 1, color: AppColors.rule),
                  Expanded(
                    child: _MetricCell(
                      label: 'BIAYA OPS',
                      value: AppFormatters.rupiah(summary.totalExpenses),
                      valueColor: summary.totalExpenses > 0
                          ? AppColors.signalRed
                          : AppColors.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(color: AppColors.ink, thickness: 1),

          // Tab Pemilih Buku Kas: Penjualan vs Pengeluaran
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: _LedgerTabButton(
                    label: 'PENJUALAN (${summary.transactions.length})',
                    selected: _activeTab == _LedgerTab.transactions,
                    onTap: () =>
                        setState(() => _activeTab = _LedgerTab.transactions),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _LedgerTabButton(
                    label: 'PENGELUARAN (${summary.expenses.length})',
                    selected: _activeTab == _LedgerTab.expenses,
                    onTap: () =>
                        setState(() => _activeTab = _LedgerTab.expenses),
                  ),
                ),
              ],
            ),
          ),
          const Divider(color: AppColors.ink, thickness: 1),

          // Daftar Riwayat Berdasarkan Tab Aktif
          if (_activeTab == _LedgerTab.transactions)
            _buildTransactionList(summary.transactions)
          else
            _buildExpenseList(summary.expenses),
        ],
      ),
    );
  }

  Widget _buildTransactionList(List<DailyTransaction> transactions) {
    if (transactions.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 24, vertical: 36),
        child: Column(
          children: [
            Text(
              'BELUM ADA PENJUALAN',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Transaksi yang diselesaikan di tab KASIR pada tanggal ini akan otomatis muncul di sini.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: AppColors.inkSecondary,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: transactions.length,
      separatorBuilder: (_, __) => const Divider(color: AppColors.rule),
      itemBuilder: (context, index) {
        final tx = transactions[index];
        final timeStr = DateFormat('HH:mm', 'id_ID').format(tx.createdAt);
        final shortCode = tx.id.substring(0, 6).toUpperCase();
        final itemSummary =
            tx.items.map((e) => '${e.productName} (${e.qty})').join(', ');

        return InkWell(
          onTap: () => _showTransactionDetail(tx),
          child: Container(
            color: AppColors.surface,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 54,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        timeStr,
                        style: AppTheme.numberMedium.copyWith(fontSize: 14),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '#$shortCode',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.inkSecondary,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        itemSummary.isEmpty
                            ? '${tx.totalQty} item terjual'
                            : itemSummary,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Modal: ${AppFormatters.rupiah(tx.totalCost)} • Ketuk untuk rincian',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.inkSecondary,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      AppFormatters.rupiah(tx.totalAmount),
                      style: AppTheme.numberMedium.copyWith(fontSize: 14),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '+${AppFormatters.rupiah(tx.totalProfit)}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.emerald,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildExpenseList(List<ExpenseItem> expenses) {
    if (expenses.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 24, vertical: 36),
        child: Column(
          children: [
            Text(
              'TIDAK ADA PENGELUARAN',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Tekan tombol "- CATAT BIAYA" di pojok kanan bawah untuk mencatat biaya plastik, listrik, atau operasional.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: AppColors.inkSecondary,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: expenses.length,
      separatorBuilder: (_, __) => const Divider(color: AppColors.rule),
      itemBuilder: (context, index) {
        final exp = expenses[index];
        final timeStr = DateFormat('HH:mm', 'id_ID').format(exp.createdAt);

        return Container(
          color: AppColors.surface,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              SizedBox(
                width: 54,
                child: Text(
                  timeStr,
                  style: AppTheme.numberMedium.copyWith(
                    fontSize: 13,
                    color: AppColors.inkSecondary,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  exp.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '-${AppFormatters.rupiah(exp.amount)}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.signalRed,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Hapus Biaya',
                onPressed: () => _confirmDeleteExpense(exp),
                icon: const Icon(
                  Icons.delete_outline_sharp,
                  size: 20,
                  color: AppColors.inkSecondary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MetricCell extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;

  const _MetricCell({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTheme.sectionLabel),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: valueColor,
                fontFeatures: AppTheme.tabularFigures,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LedgerTabButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _LedgerTabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.ink : AppColors.surface,
          border: Border.all(color: AppColors.ink),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.6,
            color: selected ? AppColors.surface : AppColors.ink,
            fontFeatures: AppTheme.tabularFigures,
          ),
        ),
      ),
    );
  }
}
