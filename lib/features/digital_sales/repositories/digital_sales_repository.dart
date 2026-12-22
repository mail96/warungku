import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/digital_sale.dart';

class DigitalSalesRepository {
  final SupabaseClient _client;

  DigitalSalesRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  Future<List<DigitalSale>> fetchRecent({int limit = 30}) async {
    final rows = await _client
        .from('digital_sales')
        .select()
        .order('created_at', ascending: false)
        .limit(limit);

    return (rows as List<dynamic>)
        .map((row) => DigitalSale.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  Future<List<DigitalSale>> fetchSuccessfulBetween(
    DateTime localStart,
    DateTime localEndExclusive,
  ) async {
    final start = DateTime(localStart.year, localStart.month, localStart.day);
    final end = DateTime(
      localEndExclusive.year,
      localEndExclusive.month,
      localEndExclusive.day,
    );
    final rows = await _client
        .from('digital_sales')
        .select()
        .eq('status', DigitalSaleStatus.success.name)
        .gte('completed_at', start.toUtc().toIso8601String())
        .lt('completed_at', end.toUtc().toIso8601String())
        .order('completed_at', ascending: false);

    return (rows as List<dynamic>)
        .map((row) => DigitalSale.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  Future<DigitalSale> createSale({
    required String category,
    required String description,
    required int costAmount,
    required int sellAmount,
    required DigitalPaymentMethod paymentMethod,
    required DigitalSaleStatus status,
    String? provider,
    String? customerReference,
    String? providerReference,
    String? notes,
  }) async {
    final cleanCategory = category.trim();
    final cleanDescription = description.trim();
    if (cleanCategory.isEmpty) {
      throw ArgumentError('Kategori penjualan wajib dipilih');
    }
    if (cleanDescription.isEmpty) {
      throw ArgumentError('Rincian produk atau jasa wajib diisi');
    }
    if (costAmount < 0) {
      throw ArgumentError('Modal tidak boleh kurang dari 0');
    }
    if (sellAmount <= 0) {
      throw ArgumentError('Harga jual harus lebih dari 0');
    }

    final now = DateTime.now().toUtc().toIso8601String();
    final inserted = await _client
        .from('digital_sales')
        .insert(<String, dynamic>{
          'category': cleanCategory,
          'description': cleanDescription,
          'provider': _optionalText(provider),
          'customer_reference': _optionalText(customerReference),
          'provider_reference': _optionalText(providerReference),
          'cost_amount': costAmount,
          'sell_amount': sellAmount,
          'payment_method': paymentMethod.name,
          'status': status.name,
          'completed_at': status == DigitalSaleStatus.success ? now : null,
          'notes': _optionalText(notes),
        })
        .select()
        .single();

    return DigitalSale.fromJson(inserted);
  }

  Future<DigitalSale> updateStatus({
    required String saleId,
    required DigitalSaleStatus status,
  }) async {
    if (status == DigitalSaleStatus.pending) {
      throw ArgumentError('Status transaksi tidak dapat dikembalikan ke pending');
    }

    final now = DateTime.now().toUtc().toIso8601String();
    final updated = await _client
        .from('digital_sales')
        .update(<String, dynamic>{
          'status': status.name,
          'completed_at': status == DigitalSaleStatus.success ? now : null,
          'updated_at': now,
        })
        .eq('id', saleId)
        .eq('status', DigitalSaleStatus.pending.name)
        .select()
        .maybeSingle();

    if (updated == null) {
      throw StateError('Transaksi tidak ditemukan atau statusnya sudah berubah.');
    }
    return DigitalSale.fromJson(updated);
  }

  String? _optionalText(String? value) {
    final clean = value?.trim();
    return clean == null || clean.isEmpty ? null : clean;
  }
}
