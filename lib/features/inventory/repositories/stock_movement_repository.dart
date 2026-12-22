import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/stock_movement.dart';

class StockMovementRepository {
  final SupabaseClient _client;

  StockMovementRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  Future<List<StockMovement>> fetchMovements({
    String? productId,
    int limit = 100,
  }) async {
    var query = _client.from('stock_movements').select(
          'id, product_id, product_name, unit, quantity_change, '
          'stock_before, stock_after, reason, notes, created_at',
        );

    if (productId != null) {
      query = query.eq('product_id', productId);
    }

    final rows = await query.order('created_at', ascending: false).limit(limit);

    return (rows as List<dynamic>)
        .map((row) => StockMovement.fromJson(row as Map<String, dynamic>))
        .toList();
  }
}
