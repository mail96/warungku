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
      _expenseRepository.fetchExpensesByDate(localDate),
    ]);

    final txRows = results[0] as List<dynamic>;
    final expenses = results[1] as List<ExpenseItem>;

    final transactions = txRows
        .map((row) => DailyTransaction.fromJson(row as Map<String, dynamic>))
        .toList();

    final totalOmzet =
        transactions.fold<int>(0, (sum, tx) => sum + tx.totalAmount);
    final totalGrossProfit =
        transactions.fold<int>(0, (sum, tx) => sum + tx.totalProfit);
    final totalHpp = totalOmzet - totalGrossProfit;
    final totalExpenses =
        expenses.fold<int>(0, (sum, item) => sum + item.amount);

    return DailySummary(
      date: startLocal,
      totalOmzet: totalOmzet,
      totalHpp: totalHpp,
      totalGrossProfit: totalGrossProfit,
      totalExpenses: totalExpenses,
      transactions: transactions,
      expenses: expenses,
    );
  }
}
