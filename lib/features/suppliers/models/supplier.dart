class Supplier {
  final String id;
  final String name;
  final String category;
  final String? whatsappNumber;
  final int? leadTimeDays;
  final String? notes;
  final bool isActive;

  const Supplier({
    required this.id,
    required this.name,
    required this.category,
    required this.whatsappNumber,
    required this.leadTimeDays,
    required this.notes,
    required this.isActive,
  });

  factory Supplier.fromJson(Map<String, dynamic> json) {
    return Supplier(
      id: json['id'] as String,
      name: json['name'] as String,
      category: (json['category'] as String?) ?? 'Umum',
      whatsappNumber: json['whatsapp_number'] as String?,
      leadTimeDays: (json['lead_time_days'] as num?)?.toInt(),
      notes: json['notes'] as String?,
      isActive: (json['is_active'] as bool?) ?? true,
    );
  }
}
