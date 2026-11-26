import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../products/models/product_model.dart';

class CartItem {
  final Product product;
  int qty;

  CartItem({
    required this.product,
    required this.qty,
  });

  int get subtotal => product.sellPrice * qty;
  int get estimatedProfit => product.unitProfit * qty;
}

class CheckoutReceipt {
  final String transactionId;
  final int totalAmount;
  final int totalProfit;
  final int paymentAmount;
  final int changeAmount;
  final int totalItems;

  const CheckoutReceipt({
    required this.transactionId,
    required this.totalAmount,
    required this.totalProfit,
    required this.paymentAmount,
    required this.changeAmount,
    required this.totalItems,
  });
}

class CartProvider extends ChangeNotifier {
  final SupabaseClient _client;
  final Map<String, CartItem> _items = {};
  bool _isCheckingOut = false;

  CartProvider({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  List<CartItem> get items => _items.values.toList(growable: false);
  bool get isEmpty => _items.isEmpty;
  bool get isCheckingOut => _isCheckingOut;

  int get totalUniqueItems => _items.length;

  int get totalQty => _items.values.fold(0, (sum, item) => sum + item.qty);

  int get totalAmount =>
      _items.values.fold(0, (sum, item) => sum + item.subtotal);

  int get totalEstimatedProfit =>
      _items.values.fold(0, (sum, item) => sum + item.estimatedProfit);

  int quantityOf(String productId) => _items[productId]?.qty ?? 0;

  /// Menambahkan 1 unit produk ke keranjang (mengembalikan false jika stok mentok)
  bool addProduct(Product product) {
    if (product.stock <= 0) return false;

    final existing = _items[product.id];
    if (existing != null) {
      if (existing.qty >= product.stock) return false;
      existing.qty += 1;
    } else {
      _items[product.id] = CartItem(product: product, qty: 1);
    }

    notifyListeners();
    return true;
  }

  void decrementProduct(String productId) {
    final existing = _items[productId];
    if (existing == null) return;

    if (existing.qty <= 1) {
      _items.remove(productId);
    } else {
      existing.qty -= 1;
    }
    notifyListeners();
  }

  void setQuantity(Product product, int newQty) {
    if (newQty <= 0) {
      _items.remove(product.id);
      notifyListeners();
      return;
    }

    final clampedQty = newQty > product.stock ? product.stock : newQty;
    if (clampedQty <= 0) {
      _items.remove(product.id);
    } else {
      _items[product.id] = CartItem(product: product, qty: clampedQty);
    }
    notifyListeners();
  }

  void clearCart() {
    _items.clear();
    notifyListeners();
  }

  /// Menyegarkan referensi produk & menyesuaikan qty jika stok berubah di server
  void syncWithLatestProducts(List<Product> latestProducts) {
    if (_items.isEmpty) return;

    final productMap = {for (final p in latestProducts) p.id: p};
    final toRemove = <String>[];

    for (final entry in _items.entries) {
      final fresh = productMap[entry.key];
      if (fresh == null || !fresh.isActive || fresh.stock <= 0) {
        toRemove.add(entry.key);
      } else {
        final adjustedQty =
            entry.value.qty > fresh.stock ? fresh.stock : entry.value.qty;
        _items[entry.key] = CartItem(product: fresh, qty: adjustedQty);
      }
    }

    for (final id in toRemove) {
      _items.remove(id);
    }
    notifyListeners();
  }

  /// Eksekusi transaksi atomik lewat fungsi RPC process_checkout di Supabase
  Future<CheckoutReceipt> submitCheckout({required int paymentAmount}) async {
    if (_isCheckingOut) {
      throw StateError('Transaksi sedang diproses.');
    }
    if (_items.isEmpty) {
      throw StateError('Keranjang belanja masih kosong.');
    }
    if (paymentAmount < totalAmount) {
      throw ArgumentError('Uang pembayaran kurang dari total belanja.');
    }

    _isCheckingOut = true;
    notifyListeners();

    final snapshotTotalItems = totalQty;
    final payloadItems = _items.values
        .map((item) => {
              'product_id': item.product.id,
              'qty': item.qty,
            })
        .toList();

    try {
      final rawResponse = await _client.rpc(
        'process_checkout',
        params: {
          'p_items': payloadItems,
          'p_payment_amount': paymentAmount,
        },
      );

      final result = Map<String, dynamic>.from(rawResponse as Map);
      final receipt = CheckoutReceipt(
        transactionId: result['transaction_id'] as String,
        totalAmount: (result['total_amount'] as num).toInt(),
        totalProfit: (result['total_profit'] as num).toInt(),
        paymentAmount: (result['payment_amount'] as num).toInt(),
        changeAmount: (result['change_amount'] as num).toInt(),
        totalItems: snapshotTotalItems,
      );

      _items.clear();
      return receipt;
    } finally {
      _isCheckingOut = false;
      notifyListeners();
    }
  }
}
