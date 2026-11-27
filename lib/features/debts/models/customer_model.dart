class Customer {
  final String id;
  final String? userId;
  final String name;
  final String? phone;
  final String? address;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const Customer({
    required this.id,
    this.userId,
    required this.name,
    this.phone,
    this.address,
    required this.createdAt,
    this.updatedAt,
  });

  factory Customer.fromJson(Map<String, dynamic> json) {
    return Customer(
      id: json['id'] as String,
      userId: json['user_id'] as String?,
      name: json['name'] as String,
      phone: json['phone'] as String?,
      address: json['address'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String).toLocal()
          : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name.trim(),
      'phone': (phone == null || phone!.trim().isEmpty) ? null : phone!.trim(),
      'address': (address == null || address!.trim().isEmpty)
          ? null
          : address!.trim(),
    };
  }
}

class CustomerWithDebt {
  final Customer customer;
  final int totalDebt;
  final int totalPaid;
  final int unpaidCount;
  final DateTime? lastDebtDate;

  const CustomerWithDebt({
    required this.customer,
    required this.totalDebt,
    required this.totalPaid,
    required this.unpaidCount,
    this.lastDebtDate,
  });

  int get remainingDebt => totalDebt - totalPaid;
  bool get hasRemainingDebt => remainingDebt > 0;
}
