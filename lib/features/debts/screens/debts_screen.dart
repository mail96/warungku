import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../models/customer_model.dart';
import '../repositories/debt_repository.dart';
import '../widgets/add_debt_dialog.dart';
import '../widgets/customer_form_dialog.dart';
import 'customer_debt_detail_screen.dart';

enum _DebtFilter { all, unpaid, paid }

class DebtsScreen extends StatefulWidget {
  const DebtsScreen({super.key});

  @override
  State<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends State<DebtsScreen> {
  final DebtRepository _repository = DebtRepository();
  final TextEditingController _searchController = TextEditingController();

  List<CustomerWithDebt> _allList = [];
  bool _isLoading = true;
  String? _errorMessage;
  String _searchQuery = '';
  _DebtFilter _activeFilter = _DebtFilter.all;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final data = await _repository.fetchCustomersWithDebtSummary();
      if (!mounted) return;
      setState(() {
        _allList = data;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Gagal memuat buku kasbon pelanggan. Periksa koneksi internet.';
        _isLoading = false;
      });
    }
  }

  int get _totalOutstandingPiutang =>
      _allList.fold(0, (sum, item) => sum + item.remainingDebt);

  int get _unpaidCustomerCount =>
      _allList.where((item) => item.hasRemainingDebt).length;

  List<CustomerWithDebt> get _filteredList {
    var list = _allList;

    if (_activeFilter == _DebtFilter.unpaid) {
      list = list.where((item) => item.hasRemainingDebt).toList();
    } else if (_activeFilter == _DebtFilter.paid) {
      list = list.where((item) => !item.hasRemainingDebt).toList();
    }

    if (_searchQuery.isEmpty) return list;

    final q = _searchQuery.toLowerCase();
    return list.where((item) {
      final matchName = item.customer.name.toLowerCase().contains(q);
      final matchPhone =
          item.customer.phone?.toLowerCase().contains(q) ?? false;
      return matchName || matchPhone;
    }).toList();
  }

  Future<void> _openAddDebt() async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => AddDebtDialog(repository: _repository),
    );

    if (changed == true) {
      await _loadData();
    }
  }

  Future<void> _openAddCustomer() async {
    final created = await showDialog<Customer>(
      context: context,
      builder: (_) => CustomerFormDialog(repository: _repository),
    );

    if (created != null) {
      await _loadData();
    }
  }

  Future<void> _openDetail(Customer customer) async {
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CustomerDebtDetailScreen(
          customer: customer,
          repository: _repository,
        ),
      ),
    );

    if (updated == true || mounted) {
      await _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _filteredList;

    return Scaffold(
      body: Column(
        children: [
          // 1. Grid Metrik Utama: Total Piutang Warung & Jumlah Pelanggan
          Container(
            color: AppColors.surface,
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                color: AppColors.signalRed,
                              ),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'TOTAL PIUTANG',
                                  style: AppTheme.sectionLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              AppFormatters.rupiah(_totalOutstandingPiutang),
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: _totalOutstandingPiutang > 0
                                    ? AppColors.signalRed
                                    : AppColors.ink,
                                fontFeatures: AppTheme.tabularFigures,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const VerticalDivider(width: 1, color: AppColors.ink),
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        setState(() => _activeFilter = _DebtFilter.unpaid);
                      },
                      child: Container(
                        color: _unpaidCustomerCount > 0
                            ? AppColors.signalRedTint
                            : AppColors.surface,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'PELANGGAN KASBON',
                              style: AppTheme.sectionLabel.copyWith(
                                color: _unpaidCustomerCount > 0
                                    ? AppColors.signalRed
                                    : AppColors.inkSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 6),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '$_unpaidCustomerCount ORANG',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: _unpaidCustomerCount > 0
                                      ? AppColors.signalRed
                                      : AppColors.ink,
                                  fontFeatures: AppTheme.tabularFigures,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(color: AppColors.ink, thickness: 1),

          // 2. Bar Pencarian Pelanggan & Tambah Pelanggan
          Container(
            color: AppColors.surface,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    onChanged: (val) =>
                        setState(() => _searchQuery = val.trim()),
                    decoration: InputDecoration(
                      hintText: 'Cari nama pelanggan atau no HP...',
                      prefixIcon:
                          const Icon(Icons.search_sharp, color: AppColors.ink),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_sharp,
                                  color: AppColors.ink),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: _openAddCustomer,
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.paper,
                      border: Border.all(color: AppColors.ink),
                    ),
                    child: const Icon(Icons.person_add_sharp,
                        color: AppColors.ink),
                  ),
                ),
              ],
            ),
          ),

          // 3. Filter Tab (Semua vs Belum Lunas vs Lunas)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: _FilterTabButton(
                    label: 'SEMUA (${_allList.length})',
                    isSelected: _activeFilter == _DebtFilter.all,
                    onTap: () =>
                        setState(() => _activeFilter = _DebtFilter.all),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _FilterTabButton(
                    label: 'BELUM LUNAS ($_unpaidCustomerCount)',
                    isSelected: _activeFilter == _DebtFilter.unpaid,
                    isAlert: _unpaidCustomerCount > 0,
                    onTap: () =>
                        setState(() => _activeFilter = _DebtFilter.unpaid),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _FilterTabButton(
                    label: 'LUNAS (${_allList.length - _unpaidCustomerCount})',
                    isSelected: _activeFilter == _DebtFilter.paid,
                    onTap: () =>
                        setState(() => _activeFilter = _DebtFilter.paid),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Divider(color: AppColors.ink, thickness: 1),

          // 4. Daftar Pelanggan
          Expanded(child: _buildList(visible)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'debts_add_customer',
        onPressed: _openAddDebt,
        backgroundColor: AppColors.signalRed,
        foregroundColor: AppColors.surface,
        elevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        icon: const Icon(Icons.post_add_sharp),
        label: const Text(
          'CATAT KASBON',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
      ),
    );
  }

  Widget _buildList(List<CustomerWithDebt> list) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_errorMessage!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.signalRed)),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: _loadData,
                child: const Text('MUAT ULANG'),
              ),
            ],
          ),
        ),
      );
    }

    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _allList.isEmpty
                ? 'Belum ada data pelanggan di buku kasbon.\nTekan tombol "+ CATAT KASBON" atau icon orang di atas untuk menambah pelanggan.'
                : 'Tidak ada pelanggan yang cocok dengan filter.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.inkSecondary,
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      color: AppColors.ink,
      child: ListView.separated(
        padding: const EdgeInsets.only(bottom: 84),
        itemCount: list.length,
        separatorBuilder: (_, __) => const Divider(color: AppColors.rule),
        itemBuilder: (context, index) {
          final item = list[index];
          final hasDebt = item.hasRemainingDebt;

          return InkWell(
            onTap: () => _openDetail(item.customer),
            child: Container(
              color: hasDebt ? AppColors.surface : AppColors.paper,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.customer.name,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          item.customer.phone?.isNotEmpty == true
                              ? item.customer.phone!
                              : (item.customer.address?.isNotEmpty == true
                                  ? item.customer.address!
                                  : 'Tanpa kontak telepon'),
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        hasDebt
                            ? AppFormatters.rupiah(item.remainingDebt)
                            : 'LUNAS',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color:
                              hasDebt ? AppColors.signalRed : AppColors.emerald,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasDebt
                            ? '${item.unpaidCount} bon belum bayar'
                            : 'Tidak ada bon aktif',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.chevron_right_sharp,
                      size: 20, color: AppColors.rule),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _FilterTabButton extends StatelessWidget {
  final String label;
  final bool isSelected;
  final bool isAlert;
  final VoidCallback onTap;

  const _FilterTabButton({
    required this.label,
    required this.isSelected,
    this.isAlert = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    Color bg = AppColors.surface;
    Color border = AppColors.rule;
    Color text = AppColors.inkSecondary;

    if (isSelected) {
      bg = AppColors.ink;
      border = AppColors.ink;
      text = AppColors.surface;
    } else if (isAlert) {
      bg = AppColors.signalRedTint;
      border = AppColors.signalRed;
      text = AppColors.signalRed;
    }

    return InkWell(
      onTap: onTap,
      child: Container(
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          border: Border.all(color: border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.6,
            color: text,
          ),
        ),
      ),
    );
  }
}
