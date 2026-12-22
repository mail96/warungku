enum DebtStatus { unpaid, partial, paid, cancelled }

class CustomerDebt {
  final String id;
  final String? userId;
  final String customerId;
  final String? transactionId;
  final String description;
  final int amount;
  final int paidAmount;
  final DebtStatus status;
  final DateTime? dueDate;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const CustomerDebt({
    required this.id,
    this.userId,
    required this.customerId,
    this.transactionId,
    required this.description,
    required this.amount,
    required this.paidAmount,
    required this.status,
    this.dueDate,
    required this.createdAt,
    this.updatedAt,
  });

  int get remainingAmount => amount - paidAmount;
  bool get isPaid => status == DebtStatus.paid || remainingAmount <= 0;
  bool get isPartial => status == DebtStatus.partial;
  bool get isUnpaid => status == DebtStatus.unpaid;
  bool get isCancelled => status == DebtStatus.cancelled;

  factory CustomerDebt.fromJson(Map<String, dynamic> json) {
    final statusStr = json['status'] as String? ?? 'unpaid';
    final status = DebtStatus.values.firstWhere(
      (e) => e.name == statusStr,
      orElse: () => DebtStatus.unpaid,
    );

    return CustomerDebt(
      id: json['id'] as String,
      userId: json['user_id'] as String?,
      customerId: json['customer_id'] as String,
      transactionId: json['transaction_id'] as String?,
      description: json['description'] as String,
      amount: (json['amount'] as num).toInt(),
      paidAmount: (json['paid_amount'] as num?)?.toInt() ?? 0,
      status: status,
      dueDate: json['due_date'] != null
          ? DateTime.parse(json['due_date'] as String).toLocal()
          : null,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String).toLocal()
          : null,
    );
  }
}

class DebtPayment {
  final String id;
  final String? userId;
  final String debtId;
  final int amount;
  final String? notes;
  final DateTime createdAt;

  const DebtPayment({
    required this.id,
    this.userId,
    required this.debtId,
    required this.amount,
    this.notes,
    required this.createdAt,
  });

  factory DebtPayment.fromJson(Map<String, dynamic> json) {
    return DebtPayment(
      id: json['id'] as String,
      userId: json['user_id'] as String?,
      debtId: json['debt_id'] as String,
      amount: (json['amount'] as num).toInt(),
      notes: json['notes'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
    );
  }
}
