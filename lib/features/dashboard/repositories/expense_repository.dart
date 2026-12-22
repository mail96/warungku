import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/dashboard_models.dart';

class ExpenseRepository {
  final SupabaseClient _client;

  ExpenseRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  Future<List<ExpenseItem>> fetchExpensesByDate(DateTime localDate) async {
    final startLocal = DateTime(localDate.year, localDate.month, localDate.day);
    final endLocalExclusive =
        DateTime(localDate.year, localDate.month, localDate.day + 1);
    return fetchExpensesBetween(startLocal, endLocalExclusive);
  }

  Future<List<ExpenseItem>> fetchExpensesBetween(
    DateTime localStart,
    DateTime localEndExclusive,
  ) async {
    final startLocal =
        DateTime(localStart.year, localStart.month, localStart.day);
    final endLocal = DateTime(
        localEndExclusive.year, localEndExclusive.month, localEndExclusive.day);

    final rows = await _client
        .from('expenses')
        .select('id, title, amount, created_at')
        .gte('created_at', startLocal.toUtc().toIso8601String())
        .lt('created_at', endLocal.toUtc().toIso8601String())
        .order('created_at', ascending: false);

    return (rows as List<dynamic>)
        .map((row) => ExpenseItem.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  Future<ExpenseItem> addExpense({
    required String title,
    required int amount,
    DateTime? customDate,
  }) async {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      throw ArgumentError('Keterangan pengeluaran wajib diisi');
    }
    if (amount <= 0) {
      throw ArgumentError('Nominal pengeluaran harus lebih dari 0');
    }

    final payload = <String, dynamic>{
      'title': trimmedTitle,
      'amount': amount,
    };

    if (customDate != null) {
      final now = DateTime.now();
      final isDifferentDay = customDate.year != now.year ||
          customDate.month != now.month ||
          customDate.day != now.day;
      if (isDifferentDay) {
        final backdated = DateTime(
          customDate.year,
          customDate.month,
          customDate.day,
          12,
          0,
        );
        payload['created_at'] = backdated.toUtc().toIso8601String();
      }
    }

    final inserted = await _client
        .from('expenses')
        .insert(payload)
        .select('id, title, amount, created_at')
        .single();

    return ExpenseItem.fromJson(inserted);
  }

  Future<void> deleteExpense(String expenseId) async {
    await _client.from('expenses').delete().eq('id', expenseId);
  }
}
