class CashClosure {
  final String id;
  final DateTime closureDate;
  final int openingCash;
  final int totalCashIn;
  final int totalExpenses;
  final int expectedCash;
  final int countedCash;
  final int difference;
  final String? notes;
  final DateTime closedAt;

  const CashClosure({
    required this.id,
    required this.closureDate,
    required this.openingCash,
    required this.totalCashIn,
    required this.totalExpenses,
    required this.expectedCash,
    required this.countedCash,
    required this.difference,
    required this.notes,
    required this.closedAt,
  });

  factory CashClosure.fromJson(Map<String, dynamic> json) {
    return CashClosure(
      id: json['id'] as String,
      closureDate: DateTime.parse(json['closure_date'] as String),
      openingCash: (json['opening_cash'] as num).toInt(),
      totalCashIn: (json['total_cash_in'] as num).toInt(),
      totalExpenses: (json['total_expenses'] as num).toInt(),
      expectedCash: (json['expected_cash'] as num).toInt(),
      countedCash: (json['counted_cash'] as num).toInt(),
      difference: (json['difference'] as num).toInt(),
      notes: json['notes'] as String?,
      closedAt: DateTime.parse(json['closed_at'] as String).toLocal(),
    );
  }
}
