import 'package:flutter_test/flutter_test.dart';
import 'package:warungku/features/debts/models/customer_model.dart';
import 'package:warungku/features/debts/models/debt_model.dart';

void main() {
  group('Debt Model Calculation Tests', () {
    test('CustomerDebt calculates remainingAmount and status correctly', () {
      final debt = CustomerDebt(
        id: 'debt-1',
        customerId: 'cust-1',
        description: 'Beras 5kg',
        amount: 75000,
        paidAmount: 25000,
        status: DebtStatus.partial,
        createdAt: DateTime(2026, 11, 26),
        updatedAt: null,
      );

      expect(debt.remainingAmount, 50000);
      expect(debt.isPartial, true);
      expect(debt.isPaid, false);
    });

    test('CustomerWithDebt calculates remainingDebt and debt status correctly', () {
      final customer = Customer(
        id: 'cust-1',
        name: 'Pak Budi',
        phone: '08123456789',
        address: 'Blok A No 12',
        createdAt: DateTime(2026, 11, 26),
      );

      final summary = CustomerWithDebt(
        customer: customer,
        totalDebt: 150000,
        totalPaid: 50000,
        unpaidCount: 2,
      );

      expect(summary.remainingDebt, 100000);
      expect(summary.hasRemainingDebt, true);
    });
  });
}
