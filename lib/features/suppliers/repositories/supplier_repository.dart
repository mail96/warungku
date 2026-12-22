import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/supplier.dart';

class SupplierRepository {
  final SupabaseClient _client;

  SupplierRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  Future<List<Supplier>> fetchSuppliers() async {
    final rows =
        await _client.from('suppliers').select().order('name', ascending: true);

    return (rows as List<dynamic>)
        .map((row) => Supplier.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  Future<Supplier> createSupplier({
    required String name,
    required String category,
    required String? whatsappNumber,
    required int? leadTimeDays,
    required String? notes,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError('Nama supplier wajib diisi.');
    }
    if (leadTimeDays != null && leadTimeDays < 0) {
      throw ArgumentError('Estimasi waktu kirim tidak boleh negatif.');
    }

    final row = await _client
        .from('suppliers')
        .insert(_payload(
          name: cleanName,
          category: category,
          whatsappNumber: whatsappNumber,
          leadTimeDays: leadTimeDays,
          notes: notes,
        ))
        .select()
        .single();

    return Supplier.fromJson(row);
  }

  Future<Supplier> updateSupplier({
    required String id,
    required String name,
    required String category,
    required String? whatsappNumber,
    required int? leadTimeDays,
    required String? notes,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError('Nama supplier wajib diisi.');
    }
    if (leadTimeDays != null && leadTimeDays < 0) {
      throw ArgumentError('Estimasi waktu kirim tidak boleh negatif.');
    }

    final row = await _client
        .from('suppliers')
        .update({
          ..._payload(
            name: cleanName,
            category: category,
            whatsappNumber: whatsappNumber,
            leadTimeDays: leadTimeDays,
            notes: notes,
          ),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id)
        .select()
        .single();

    return Supplier.fromJson(row);
  }

  Future<Supplier> setActive({
    required String id,
    required bool isActive,
  }) async {
    final row = await _client
        .from('suppliers')
        .update({
          'is_active': isActive,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id)
        .select()
        .single();

    return Supplier.fromJson(row);
  }

  Map<String, dynamic> _payload({
    required String name,
    required String category,
    required String? whatsappNumber,
    required int? leadTimeDays,
    required String? notes,
  }) {
    return {
      'name': name,
      'category': category.trim().isEmpty ? 'Umum' : category.trim(),
      'whatsapp_number': _optionalText(whatsappNumber),
      'lead_time_days': leadTimeDays,
      'notes': _optionalText(notes),
    };
  }

  String? _optionalText(String? value) {
    final clean = value?.trim();
    return clean == null || clean.isEmpty ? null : clean;
  }
}
