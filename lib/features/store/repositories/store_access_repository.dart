import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/store_access.dart';

class StoreAccessRepository {
  final SupabaseClient _client;

  StoreAccessRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  Future<StoreAccess> fetchAccess() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('Sesi login tidak ditemukan.');
    }

    final membership = await _client
        .from('store_members')
        .select('owner_id, role')
        .eq('user_id', user.id)
        .eq('is_active', true)
        .maybeSingle();

    if (membership == null) {
      throw StateError('Akun belum terdaftar sebagai anggota warung.');
    }

    final ownerId = membership['owner_id'] as String;
    final profile = await _client
        .from('store_profiles')
        .select('store_name, owner_name, address, phone')
        .eq('owner_id', ownerId)
        .maybeSingle();

    if (profile == null) {
      throw StateError('Profil warung belum tersedia.');
    }

    return StoreAccess.fromJson(
      membership: membership,
      profile: profile,
      userId: user.id,
    );
  }

  Future<StoreAccess> updateProfile({
    required StoreAccess access,
    required String storeName,
    String? ownerName,
    String? address,
    String? phone,
  }) async {
    if (!access.isOwner) {
      throw StateError('Hanya pemilik yang dapat mengubah profil warung.');
    }

    final trimmedStoreName = storeName.trim();
    if (trimmedStoreName.isEmpty) {
      throw ArgumentError('Nama warung wajib diisi.');
    }

    final row = await _client
        .from('store_profiles')
        .update({
          'store_name': trimmedStoreName,
          'owner_name':
              ownerName?.trim().isEmpty == true ? null : ownerName?.trim(),
          'address': address?.trim().isEmpty == true ? null : address?.trim(),
          'phone': phone?.trim().isEmpty == true ? null : phone?.trim(),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('owner_id', access.ownerId)
        .select('store_name, owner_name, address, phone')
        .single();

    return StoreAccess.fromJson(
      membership: {'owner_id': access.ownerId, 'role': 'owner'},
      profile: row,
      userId: access.userId,
    );
  }

  Future<List<StoreMember>> fetchMembers(String ownerId) async {
    final rows = await _client
        .from('store_members')
        .select('id, user_id, email, role, is_active, created_at')
        .eq('owner_id', ownerId)
        .order('created_at', ascending: true);

    return (rows as List<dynamic>)
        .map((row) => StoreMember.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  Future<void> inviteCashier({
    required String ownerId,
    required String email,
  }) async {
    final response = await _client.functions.invoke(
      'invite-store-member',
      body: {
        'owner_id': ownerId,
        'email': email.trim().toLowerCase(),
      },
    );

    if (response.data is! Map || (response.data as Map)['success'] != true) {
      throw StateError('Undangan kasir gagal dikirim.');
    }
  }

  Future<void> deactivateMember({
    required String ownerId,
    required String memberId,
  }) async {
    await _client
        .from('store_members')
        .update({
          'is_active': false,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('owner_id', ownerId)
        .eq('id', memberId);
  }
}
