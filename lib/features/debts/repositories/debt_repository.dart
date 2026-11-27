import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/customer_model.dart';
import '../models/debt_model.dart';

class DebtRepository {
  final SupabaseClient _client;

  DebtRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  /// Mengambil semua pelanggan beserta ringkasan total hutang masing-masing
  Future<List<CustomerWithDebt>> fetchCustomersWithDebtSummary() async {
    final results = await Future.wait<dynamic>([
      _client.from('customers').select().order('name', ascending: true),
      _client
          .from('customer_debts')
          .select('id, customer_id, amount, paid_amount, status, created_at')
          .order('created_at', ascending: false),
    ]);

    final rawCustomers = results[0] as List<dynamic>;
    final rawDebts = results[1] as List<dynamic>;

    // Petakan hutang per customer_id
    final debtsByCustomer = <String, List<Map<String, dynamic>>>{};
    for (final item in rawDebts) {
      final map = item as Map<String, dynamic>;
      final cId = map['customer_id'] as String;
      debtsByCustomer.putIfAbsent(cId, () => []).add(map);
    }

    final list = <CustomerWithDebt>[];
    for (final item in rawCustomers) {
      final cJson = item as Map<String, dynamic>;
      final customer = Customer.fromJson(cJson);
      final customerDebts = debtsByCustomer[customer.id] ?? [];

      int totalDebt = 0;
      int totalPaid = 0;
      int unpaidCount = 0;
      DateTime? latestDate;

      for (final d in customerDebts) {
        final amount = (d['amount'] as num).toInt();
        final paid = (d['paid_amount'] as num?)?.toInt() ?? 0;
        final status = d['status'] as String? ?? 'unpaid';

        totalDebt += amount;
        totalPaid += paid;
        if (status != 'paid' && (amount - paid) > 0) {
          unpaidCount++;
        }

        final dDate = DateTime.parse(d['created_at'] as String).toLocal();
        if (latestDate == null || dDate.isAfter(latestDate)) {
          latestDate = dDate;
        }
      }

      list.add(
        CustomerWithDebt(
          customer: customer,
          totalDebt: totalDebt,
          totalPaid: totalPaid,
          unpaidCount: unpaidCount,
          lastDebtDate: latestDate,
        ),
      );
    }

    // Urutkan: pelanggan yang masih punya sisa hutang paling atas
    list.sort((a, b) {
      if (a.hasRemainingDebt && !b.hasRemainingDebt) return -1;
      if (!a.hasRemainingDebt && b.hasRemainingDebt) return 1;
      return b.remainingDebt.compareTo(a.remainingDebt);
    });

    return list;
  }

  /// Mengambil daftar seluruh pelanggan (ringan untuk dropdown / autocomplete di kasir)
  Future<List<Customer>> fetchAllCustomers() async {
    final data = await _client
        .from('customers')
        .select()
        .order('name', ascending: true);

    return (data as List<dynamic>)
        .map((row) => Customer.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  /// Mengambil seluruh riwayat kasbon milik satu pelanggan
  Future<List<CustomerDebt>> fetchCustomerDebts(String customerId) async {
    final data = await _client
        .from('customer_debts')
        .select()
        .eq('customer_id', customerId)
        .order('created_at', ascending: false);

    return (data as List<dynamic>)
        .map((row) => CustomerDebt.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  /// Mengambil riwayat cicilan / pembayaran dari suatu catatan hutang
  Future<List<DebtPayment>> fetchDebtPayments(String debtId) async {
    final data = await _client
        .from('debt_payments')
        .select()
        .eq('debt_id', debtId)
        .order('created_at', ascending: false);

    return (data as List<dynamic>)
        .map((row) => DebtPayment.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  /// Membuat data pelanggan baru
  Future<Customer> createCustomer({
    required String name,
    String? phone,
    String? address,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Nama pelanggan tidak boleh kosong');
    }

    final payload = <String, dynamic>{
      'name': trimmedName,
      'phone':
          (phone != null && phone.trim().isNotEmpty) ? phone.trim() : null,
      'address': (address != null && address.trim().isNotEmpty)
          ? address.trim()
          : null,
    };

    final inserted =
        await _client.from('customers').insert(payload).select().single();

    return Customer.fromJson(inserted);
  }

  /// Memperbarui profil pelanggan
  Future<Customer> updateCustomer(Customer customer) async {
    final updated = await _client
        .from('customers')
        .update(customer.toMap())
        .eq('id', customer.id)
        .select()
        .single();

    return Customer.fromJson(updated);
  }

  /// Menghapus pelanggan
  Future<void> deleteCustomer(String customerId) async {
    await _client.from('customers').delete().eq('id', customerId);
  }

  /// Menambah catatan kasbon baru
  Future<CustomerDebt> createDebt({
    required String customerId,
    required String description,
    required int amount,
    int initialPaid = 0,
    String? transactionId,
    DateTime? dueDate,
  }) async {
    if (amount <= 0) {
      throw ArgumentError('Nominal kasbon harus lebih dari 0');
    }
    if (initialPaid < 0 || initialPaid > amount) {
      throw ArgumentError('Nominal DP/bayar awal tidak valid');
    }

    final status = initialPaid >= amount
        ? 'paid'
        : (initialPaid > 0 ? 'partial' : 'unpaid');

    final payload = <String, dynamic>{
      'customer_id': customerId,
      'description': description.trim().isEmpty ? 'Kasbon Belanja' : description.trim(),
      'amount': amount,
      'paid_amount': initialPaid,
      'status': status,
      'transaction_id': transactionId,
      if (dueDate != null) 'due_date': dueDate.toUtc().toIso8601String(),
    };

    final inserted =
        await _client.from('customer_debts').insert(payload).select().single();

    final debt = CustomerDebt.fromJson(inserted);

    // Jika ada DP / bayar awal, catat juga di tabel debt_payments
    if (initialPaid > 0) {
      await _client.from('debt_payments').insert({
        'debt_id': debt.id,
        'amount': initialPaid,
        'notes': 'Pembayaran awal / DP saat transaksi',
      });
    }

    return debt;
  }

  /// Mencatat pembayaran / cicilan kasbon
  Future<void> recordPayment({
    required CustomerDebt debt,
    required int paymentAmount,
    String? notes,
  }) async {
    if (paymentAmount <= 0) {
      throw ArgumentError('Nominal pembayaran harus lebih dari 0');
    }

    final remaining = debt.remainingAmount;
    if (paymentAmount > remaining) {
      throw ArgumentError('Nominal pembayaran melebihi sisa hutang');
    }

    final newPaidAmount = debt.paidAmount + paymentAmount;
    final newStatus = newPaidAmount >= debt.amount ? 'paid' : 'partial';

    // 1. Simpan ke debt_payments
    await _client.from('debt_payments').insert({
      'debt_id': debt.id,
      'amount': paymentAmount,
      'notes': (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null,
    });

    // 2. Perbarui customer_debts
    await _client.from('customer_debts').update({
      'paid_amount': newPaidAmount,
      'status': newStatus,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', debt.id);
  }

  /// Menghapus catatan hutang
  Future<void> deleteDebt(String debtId) async {
    await _client.from('customer_debts').delete().eq('id', debtId);
  }
}
