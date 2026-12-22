import 'package:supabase_flutter/supabase_flutter.dart';

import '../../digital_sales/models/digital_sale.dart';
import '../../digital_sales/repositories/digital_sales_repository.dart';
import '../models/dashboard_models.dart';
import 'expense_repository.dart';

class DashboardRepository {
  final SupabaseClient _client;
  final ExpenseRepository _expenseRepository;
  final DigitalSalesRepository _digitalSalesRepository;

  DashboardRepository({
    SupabaseClient? client,
    ExpenseRepository? expenseRepository,
    DigitalSalesRepository? digitalSalesRepository,
  })  : _client = client ?? Supabase.instance.client,
        _expenseRepository =
            expenseRepository ?? ExpenseRepository(client: client),
        _digitalSalesRepository =
            digitalSalesRepository ?? DigitalSalesRepository(client: client);

  bool _transactionVoidMigrationMissing = false;

  bool get transactionVoidMigrationMissing => _transactionVoidMigrationMissing;

  Future<List<dynamic>> _fetchCompletedTransactions({
    required String select,
    required String startUtc,
    required String? endUtc,
    required bool endExclusive,
  }) async {
    Future<List<dynamic>> fetch({required bool filterByStatus}) async {
      var query = _client
          .from('transactions')
          .select(select)
          .gte('created_at', startUtc);

      if (filterByStatus) {
        query = query.eq('status', 'completed');
      }

      if (endUtc != null) {
        if (endExclusive) {
          query = query.lt('created_at', endUtc);
        } else {
          query = query.lte('created_at', endUtc);
        }
      }

      return await query.order('created_at', ascending: false);
    }

    try {
      final rows = await fetch(filterByStatus: true);
      _transactionVoidMigrationMissing = false;
      return rows;
    } on PostgrestException catch (e) {
      final isMissingStatusColumn =
          e.code == '42703' && e.message.contains('transactions.status');
      if (!isMissingStatusColumn) rethrow;

      _transactionVoidMigrationMissing = true;
      return fetch(filterByStatus: false);
    }
  }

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
    final endExclusive = DateTime(
      localDate.year,
      localDate.month,
      localDate.day + 1,
    );

    final results = await Future.wait<dynamic>(<Future<dynamic>>[
      // 0. Transaksi Penjualan Kasir
      _fetchCompletedTransactions(
        select: '''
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
          ''',
        startUtc: startUtc,
        endUtc: endUtc,
        endExclusive: false,
      ),

      // 1. Biaya Operasional
      _expenseRepository.fetchExpensesByDate(localDate),

      // 2. Data Kasbon yang terhubung ke transaksi kasir
      _fetchKasbonTransactionsMap(startUtc, endUtc),

      // 3. Pelunasan Kasbon Masuk pada tanggal ini
      _fetchDebtPaymentsForDate(startUtc, endUtc),

      // 4. Penjualan produk digital/jasa yang berhasil
      _digitalSalesRepository.fetchSuccessfulBetween(startLocal, endExclusive),
    ]);

