import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/dashboard_models.dart';
import 'expense_repository.dart';

class DashboardRepository {
  final SupabaseClient _client;
  final ExpenseRepository _expenseRepository;

  DashboardRepository({
    SupabaseClient? client,
    ExpenseRepository? expenseRepository,
  })  : _client = client ?? Supabase.instance.client,
        _expenseRepository =
            expenseRepository ?? ExpenseRepository(client: client);

  Future<DailySummary> fetchDailySummary(DateTime localDate) async {
    final startLocal = DateTime(localDate.year, localDate.month, localDate.day);
    final endLocal = DateTime(
      localDate.year,
      localDate.month,
      localDate.day,
      23,
      59,
      59,
      999,
    );

    final startUtc = startLocal.toUtc().toIso8601String();
    final endUtc = endLocal.toUtc().toIso8601String();

    final results = await Future.wait<dynamic>(<Future<dynamic>>[
      // 0. Transaksi Penjualan Kasir
      _client
          .from('transactions')
          .select('''
            id,
            total_amount,
            total_profit,
            payment_amount,
            created_at,
            transaction_items (
              id,
              qty,
              buy_price_at_sale,
              sell_price_at_sale,
              products (
                name,
                unit
              )
            )
          ''')
          .gte('created_at', startUtc)
          .lte('created_at', endUtc)
          .order('created_at', ascending: false),

      // 1. Biaya Operasional
      _expenseRepository.fetchExpensesByDate(localDate),

      // 2. Data Kasbon yang terhubung ke transaksi kasir
      _fetchKasbonTransactionsMap(),

      // 3. Pelunasan Kasbon Masuk pada tanggal ini
      _fetchDebtPaymentsForDate(startUtc, endUtc),
    ]);

    final txRows = results[0] as List<dynamic>;
    final expenses = results[1] as List<ExpenseItem>;
    final kasbonMap = results[2] as Map<String, Map<String, dynamic>>;
    final debtPayments = results[3] as List<DailyDebtPayment>;

    final transactions = txRows.map((row) {
      final jsonMap = row as Map<String, dynamic>;
      final txId = jsonMap['id'] as String;

      final kasbonData = kasbonMap[txId];
      final isKasbon = kasbonData != null;
      final customerName = isKasbon
          ? (kasbonData['customers']?['name'] as String?) ?? 'Pelanggan'
          : null;

      // Jika kasbon, uang kas yang benar-benar diterima adalah DP (paid_amount saat transaksi dibuat)
      final totalAmount = (jsonMap['total_amount'] as num).toInt();
      final dpAmount = isKasbon
          ? ((kasbonData['paid_amount'] as num?)?.toInt() ?? 0)
          : totalAmount;

      return DailyTransaction.fromJson(
        jsonMap,
        isKasbon: isKasbon,
        customerName: customerName,
        cashCollected: dpAmount,
        unpaidDebt: isKasbon ? (totalAmount - dpAmount).clamp(0, totalAmount) : 0,
      );
    }).toList();

    final totalOmzet =
        transactions.fold<int>(0, (sum, tx) => sum + tx.totalAmount);
    final totalGrossProfit =
        transactions.fold<int>(0, (sum, tx) => sum + tx.totalProfit);
    final totalHpp = totalOmzet - totalGrossProfit;
    final totalExpenses =
        expenses.fold<int>(0, (sum, item) => sum + item.amount);

    final totalCashSales =
        transactions.fold<int>(0, (sum, tx) => sum + tx.cashCollected);
    final totalNewDebtToday =
        transactions.fold<int>(0, (sum, tx) => sum + tx.unpaidDebt);
    final totalDebtPaidToday =
        debtPayments.fold<int>(0, (sum, p) => sum + p.amount);

    return DailySummary(
      date: startLocal,
      totalOmzet: totalOmzet,
      totalHpp: totalHpp,
      totalGrossProfit: totalGrossProfit,
      totalExpenses: totalExpenses,
      totalCashSales: totalCashSales,
      totalDebtPaidToday: totalDebtPaidToday,
      totalNewDebtToday: totalNewDebtToday,
      transactions: transactions,
      debtPayments: debtPayments,
      expenses: expenses,
    );
  }

  Future<Map<String, Map<String, dynamic>>> _fetchKasbonTransactionsMap() async {
    try {
      final rows = await _client
          .from('customer_debts')
          .select('id, transaction_id, amount, paid_amount, customers(name)')
          .not('transaction_id', 'is', null);

      final map = <String, Map<String, dynamic>>{};
      for (final r in rows as List<dynamic>) {
        final item = r as Map<String, dynamic>;
        final txId = item['transaction_id'] as String?;
        if (txId != null && txId.isNotEmpty) {
          map[txId] = item;
        }
      }
      return map;
    } catch (_) {
      return {};
    }
  }

  Future<List<DailyDebtPayment>> _fetchDebtPaymentsForDate(
    String startUtc,
    String endUtc,
  ) async {
    try {
      final rows = await _client
          .from('debt_payments')
          .select('''
            id,
            debt_id,
            amount,
            notes,
            created_at,
            customer_debts (
              id,
              description,
              customers (
                name
              )
            )
          ''')
          .gte('created_at', startUtc)
          .lte('created_at', endUtc)
          .order('created_at', ascending: false);

      final list = <DailyDebtPayment>[];
      for (final r in rows as List<dynamic>) {
        final item = r as Map<String, dynamic>;
        final cDebt = item['customer_debts'] as Map<String, dynamic>?;
        final customerMap = cDebt?['customers'] as Map<String, dynamic>?;

        final customerName =
            (customerMap?['name'] as String?) ?? 'Pelanggan';
        final description =
            (cDebt?['description'] as String?) ?? 'Kasbon Belanja';

        list.add(
          DailyDebtPayment(
            id: item['id'] as String,
            customerName: customerName,
            debtDescription: description,
            amount: (item['amount'] as num).toInt(),
            notes: item['notes'] as String?,
            createdAt:
                DateTime.parse(item['created_at'] as String).toLocal(),
          ),
        );
      }
      return list;
    } catch (_) {
      return [];
    }
  }
}
