import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../models/dashboard_models.dart';
import '../repositories/dashboard_repository.dart';
import '../repositories/expense_repository.dart';
import '../widgets/add_expense_dialog.dart';

enum _LedgerTab { transactions, debtPayments, expenses }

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
            if (tx.isKasbon) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                color: AppColors.signalRedTint,
                child: Text(
                  'TRANSAKSI KASBON • a.n. ${tx.customerName ?? 'Pelanggan'}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.signalRed,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            const Divider(color: AppColors.ink),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 250),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: tx.items.length,
                separatorBuilder: (_, __) =>
                    const Divider(color: AppColors.rule),
                itemBuilder: (_, index) {
                  final item = tx.items[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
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
                const Text('Total Nilai Belanja', style: TextStyle(fontSize: 13)),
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
                const Text('Uang Kas Diterima (DP/Tunai)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                Text(
                  AppFormatters.rupiah(tx.cashCollected),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.emerald,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ],
            ),
            if (tx.unpaidDebt > 0) ...[
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Sisa Masuk Bon (Belum Bayar)',
                      style: TextStyle(
                          fontSize: 13,
                          color: AppColors.signalRed,
                          fontWeight: FontWeight.w700)),
                  Text(
                    AppFormatters.rupiah(tx.unpaidDebt),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.signalRed,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Laba Kotor Penjualan',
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
          // 1. Bilah Navigasi Tanggal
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
    final isDrawerNeg = summary.isDrawerNegative;

    return RefreshIndicator(
      color: AppColors.ink,
      onRefresh: _loadSummary,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 88),
        children: [
          // === KARTU 1: UANG KAS FISIK DI LACI (REAL CASH) ===
          Container(
            color: isDrawerNeg ? AppColors.signalRedTint : AppColors.surface,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            color: isDrawerNeg
                                ? AppColors.signalRed
                                : AppColors.emerald,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'UANG KAS FISIK DI LACI HARI INI',
                              style: AppTheme.sectionLabel.copyWith(
                                color: isDrawerNeg
                                    ? AppColors.signalRed
                                    : AppColors.emerald,
                                fontWeight: FontWeight.w800,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.point_of_sale_sharp, size: 18),
                  ],
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    AppFormatters.rupiah(summary.netCashInDrawer),
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.0,
                      color: isDrawerNeg
                          ? AppColors.signalRed
                          : AppColors.emerald,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Uang Masuk (${AppFormatters.rupiah(summary.totalCashIn)}) − Biaya Operasional (${AppFormatters.rupiah(summary.totalExpenses)})',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.inkSecondary,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
                const SizedBox(height: 10),
                const Divider(color: AppColors.rule),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Tunai Kasir',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.inkSecondary)),
                          const SizedBox(height: 2),
                          Text(
                            AppFormatters.rupiah(summary.totalCashSales),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              fontFeatures: AppTheme.tabularFigures,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const VerticalDivider(width: 1, color: AppColors.rule),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Cicilan Bon Masuk',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.inkSecondary)),
                          const SizedBox(height: 2),
                          Text(
                            '+${AppFormatters.rupiah(summary.totalDebtPaidToday)}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.emerald,
                              fontFeatures: AppTheme.tabularFigures,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (summary.totalNewDebtToday > 0) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                    color: AppColors.paper,
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_sharp,
                            size: 14, color: AppColors.signalRed),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Ada ${AppFormatters.rupiah(summary.totalNewDebtToday)} belanja bon belum dibayar (di luar laci).',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.signalRed,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(color: AppColors.ink, thickness: 1.5),

          // === KARTU 2: KINERJA LABA BERSIH USAHA ===
          Container(
            color: AppColors.paper,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isLoss ? 'RUGI BERSIH USAHA' : 'LABA BERSIH USAHA',
                        style: AppTheme.sectionLabel.copyWith(
                          color: isLoss
                              ? AppColors.signalRed
                              : AppColors.inkSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          isLoss
                              ? '-${AppFormatters.rupiah(summary.netProfit.abs())}'
                              : AppFormatters.rupiah(summary.netProfit),
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color:
                                isLoss ? AppColors.signalRed : AppColors.ink,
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
                      'Omzet: ${AppFormatters.rupiah(summary.totalOmzet)}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Modal HPP: ${AppFormatters.rupiah(summary.totalHpp)}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.inkSecondary,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(color: AppColors.ink, thickness: 1),

          // === TAB PEMILIH BUKU KAS: Penjualan | Pelunasan Bon | Pengeluaran ===
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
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
                const SizedBox(width: 6),
                Expanded(
                  child: _LedgerTabButton(
                    label: 'PELUNASAN BON (${summary.debtPayments.length})',
                    selected: _activeTab == _LedgerTab.debtPayments,
                    onTap: () =>
                        setState(() => _activeTab = _LedgerTab.debtPayments),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _LedgerTabButton(
                    label: 'BIAYA OPS (${summary.expenses.length})',
                    selected: _activeTab == _LedgerTab.expenses,
                    onTap: () =>
                        setState(() => _activeTab = _LedgerTab.expenses),
                  ),
                ),
              ],
            ),
          ),
          const Divider(color: AppColors.ink, thickness: 1),

          // === DAFTAR RIWAYAT BERDASARKAN TAB AKTIF ===
          if (_activeTab == _LedgerTab.transactions)
            _buildTransactionList(summary.transactions)
          else if (_activeTab == _LedgerTab.debtPayments)
            _buildDebtPaymentList(summary.debtPayments)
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
            color: tx.isKasbon ? AppColors.signalRedTint : AppColors.surface,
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
                      Row(
                        children: [
                          if (tx.isKasbon)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              margin: const EdgeInsets.only(right: 6),
                              color: AppColors.signalRed,
                              child: Text(
                                'BON: ${tx.customerName ?? 'PELANGGAN'}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.surface,
                                ),
                              ),
                            )
                          else
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              margin: const EdgeInsets.only(right: 6),
                              color: AppColors.emeraldTint,
                              child: const Text(
                                'TUNAI',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.emerald,
                                ),
                              ),
                            ),
                          Expanded(
                            child: Text(
                              itemSummary.isEmpty
                                  ? '${tx.totalQty} item terjual'
                                  : itemSummary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tx.isKasbon
                            ? 'Kas masuk: ${AppFormatters.rupiah(tx.cashCollected)} • Sisa bon: ${AppFormatters.rupiah(tx.unpaidDebt)}'
                            : 'Kas masuk laci: ${AppFormatters.rupiah(tx.cashCollected)}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: tx.isKasbon
                              ? AppColors.signalRed
                              : AppColors.inkSecondary,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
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

  Widget _buildDebtPaymentList(List<DailyDebtPayment> payments) {
    if (payments.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 24, vertical: 36),
        child: Column(
          children: [
            Text(
              'TIDAK ADA PELUNASAN BON',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Pembayaran kasbon / cicilan dari pelanggan pada tanggal ini akan otomatis tercatat sebagai uang kas masuk di sini.',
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
      itemCount: payments.length,
      separatorBuilder: (_, __) => const Divider(color: AppColors.rule),
      itemBuilder: (context, index) {
        final p = payments[index];
        final timeStr = DateFormat('HH:mm', 'id_ID').format(p.createdAt);

        return Container(
          color: AppColors.surface,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              SizedBox(
                width: 50,
                child: Text(
                  timeStr,
                  style: AppTheme.numberMedium.copyWith(
                    fontSize: 13,
                    color: AppColors.inkSecondary,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pelunasan dari ${p.customerName}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Bon: ${p.debtDescription}' +
                          (p.notes != null && p.notes!.isNotEmpty
                              ? ' (${p.notes})'
                              : ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '+${AppFormatters.rupiah(p.amount)}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.emerald,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
            ],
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
                  color: AppColors.inkSecondary,
                  size: 20,
                ),
              ),
            ],
          ),
        );
      },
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
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.ink : AppColors.surface,
          border: Border.all(color: AppColors.ink),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.4,
            color: selected ? AppColors.surface : AppColors.ink,
          ),
        ),
      ),
    );
  }
}
