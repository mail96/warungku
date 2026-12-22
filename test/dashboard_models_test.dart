import 'package:flutter_test/flutter_test.dart';
import 'package:warungku/features/digital_sales/models/digital_sale.dart';
import 'package:warungku/features/dashboard/models/dashboard_models.dart';

void main() {
  group('MonthlySalesSummary', () {
    test('aggregates daily sales, payment types, profit, and expenses', () {
      final summary = MonthlySalesSummary(
        month: DateTime(2026, 12),
        days: [
          DailySalesRecap(
            date: DateTime(2026, 12, 1),
            transactionCount: 2,
            totalOmzet: 200000,
            cashSales: 150000,
            kasbonSales: 50000,
            totalGrossProfit: 40000,
            totalExpenses: 10000,
          ),
          DailySalesRecap(
            date: DateTime(2026, 12, 2),
            transactionCount: 1,
            totalOmzet: 100000,
            cashSales: 70000,
            kasbonSales: 30000,
            totalGrossProfit: 10000,
            totalExpenses: 20000,
          ),
        ],
      );

      expect(summary.totalTransactionCount, 3);
      expect(summary.totalOmzet, 300000);
      expect(summary.totalCashSales, 220000);
      expect(summary.totalKasbonSales, 80000);
      expect(summary.totalHpp, 250000);
      expect(summary.totalGrossProfit, 50000);
      expect(summary.totalExpenses, 30000);
      expect(summary.netProfit, 20000);
      expect(summary.isNetLoss, isFalse);
    });

    test('marks a negative net profit as a loss', () {
      final recap = DailySalesRecap(
        date: DateTime(2026, 12, 1),
        transactionCount: 1,
        totalOmzet: 10000,
        cashSales: 10000,
        kasbonSales: 0,
        totalGrossProfit: 2000,
        totalExpenses: 3000,
      );

      expect(recap.totalHpp, 8000);
      expect(recap.netProfit, -1000);
      expect(recap.isNetLoss, isTrue);
    });

    test('includes successful digital sales in monthly totals', () {
      final summary = MonthlySalesSummary(
        month: DateTime(2026, 12),
        days: [
          DailySalesRecap(
            date: DateTime(2026, 12, 1),
            transactionCount: 1,
            totalOmzet: 15000,
            cashSales: 10000,
            kasbonSales: 0,
            digitalSaleCount: 1,
            digitalOmzet: 5000,
            digitalCashSales: 5000,
            totalGrossProfit: 3000,
            totalExpenses: 1000,
          ),
        ],
      );

      expect(summary.totalTransactionCount, 2);
      expect(summary.totalOmzet, 15000);
      expect(summary.totalDigitalSaleCount, 1);
      expect(summary.totalDigitalOmzet, 5000);
      expect(summary.totalDigitalCashSales, 5000);
      expect(summary.totalHpp, 12000);
      expect(summary.netProfit, 2000);
    });

    test('includes digital margin and cash sales in daily totals', () {
      final summary = DailySummary(
        date: DateTime(2026, 12, 1),
        totalOmzet: 15000,
        totalHpp: 12000,
        totalGrossProfit: 3000,
        totalExpenses: 0,
        totalCashSales: 5000,
        totalDebtPaidToday: 0,
        totalNewDebtToday: 0,
        transactions: const [],
        digitalSales: [
          DigitalSale(
            id: 'digital-1',
            category: 'Pulsa',
            description: 'Pulsa 10 ribu',
            costAmount: 9000,
            sellAmount: 10000,
            paymentMethod: DigitalPaymentMethod.cash,
            status: DigitalSaleStatus.success,
            createdAt: DateTime(2026, 12, 1),
            completedAt: DateTime(2026, 12, 1),
          ),
        ],
        debtPayments: const [],
        expenses: const [],
      );

      expect(summary.totalTransactionCount, 1);
      expect(summary.totalDigitalOmzet, 10000);
      expect(summary.totalDigitalHpp, 9000);
      expect(summary.totalDigitalGrossProfit, 1000);
      expect(summary.digitalCashSales, 10000);
    });
  });
}
