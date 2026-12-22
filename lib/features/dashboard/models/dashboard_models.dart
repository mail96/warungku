import '../../digital_sales/models/digital_sale.dart';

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
  final bool isKasbon;
  final String? customerName;
  final int cashCollected;
  final int unpaidDebt;

  const DailyTransaction({
    required this.id,
    required this.totalAmount,
    required this.totalProfit,
    required this.paymentAmount,
    required this.createdAt,
    required this.items,
    this.isKasbon = false,
    this.customerName,
    required this.cashCollected,
    required this.unpaidDebt,
  });

  int get totalCost => totalAmount - totalProfit;
  int get changeAmount => paymentAmount - totalAmount;
  int get totalQty => items.fold(0, (sum, item) => sum + item.qty);

  factory DailyTransaction.fromJson(
    Map<String, dynamic> json, {
    bool isKasbon = false,
    String? customerName,
    int? cashCollected,
    int? unpaidDebt,
  }) {
    final rawItems = (json['transaction_items'] as List<dynamic>?) ?? [];
    final totalAmount = (json['total_amount'] as num).toInt();
    final paymentAmount = (json['payment_amount'] as num).toInt();

    final actualCash =
        cashCollected ?? (isKasbon ? paymentAmount : totalAmount);
    final actualUnpaid = unpaidDebt ??
        (isKasbon ? (totalAmount - actualCash).clamp(0, totalAmount) : 0);

    return DailyTransaction(
      id: json['id'] as String,
      totalAmount: totalAmount,
      totalProfit: (json['total_profit'] as num).toInt(),
      paymentAmount: paymentAmount,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      items: rawItems
          .map((row) => SoldLineItem.fromJson(row as Map<String, dynamic>))
          .toList(),
      isKasbon: isKasbon,
      customerName: customerName,
      cashCollected: actualCash,
      unpaidDebt: actualUnpaid,
    );
  }
}

class DailyDebtPayment {
  final String id;
  final String customerName;
  final String debtDescription;
  final int amount;
  final String? notes;
  final DateTime createdAt;

  const DailyDebtPayment({
    required this.id,
    required this.customerName,
    required this.debtDescription,
    required this.amount,
    this.notes,
    required this.createdAt,
  });
}

class DailySummary {
  final DateTime date;
  final int totalOmzet;
  final int totalHpp;
  final int totalGrossProfit;
  final int totalExpenses;
  final int totalCashSales;
  final int totalDebtPaidToday;
  final int totalNewDebtToday;
  final List<DailyTransaction> transactions;
  final List<DigitalSale> digitalSales;
  final List<DailyDebtPayment> debtPayments;
  final List<ExpenseItem> expenses;

  const DailySummary({
    required this.date,
    required this.totalOmzet,
    required this.totalHpp,
    required this.totalGrossProfit,
    required this.totalExpenses,
    required this.totalCashSales,
    required this.totalDebtPaidToday,
    required this.totalNewDebtToday,
    required this.transactions,
    required this.digitalSales,
    required this.debtPayments,
    required this.expenses,
  });

  /// Laba Bersih Usaha (Omzet − HPP − Operasional)
  int get netProfit => totalGrossProfit - totalExpenses;
  bool get isNetLoss => netProfit < 0;

  /// Uang tunai dari kasir/digital dan pelunasan kasbon yang masuk hari ini.
  int get totalCashIn => totalCashSales + totalDebtPaidToday;

  /// Uang Kas Bersih di Laci Kasir Hari Ini (Total Uang Masuk − Pengeluaran Operasional)
  int get netCashInDrawer => totalCashIn - totalExpenses;
  bool get isDrawerNegative => netCashInDrawer < 0;

  int get transactionCount => transactions.length;
  int get totalTransactionCount => transactions.length + digitalSales.length;
  int get totalDigitalOmzet =>
      digitalSales.fold(0, (sum, sale) => sum + sale.sellAmount);
  int get totalDigitalHpp =>
      digitalSales.fold(0, (sum, sale) => sum + sale.costAmount);
  int get totalDigitalGrossProfit =>
      digitalSales.fold(0, (sum, sale) => sum + sale.grossProfit);
  int get digitalCashSales => digitalSales
      .where((sale) => sale.paymentMethod == DigitalPaymentMethod.cash)
      .fold(0, (sum, sale) => sum + sale.sellAmount);
}

class DailySalesRecap {
  final DateTime date;
  final int transactionCount;
  final int totalOmzet;
  final int cashSales;
  final int kasbonSales;
  final int digitalSaleCount;
  final int digitalOmzet;
  final int digitalCashSales;
  final int totalGrossProfit;
  final int totalExpenses;

  const DailySalesRecap({
    required this.date,
    required this.transactionCount,
    required this.totalOmzet,
    required this.cashSales,
    required this.kasbonSales,
    this.digitalSaleCount = 0,
    this.digitalOmzet = 0,
    this.digitalCashSales = 0,
    required this.totalGrossProfit,
    required this.totalExpenses,
  });

  int get totalHpp => totalOmzet - totalGrossProfit;
  int get netProfit => totalGrossProfit - totalExpenses;
  bool get isNetLoss => netProfit < 0;
}

class MonthlySalesSummary {
  final DateTime month;
  final List<DailySalesRecap> days;

  const MonthlySalesSummary({
    required this.month,
    required this.days,
  });

  int get totalTransactionCount => days.fold(
        0,
        (sum, day) => sum + day.transactionCount + day.digitalSaleCount,
      );
  int get totalOmzet => days.fold(0, (sum, day) => sum + day.totalOmzet);
  int get totalCashSales => days.fold(0, (sum, day) => sum + day.cashSales);
  int get totalKasbonSales => days.fold(0, (sum, day) => sum + day.kasbonSales);
  int get totalDigitalOmzet =>
      days.fold(0, (sum, day) => sum + day.digitalOmzet);
  int get totalDigitalSaleCount =>
      days.fold(0, (sum, day) => sum + day.digitalSaleCount);
  int get totalDigitalCashSales =>
      days.fold(0, (sum, day) => sum + day.digitalCashSales);
  int get totalGrossProfit =>
      days.fold(0, (sum, day) => sum + day.totalGrossProfit);
  int get totalHpp => totalOmzet - totalGrossProfit;
  int get totalExpenses => days.fold(0, (sum, day) => sum + day.totalExpenses);
  int get netProfit => totalGrossProfit - totalExpenses;
  bool get isNetLoss => netProfit < 0;
}
