class ExpenseItem {
  final String id;
  final String title;
  final int amount;
  final DateTime createdAt;

  const ExpenseItem({
    required this.id,
    required this.title,
    required this.amount,
    required this.createdAt,
  });

  factory ExpenseItem.fromJson(Map<String, dynamic> json) {
    return ExpenseItem(
      id: json['id'] as String,
      title: json['title'] as String,
      amount: (json['amount'] as num).toInt(),
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
    );
  }
}

class SoldLineItem {
  final String id;
  final String productName;
  final String unit;
  final int qty;
  final int buyPriceAtSale;
  final int sellPriceAtSale;

  const SoldLineItem({
    required this.id,
    required this.productName,
    required this.unit,
    required this.qty,
    required this.buyPriceAtSale,
    required this.sellPriceAtSale,
  });

  int get subtotalSell => sellPriceAtSale * qty;
  int get subtotalCost => buyPriceAtSale * qty;
  int get subtotalProfit => (sellPriceAtSale - buyPriceAtSale) * qty;

  factory SoldLineItem.fromJson(Map<String, dynamic> json) {
    final productMap = json['products'] as Map<String, dynamic>?;
    return SoldLineItem(
      id: json['id'] as String,
      productName: (productMap?['name'] as String?) ?? 'Produk Terhapus',
      unit: (productMap?['unit'] as String?) ?? 'pcs',
      qty: (json['qty'] as num).toInt(),
      buyPriceAtSale: (json['buy_price_at_sale'] as num).toInt(),
      sellPriceAtSale: (json['sell_price_at_sale'] as num).toInt(),
    );
  }
}

class DailyTransaction {
  final String id;
  final int totalAmount;
  final int totalProfit;
  final int paymentAmount;
  final DateTime createdAt;
  final List<SoldLineItem> items;

  const DailyTransaction({
    required this.id,
    required this.totalAmount,
    required this.totalProfit,
    required this.paymentAmount,
    required this.createdAt,
    required this.items,
  });

  int get totalCost => totalAmount - totalProfit;
  int get changeAmount => paymentAmount - totalAmount;
  int get totalQty => items.fold(0, (sum, item) => sum + item.qty);

  factory DailyTransaction.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['transaction_items'] as List<dynamic>?) ?? [];
    return DailyTransaction(
      id: json['id'] as String,
      totalAmount: (json['total_amount'] as num).toInt(),
      totalProfit: (json['total_profit'] as num).toInt(),
      paymentAmount: (json['payment_amount'] as num).toInt(),
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      items: rawItems
          .map((row) => SoldLineItem.fromJson(row as Map<String, dynamic>))
          .toList(),
    );
  }
}

class DailySummary {
  final DateTime date;
  final int totalOmzet;
  final int totalHpp;
  final int totalGrossProfit;
  final int totalExpenses;
  final List<DailyTransaction> transactions;
  final List<ExpenseItem> expenses;

  const DailySummary({
    required this.date,
    required this.totalOmzet,
    required this.totalHpp,
    required this.totalGrossProfit,
    required this.totalExpenses,
    required this.transactions,
    required this.expenses,
  });

  int get netProfit => totalGrossProfit - totalExpenses;
  bool get isNetLoss => netProfit < 0;
  int get transactionCount => transactions.length;
}
