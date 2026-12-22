import 'package:supabase_flutter/supabase_flutter.dart';

class TransactionRepository {
  final SupabaseClient _client;

  TransactionRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  Future<void> voidTransaction({
    required String transactionId,
    required String reason,
  }) async {
    final trimmedReason = reason.trim();
    if (trimmedReason.isEmpty) {
      throw ArgumentError('Alasan pembatalan wajib diisi');
    }

    await _client.rpc(
      'void_transaction',
      params: {
        'p_transaction_id': transactionId,
        'p_reason': trimmedReason,
      },
    );
  }
}