    final txRows = results[0] as List<dynamic>;
    final expenses = results[1] as List<ExpenseItem>;
    final kasbonMap = results[2] as Map<String, Map<String, dynamic>>;
    final debtPayments = results[3] as List<DailyDebtPayment>;
    final digitalSales = results[4] as List<DigitalSale>;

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
        unpaidDebt:
            isKasbon ? (totalAmount - dpAmount).clamp(0, totalAmount) : 0,
      );
    }).toList();

    final totalOmzet =
        transactions.fold<int>(0, (sum, tx) => sum + tx.totalAmount) +
            digitalSales.fold<int>(0, (sum, sale) => sum + sale.sellAmount);
    final totalGrossProfit =
        transactions.fold<int>(0, (sum, tx) => sum + tx.totalProfit) +
            digitalSales.fold<int>(0, (sum, sale) => sum + sale.grossProfit);
    final totalHpp = totalOmzet - totalGrossProfit;
    final totalExpenses =
        expenses.fold<int>(0, (sum, item) => sum + item.amount);

    final totalCashSales = transactions.fold<int>(
            0, (sum, tx) => sum + tx.cashCollected) +
        digitalSales
            .where((sale) => sale.paymentMethod == DigitalPaymentMethod.cash)
            .fold<int>(0, (sum, sale) => sum + sale.sellAmount);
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
      digitalSales: digitalSales,
      debtPayments: debtPayments,
      expenses: expenses,
    );
  }

  Future<MonthlySalesSummary> fetchMonthlySummary(DateTime localMonth) async {
    final monthStart = DateTime(localMonth.year, localMonth.month);
    final nextMonthStart = DateTime(localMonth.year, localMonth.month + 1);
    final startUtc = monthStart.toUtc().toIso8601String();
    final endUtc = nextMonthStart.toUtc().toIso8601String();

    final results = await Future.wait<dynamic>(<Future<dynamic>>[
      _fetchCompletedTransactions(
        select: 'id, total_amount, total_profit, created_at',
        startUtc: startUtc,
        endUtc: endUtc,
        endExclusive: true,
      ),
      _fetchKasbonTransactionsMap(startUtc, endUtc),
      _expenseRepository.fetchExpensesBetween(monthStart, nextMonthStart),
      _digitalSalesRepository.fetchSuccessfulBetween(
        monthStart,
        nextMonthStart,
      ),
    ]);

    final transactionRows = results[0] as List<dynamic>;
    final kasbonMap = results[1] as Map<String, Map<String, dynamic>>;
    final expenses = results[2] as List<ExpenseItem>;
    final digitalSales = results[3] as List<DigitalSale>;

    final daysInMonth = DateTime(localMonth.year, localMonth.month + 1, 0).day;
    final now = DateTime.now();
    final lastVisibleDay =
        localMonth.year == now.year && localMonth.month == now.month
            ? now.day
            : daysInMonth;
    final dailyTotals = <DateTime, _DailySalesAccumulator>{
      for (var day = 1; day <= lastVisibleDay; day++)
        DateTime(localMonth.year, localMonth.month, day):
            _DailySalesAccumulator(
                DateTime(localMonth.year, localMonth.month, day)),
    };

    for (final row in transactionRows) {
      final transaction = row as Map<String, dynamic>;
      final createdAt =
          DateTime.parse(transaction['created_at'] as String).toLocal();
      final date = DateTime(createdAt.year, createdAt.month, createdAt.day);
      final totals = dailyTotals[date];
      if (totals == null) continue;

      final amount = (transaction['total_amount'] as num).toInt();
      final profit = (transaction['total_profit'] as num).toInt();
      totals.transactionCount++;
      totals.totalOmzet += amount;
      totals.totalGrossProfit += profit;
      if (kasbonMap.containsKey(transaction['id'] as String)) {
        totals.kasbonSales += amount;
      } else {
        totals.cashSales += amount;
      }
    }

    for (final sale in digitalSales) {
      final completedAt = sale.completedAt;
      if (completedAt == null) continue;

      final date = DateTime(
        completedAt.year,
        completedAt.month,
        completedAt.day,
      );
      final totals = dailyTotals[date];
      if (totals == null) continue;

      totals.digitalSaleCount++;
      totals.digitalOmzet += sale.sellAmount;
      totals.totalOmzet += sale.sellAmount;
      totals.totalGrossProfit += sale.grossProfit;
      if (sale.paymentMethod == DigitalPaymentMethod.cash) {
        totals.digitalCashSales += sale.sellAmount;
      }
    }

    for (final expense in expenses) {
      final date = DateTime(
        expense.createdAt.year,
        expense.createdAt.month,
        expense.createdAt.day,
      );
      final totals = dailyTotals[date];
      if (totals != null) {
        totals.totalExpenses += expense.amount;
      }
    }

    return MonthlySalesSummary(
      month: monthStart,
      days: dailyTotals.values.map((totals) => totals.toRecap()).toList(),
    );
  }

  Future<Map<String, Map<String, dynamic>>> _fetchKasbonTransactionsMap(
    String startUtc,
    String endUtc,
  ) async {
    final rows = await _client
        .from('customer_debts')
        .select('id, transaction_id, amount, paid_amount, customers(name)')
        .not('transaction_id', 'is', null)
        .gte('created_at', startUtc)
        .lt('created_at', endUtc);

    final map = <String, Map<String, dynamic>>{};
    for (final r in rows as List<dynamic>) {
      final item = r as Map<String, dynamic>;
      final txId = item['transaction_id'] as String?;
      if (txId != null && txId.isNotEmpty) {
        map[txId] = item;
      }
    }
    return map;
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
              status,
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
        if (cDebt?['status'] == 'cancelled') continue;
        final customerMap = cDebt?['customers'] as Map<String, dynamic>?;

        final customerName = (customerMap?['name'] as String?) ?? 'Pelanggan';
        final description =
            (cDebt?['description'] as String?) ?? 'Kasbon Belanja';

        list.add(
          DailyDebtPayment(
            id: item['id'] as String,
            customerName: customerName,
            debtDescription: description,
            amount: (item['amount'] as num).toInt(),
            notes: item['notes'] as String?,
            createdAt: DateTime.parse(item['created_at'] as String).toLocal(),
          ),
        );
      }
      return list;
    } catch (_) {
      return [];
    }
  }
}

class _DailySalesAccumulator {
  final DateTime date;
  int transactionCount = 0;
  int totalOmzet = 0;
  int cashSales = 0;
  int kasbonSales = 0;
  int digitalSaleCount = 0;
  int digitalOmzet = 0;
  int digitalCashSales = 0;
  int totalGrossProfit = 0;
  int totalExpenses = 0;

  _DailySalesAccumulator(this.date);

  DailySalesRecap toRecap() {
    return DailySalesRecap(
      date: date,
      transactionCount: transactionCount,
      totalOmzet: totalOmzet,
      cashSales: cashSales,
      kasbonSales: kasbonSales,
      digitalSaleCount: digitalSaleCount,
      digitalOmzet: digitalOmzet,
      digitalCashSales: digitalCashSales,
      totalGrossProfit: totalGrossProfit,
      totalExpenses: totalExpenses,
    );
  }
}
