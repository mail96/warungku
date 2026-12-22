enum DigitalSaleStatus { pending, success, failed }

enum DigitalPaymentMethod { cash, qris, transfer, other }

class DigitalSale {
  final String id;
  final String category;
  final String description;
  final String? provider;
  final String? customerReference;
  final String? providerReference;
  final String? notes;
  final int costAmount;
  final int sellAmount;
  final DigitalPaymentMethod paymentMethod;
  final DigitalSaleStatus status;
  final DateTime createdAt;
  final DateTime? completedAt;

  const DigitalSale({
    required this.id,
    required this.category,
    required this.description,
    this.provider,
    this.customerReference,
    this.providerReference,
    this.notes,
    required this.costAmount,
    required this.sellAmount,
    required this.paymentMethod,
    required this.status,
    required this.createdAt,
    this.completedAt,
  });

  int get grossProfit => sellAmount - costAmount;

  factory DigitalSale.fromJson(Map<String, dynamic> json) {
    return DigitalSale(
      id: json['id'] as String,
      category: json['category'] as String,
      description: json['description'] as String,
      provider: json['provider'] as String?,
      customerReference: json['customer_reference'] as String?,
      providerReference: json['provider_reference'] as String?,
      notes: json['notes'] as String?,
      costAmount: (json['cost_amount'] as num).toInt(),
      sellAmount: (json['sell_amount'] as num).toInt(),
      paymentMethod: DigitalPaymentMethod.values.firstWhere(
        (method) => method.name == json['payment_method'],
      ),
      status: DigitalSaleStatus.values.firstWhere(
        (status) => status.name == json['status'],
      ),
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      completedAt: json['completed_at'] == null
          ? null
          : DateTime.parse(json['completed_at'] as String).toLocal(),
    );
  }
}

extension DigitalSaleStatusLabel on DigitalSaleStatus {
  String get label => switch (this) {
        DigitalSaleStatus.pending => 'MENUNGGU',
        DigitalSaleStatus.success => 'BERHASIL',
        DigitalSaleStatus.failed => 'GAGAL',
      };
}

extension DigitalPaymentMethodLabel on DigitalPaymentMethod {
  String get label => switch (this) {
        DigitalPaymentMethod.cash => 'Tunai',
        DigitalPaymentMethod.qris => 'QRIS',
        DigitalPaymentMethod.transfer => 'Transfer',
        DigitalPaymentMethod.other => 'Non-tunai lainnya',
      };
}
