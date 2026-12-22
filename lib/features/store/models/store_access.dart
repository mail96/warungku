enum StoreRole { owner, cashier }

class StoreAccess {
  final String ownerId;
  final String userId;
  final StoreRole role;
  final String storeName;
  final String? ownerName;
  final String? address;
  final String? phone;

  const StoreAccess({
    required this.ownerId,
    required this.userId,
    required this.role,
    required this.storeName,
    this.ownerName,
    this.address,
    this.phone,
  });

  bool get isOwner => role == StoreRole.owner;
  bool get isCashier => role == StoreRole.cashier;

  factory StoreAccess.fromJson({
    required Map<String, dynamic> membership,
    required Map<String, dynamic> profile,
    required String userId,
  }) {
    return StoreAccess(
      ownerId: membership['owner_id'] as String,
      userId: userId,
      role: membership['role'] == 'owner' ? StoreRole.owner : StoreRole.cashier,
      storeName: (profile['store_name'] as String?) ?? 'Warung Saya',
      ownerName: profile['owner_name'] as String?,
      address: profile['address'] as String?,
      phone: profile['phone'] as String?,
    );
  }
}

class StoreMember {
  final String id;
  final String userId;
  final String email;
  final StoreRole role;
  final bool isActive;
  final DateTime createdAt;

  const StoreMember({
    required this.id,
    required this.userId,
    required this.email,
    required this.role,
    required this.isActive,
    required this.createdAt,
  });

  factory StoreMember.fromJson(Map<String, dynamic> json) {
    return StoreMember(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      email: json['email'] as String,
      role: json['role'] == 'owner' ? StoreRole.owner : StoreRole.cashier,
      isActive: json['is_active'] as bool,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
    );
  }
}
