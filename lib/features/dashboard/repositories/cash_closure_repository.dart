import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/cash_closure.dart';

class CashClosureRepository {
  final SupabaseClient _client;

  CashClosureRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  Future<CashClosure?> fetchForDate(DateTime localDate) async {
    final date = DateTime(localDate.year, localDate.month, localDate.day);
    final row = await _client
        .from('cash_closures')
        .select()
        .eq('closure_date', date.toIso8601String().substring(0, 10))
        .maybeSingle();

    return row == null ? null : CashClosure.fromJson(row);
  }

  Future<CashClosure> saveClosure({
    required DateTime closureDate,
    required int openingCash,
    required int totalCashIn,
    required int totalExpenses,
    required int countedCash,
    String? notes,
  }) async {
    final expectedCash = openingCash + totalCashIn - totalExpenses;
    if (expectedCash < 0) {
      throw ArgumentError(
        'Kas awal dan pemasukan tidak cukup untuk pengeluaran hari ini.',
      );
    }

    final date = DateTime(
      closureDate.year,
      closureDate.month,
      closureDate.day,
    );
    final payload = <String, dynamic>{
      'closure_date': date.toIso8601String().substring(0, 10),
      'opening_cash': openingCash,
      'total_cash_in': totalCashIn,
      'total_expenses': totalExpenses,
      'expected_cash': expectedCash,
      'counted_cash': countedCash,
      'difference': countedCash - expectedCash,
      'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    final row = await _client
        .from('cash_closures')
        .upsert(payload, onConflict: 'user_id,closure_date')
        .select()
        .single();

    return CashClosure.fromJson(row);
  }
}
