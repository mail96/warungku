import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../digital_sales/models/digital_sale.dart';
import '../../home/models/assistant_chat_message.dart';
import '../../home/screens/assistant_screen.dart';
import '../../store/store_access_scope.dart';
import '../models/cash_closure.dart';
import '../models/dashboard_models.dart';
import '../repositories/cash_closure_repository.dart';
import '../repositories/dashboard_repository.dart';
import '../repositories/expense_repository.dart';
import '../repositories/transaction_repository.dart';
import '../widgets/add_expense_dialog.dart';
import '../widgets/cash_closure_dialog.dart';
import '../widgets/report_export_dialog.dart';

enum _LedgerTab { transactions, digitalSales, debtPayments, expenses }

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.assistantMessages,
    this.onOrderExecuted,
  });

  final List<AssistantChatMessage> assistantMessages;
  final VoidCallback? onOrderExecuted;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final DashboardRepository _dashboardRepo = DashboardRepository();
  final ExpenseRepository _expenseRepo = ExpenseRepository();
  final CashClosureRepository _cashClosureRepo = CashClosureRepository();
  final TransactionRepository _transactionRepo = TransactionRepository();

  late DateTime _selectedDate;
  late DateTime _selectedMonth;
  DailySummary? _summary;
  CashClosure? _cashClosure;
  MonthlySalesSummary? _monthlySummary;
  bool _isLoading = true;
  String? _errorMessage;
  bool _isMonthlyView = false;
  bool _transactionVoidMigrationMissing = false;
  int _loadRequestId = 0;
  _LedgerTab _activeTab = _LedgerTab.transactions;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
    _selectedMonth = DateTime(now.year, now.month);
    _loadSummary();
  }

  bool get _isToday {
    final now = DateTime.now();
    return _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
  }

  Future<void> _loadSummary() async {
    final requestId = ++_loadRequestId;
    final selectedDate = _selectedDate;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final data = await _dashboardRepo.fetchDailySummary(selectedDate);
      final closure = await _cashClosureRepo.fetchForDate(selectedDate);
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _summary = data;
        _cashClosure = closure;
        _transactionVoidMigrationMissing =
            _dashboardRepo.transactionVoidMigrationMissing;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _errorMessage =
            'Gagal memuat laporan keuangan. Periksa koneksi internet.';
        _isLoading = false;
      });
    }
  }

  Future<void> _loadMonthlySummary() async {
    final requestId = ++_loadRequestId;
    final selectedMonth = _selectedMonth;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final data = await _dashboardRepo.fetchMonthlySummary(selectedMonth);
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _monthlySummary = data;
        _transactionVoidMigrationMissing =
            _dashboardRepo.transactionVoidMigrationMissing;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _errorMessage = 'Gagal memuat rekap bulanan. Periksa koneksi internet.';
        _isLoading = false;
      });
    }
  }

  Future<void> _loadCurrentView() {
    return _isMonthlyView ? _loadMonthlySummary() : _loadSummary();
  }

  void _setMonthlyView(bool isMonthly) {
    if (_isMonthlyView == isMonthly) return;
    setState(() => _isMonthlyView = isMonthly);
    _loadCurrentView();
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

  bool get _isCurrentMonth {
    final now = DateTime.now();
    return _selectedMonth.year == now.year && _selectedMonth.month == now.month;
  }

  void _changeMonth(int deltaMonths) {
    final candidate = DateTime(
      _selectedMonth.year,
      _selectedMonth.month + deltaMonths,
    );
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);
    final firstAllowedMonth = DateTime(2024, 1);
    if (candidate.isAfter(currentMonth) ||
        candidate.isBefore(firstAllowedMonth)) {
      return;
    }

    setState(() => _selectedMonth = candidate);
    _loadMonthlySummary();
  }

  Future<void> _pickMonth() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedMonth,
      firstDate: DateTime(2024, 1, 1),
      lastDate: DateTime(now.year, now.month, now.day),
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
    setState(() => _selectedMonth = DateTime(picked.year, picked.month));
    await _loadMonthlySummary();
  }

  void _openDayFromMonth(DateTime date) {
    setState(() {
      _selectedDate = DateTime(date.year, date.month, date.day);
      _isMonthlyView = false;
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

  void _openAssistant() {
    if (!StoreAccessScope.of(context).isOwner) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AssistantScreen(
          messages: widget.assistantMessages,
          onOrderExecuted: () {
            _loadCurrentView();
            widget.onOrderExecuted?.call();
          },
        ),
      ),
    );
  }

  Future<void> _openAddExpense() async {
    if (!StoreAccessScope.of(context).isOwner) return;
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

  Future<void> _openCashClosure(DailySummary summary) async {
    if (!StoreAccessScope.of(context).isOwner) return;
    final saved = await showDialog<CashClosure>(
      context: context,
      builder: (_) => CashClosureDialog(
        date: _selectedDate,
        totalCashIn: summary.totalCashIn,
        totalExpenses: summary.totalExpenses,
        existingClosure: _cashClosure,
      ),
    );

    if (saved == null || !mounted) return;
    setState(() => _cashClosure = saved);
  }

  Future<void> _openReportExport() async {
    final access = StoreAccessScope.of(context);
    if (!access.isOwner) return;

    await showDialog<void>(
      context: context,
      builder: (_) => ReportExportDialog(
        storeName: access.storeName,
        dailySummary: _isMonthlyView ? null : _summary,
        monthlySummary: _isMonthlyView ? _monthlySummary : null,
      ),
    );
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

  Future<void> _voidTransaction(
    DailyTransaction transaction,
    BuildContext detailContext,
  ) async {
    if (!StoreAccessScope.of(context).isOwner) return;
    if (_cashClosure != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Hari ini sudah ditutup. Edit penutupan kas sebelum membatalkan transaksi.',
          ),
          backgroundColor: AppColors.signalRed,
        ),
      );
      return;
    }

    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        title: const Text(
          'BATALKAN TRANSAKSI?',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Stok barang akan dikembalikan dan transaksi akan dikeluarkan dari laporan. Bukti transaksi tetap tersimpan sebagai riwayat pembatalan.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              autofocus: true,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Alasan pembatalan',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('KEMBALI'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.signalRed,
            ),
            onPressed: () {
              if (reasonController.text.trim().isEmpty) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(
                    content: Text('Alasan pembatalan wajib diisi.'),
                  ),
                );
                return;
              }
              Navigator.of(dialogContext).pop(true);
            },
            child: const Text('BATALKAN'),
          ),
        ],
      ),
    );

    final reason = reasonController.text.trim();
    reasonController.dispose();
    if (confirmed != true) return;

    try {
      await _transactionRepo.voidTransaction(
        transactionId: transaction.id,
        reason: reason,
      );
      if (!mounted) return;
      if (!detailContext.mounted) return;
      Navigator.of(detailContext).pop();
      await _loadSummary();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Transaksi dibatalkan dan stok dikembalikan.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal membatalkan transaksi: $e'),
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
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
            OutlinedButton.icon(
              onPressed: StoreAccessScope.of(context).isOwner
                  ? () => _voidTransaction(tx, ctx)
                  : null,
              icon: const Icon(Icons.cancel_outlined),
              label: const Text('BATALKAN TRANSAKSI'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.signalRed,
                side: const BorderSide(color: AppColors.signalRed),
                minimumSize: const Size.fromHeight(44),
              ),
            ),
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
                const Text('Total Nilai Belanja',
                    style: TextStyle(fontSize: 13)),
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
                    style:
                        TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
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
    final access = StoreAccessScope.of(context);
    final formattedDate = DateFormat('EEEE, d MMM yyyy', 'id_ID')
        .format(_selectedDate)
        .toUpperCase();

    return Scaffold(
      body: Column(
        children: [
          _buildPeriodSelector(),
          _isMonthlyView
              ? _buildMonthNavigator()
              : _buildDayNavigator(formattedDate),
          const Divider(color: AppColors.ink, thickness: 1),
          Expanded(
            child: _buildBody(),
          ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (access.isOwner)
            FloatingActionButton.small(
              heroTag: 'open_assistant',
              tooltip: 'Buka Asisten AI',
              onPressed: _openAssistant,
              backgroundColor: AppColors.ink,
              foregroundColor: AppColors.surface,
              elevation: 0,
              child: const Icon(Icons.auto_awesome),
            ),
          if (access.isOwner && !_isMonthlyView) ...[
            const SizedBox(height: 12),
            FloatingActionButton.extended(
              heroTag: 'add_expense',
              onPressed: _openAddExpense,
              backgroundColor: AppColors.signalRed,
              foregroundColor: AppColors.surface,
              elevation: 0,
              shape:
                  const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
              icon: const Icon(Icons.remove_circle_outline_sharp),
              label: const Text(
                'CATAT BIAYA',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPeriodSelector() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: _LedgerTabButton(
              label: 'HARIAN',
              selected: !_isMonthlyView,
              onTap: () => _setMonthlyView(false),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _LedgerTabButton(
              label: 'BULANAN',
              selected: _isMonthlyView,
              onTap: () => _setMonthlyView(true),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Ekspor laporan',
            onPressed: _openReportExport,
            icon: const Icon(Icons.file_download_outlined),
            style: IconButton.styleFrom(
              side: const BorderSide(color: AppColors.ink),
              minimumSize: const Size(44, 44),
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDayNavigator(String formattedDate) {
    return Container(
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
    );
  }

  Widget _buildMonthNavigator() {
    final monthLabel =
        DateFormat('MMMM yyyy', 'id_ID').format(_selectedMonth).toUpperCase();
    final firstAllowedMonth = DateTime(2024, 1);
    final canGoToPrevious = _selectedMonth.isAfter(firstAllowedMonth);

    return Container(
      color: AppColors.surface,
      height: 48,
      child: Row(
        children: [
          InkWell(
            onTap: canGoToPrevious ? () => _changeMonth(-1) : null,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Icon(
                Icons.chevron_left_sharp,
                color: canGoToPrevious ? AppColors.ink : AppColors.rule,
              ),
            ),
          ),
          const VerticalDivider(width: 1, color: AppColors.rule),
          Expanded(
            child: InkWell(
              onTap: _pickMonth,
              child: Center(
                child: Text(
                  _isCurrentMonth ? '$monthLabel • BULAN INI' : monthLabel,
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
            onTap: _isCurrentMonth ? null : () => _changeMonth(1),
            child: SizedBox(
              width: 48,
              height: 48,
              child: Icon(
                Icons.chevron_right_sharp,
                color: _isCurrentMonth ? AppColors.rule : AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final access = StoreAccessScope.of(context);
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.ink),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.signalRed),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: _loadCurrentView,
                child: const Text('MUAT ULANG LAPORAN'),
              ),
            ],
          ),
        ),
      );
    }

    if (_isMonthlyView) {
      final monthlySummary = _monthlySummary;
      if (monthlySummary == null) {
        return Center(
          child: OutlinedButton(
            onPressed: _loadMonthlySummary,
            child: const Text('MUAT ULANG LAPORAN'),
          ),
        );
      }
      return _buildMonthlyBody(monthlySummary);
    }

    if (_summary == null) {
      return Center(
        child: OutlinedButton(
          onPressed: _loadSummary,
          child: const Text('MUAT ULANG LAPORAN'),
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
          if (_transactionVoidMigrationMissing)
            Container(
              color: AppColors.signalRedTint,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: const Row(
                children: [
                  Icon(
                    Icons.warning_amber_sharp,
                    color: AppColors.signalRed,
                    size: 18,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Migrasi pembatalan transaksi belum dijalankan. Laporan tetap dapat dibuka, tetapi fitur pembatalan belum aktif.',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.signalRed,
                      ),
                    ),
                  ),
                ],
              ),
            ),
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
                              _isToday
                                  ? 'UANG KAS FISIK DI LACI HARI INI'
                                  : 'UANG KAS FISIK DI LACI ${DateFormat('d MMM yyyy', 'id_ID').format(_selectedDate).toUpperCase()}',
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
                      color:
                          isDrawerNeg ? AppColors.signalRed : AppColors.emerald,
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
                          const Text('Tunai Diterima Barang + Digital',
                              style: TextStyle(
                                  fontSize: 11, color: AppColors.inkSecondary)),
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
                                  fontSize: 11, color: AppColors.inkSecondary)),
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
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed:
                      access.isOwner ? () => _openCashClosure(summary) : null,
                  icon: Icon(
                    _cashClosure == null
                        ? Icons.lock_outline_sharp
                        : Icons.edit_note_sharp,
                    size: 18,
                  ),
                  label: Text(
                    _cashClosure == null
                        ? 'TUTUP KAS HARIAN'
                        : 'LIHAT / EDIT PENUTUPAN KAS',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.ink,
                    side: const BorderSide(color: AppColors.ink),
                    minimumSize: const Size.fromHeight(44),
                  ),
                ),
                if (_cashClosure != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    color: _cashClosure!.difference == 0
                        ? AppColors.paper
                        : AppColors.signalRedTint,
                    child: Row(
                      children: [
                        Icon(
                          _cashClosure!.difference == 0
                              ? Icons.check_circle_outline_sharp
                              : Icons.warning_amber_sharp,
                          size: 18,
                          color: _cashClosure!.difference == 0
                              ? AppColors.emerald
                              : AppColors.signalRed,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _cashClosure!.difference == 0
                                ? 'Kas sesuai. Fisik: ${AppFormatters.rupiah(_cashClosure!.countedCash)}'
                                : 'Selisih kas: ${AppFormatters.rupiah(_cashClosure!.difference.abs())} ${_cashClosure!.difference > 0 ? 'lebih' : 'kurang'}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _cashClosure!.difference == 0
                                  ? AppColors.emerald
                                  : AppColors.signalRed,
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
                            color: isLoss ? AppColors.signalRed : AppColors.ink,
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
                    const SizedBox(height: 2),
                    Text(
                      'Digital/Jasa: ${AppFormatters.rupiah(summary.totalDigitalOmzet)}',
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
                    label: 'FISIK (${summary.transactions.length})',
                    selected: _activeTab == _LedgerTab.transactions,
                    onTap: () =>
                        setState(() => _activeTab = _LedgerTab.transactions),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _LedgerTabButton(
                    label: 'DIGITAL (${summary.digitalSales.length})',
                    selected: _activeTab == _LedgerTab.digitalSales,
                    onTap: () =>
                        setState(() => _activeTab = _LedgerTab.digitalSales),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _LedgerTabButton(
                    label: 'BON (${summary.debtPayments.length})',
                    selected: _activeTab == _LedgerTab.debtPayments,
                    onTap: () =>
                        setState(() => _activeTab = _LedgerTab.debtPayments),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _LedgerTabButton(
                    label: 'BIAYA (${summary.expenses.length})',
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
          else if (_activeTab == _LedgerTab.digitalSales)
            _buildDigitalSalesList(summary.digitalSales)
          else if (_activeTab == _LedgerTab.debtPayments)
            _buildDebtPaymentList(summary.debtPayments)
          else
            _buildExpenseList(summary.expenses),
        ],
      ),
    );
  }

  Widget _buildMonthlyBody(MonthlySalesSummary summary) {
    final dailyRecaps = summary.days.reversed.toList(growable: false);

    return RefreshIndicator(
      color: AppColors.ink,
      onRefresh: _loadMonthlySummary,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Container(
            color: AppColors.surface,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'OMZET ${DateFormat('MMMM yyyy', 'id_ID').format(summary.month).toUpperCase()}',
                  style: AppTheme.sectionLabel,
                ),
                const SizedBox(height: 5),
                Text(
                  AppFormatters.rupiah(summary.totalOmzet),
                  style: AppTheme.numberMedium.copyWith(
                    fontSize: 28,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${summary.totalTransactionCount} transaksi',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.inkSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                const Divider(color: AppColors.rule),
                _buildMonthlyMetricRow(
                  'Omzet penjualan tunai',
                  summary.totalCashSales,
                ),
                _buildMonthlyMetricRow(
                  'Omzet penjualan kasbon',
                  summary.totalKasbonSales,
                  valueColor: AppColors.signalRed,
                ),
                _buildMonthlyMetricRow(
                  'Omzet digital/jasa',
                  summary.totalDigitalOmzet,
                ),
                _buildMonthlyMetricRow('Modal HPP', summary.totalHpp),
                _buildMonthlyMetricRow(
                  'Laba kotor',
                  summary.totalGrossProfit,
                  valueColor: AppColors.emerald,
                ),
                _buildMonthlyMetricRow(
                  'Biaya operasional',
                  summary.totalExpenses,
                  valueColor: AppColors.signalRed,
                ),
                const Divider(color: AppColors.rule),
                _buildMonthlyMetricRow(
                  summary.isNetLoss ? 'Rugi bersih' : 'Laba bersih',
                  summary.netProfit.abs(),
                  valueColor: summary.isNetLoss
                      ? AppColors.signalRed
                      : AppColors.emerald,
                  prefix: summary.isNetLoss ? '-' : '',
                  emphasize: true,
                ),
              ],
            ),
          ),
          const Divider(color: AppColors.ink, thickness: 1.5),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Text(
              'RINCIAN PENJUALAN PER HARI',
              style: AppTheme.sectionLabel,
            ),
          ),
          if (dailyRecaps.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('Belum ada data untuk bulan ini.')),
            )
          else
            ...dailyRecaps.map(_buildDailyRecapRow),
        ],
      ),
    );
  }

  Widget _buildMonthlyMetricRow(
    String label,
    int amount, {
    Color valueColor = AppColors.ink,
    String prefix = '',
    bool emphasize = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: emphasize ? 14 : 12,
              fontWeight: emphasize ? FontWeight.w800 : FontWeight.w500,
              color: AppColors.inkSecondary,
            ),
          ),
          Text(
            '$prefix${AppFormatters.rupiah(amount)}',
            style: TextStyle(
              fontSize: emphasize ? 14 : 12,
              fontWeight: FontWeight.w800,
              color: valueColor,
              fontFeatures: AppTheme.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDailyRecapRow(DailySalesRecap recap) {
    final dateLabel =
        DateFormat('EEEE, d MMM', 'id_ID').format(recap.date).toUpperCase();

    return InkWell(
      onTap: () => _openDayFromMonth(recap.date),
      child: Container(
        color: AppColors.surface,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    dateLabel,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${recap.transactionCount} fisik • ${recap.digitalSaleCount} digital • Tunai ${AppFormatters.rupiah(recap.cashSales)} • Bon ${AppFormatters.rupiah(recap.kasbonSales)} • Digital ${AppFormatters.rupiah(recap.digitalOmzet)}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.inkSecondary,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'HPP ${AppFormatters.rupiah(recap.totalHpp)} • Laba ${AppFormatters.rupiah(recap.totalGrossProfit)} • Biaya ${AppFormatters.rupiah(recap.totalExpenses)} • Bersih ${AppFormatters.rupiah(recap.netProfit)}',
                    style: TextStyle(
                      fontSize: 10,
                      color: recap.isNetLoss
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
                  AppFormatters.rupiah(recap.totalOmzet),
                  style: AppTheme.numberMedium.copyWith(fontSize: 13),
                ),
                const SizedBox(height: 3),
                const Icon(
                  Icons.chevron_right_sharp,
                  size: 16,
                  color: AppColors.inkSecondary,
                ),
              ],
            ),
          ],
        ),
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

  Widget _buildDigitalSalesList(List<DigitalSale> sales) {
    if (sales.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 24, vertical: 36),
        child: Column(
          children: [
            Text(
              'BELUM ADA PENJUALAN DIGITAL',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            SizedBox(height: 6),
            Text(
              'Transaksi digital dan jasa yang berhasil akan muncul di sini.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppColors.inkSecondary),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: sales.length,
      separatorBuilder: (_, __) => const Divider(color: AppColors.rule),
      itemBuilder: (context, index) {
        final sale = sales[index];
        final completedAt = sale.completedAt ?? sale.createdAt;
        final time = DateFormat('HH:mm', 'id_ID').format(completedAt);
        final shortCode = sale.id.substring(0, 6).toUpperCase();
        final provider = sale.provider == null ? '' : ' • ${sale.provider}';
        final reference = sale.customerReference == null
            ? ''
            : ' • Ref: ${sale.customerReference}';

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 54,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(time, style: AppTheme.numberMedium),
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
                      sale.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${sale.category}$provider • ${sale.paymentMethod.label}$reference',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.inkSecondary,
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
                    AppFormatters.rupiah(sale.sellAmount),
                    style: AppTheme.numberMedium.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '+${AppFormatters.rupiah(sale.grossProfit)}',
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
                      'Bon: ${p.debtDescription}${p.notes != null && p.notes!.isNotEmpty ? ' (${p.notes})' : ''}',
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
