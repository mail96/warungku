import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../products/models/product_model.dart';

class CartItem {
  Product product;
  int qty;
  final bool isWholesale;

  CartItem({
    required this.product,
    required this.qty,
    this.isWholesale = false,
  });

  String get cartKey => '${product.id}_${isWholesale ? 'ws' : 'base'}';

  String get unitLabel =>
      isWholesale ? (product.wholesaleUnit ?? 'dus') : product.unit;

  int get unitPrice =>
      isWholesale ? (product.wholesalePrice ?? product.sellPrice) : product.sellPrice;

  int get subtotal => unitPrice * qty;

  int get baseUnitsPerItem =>
      isWholesale ? (product.wholesaleConversion ?? 1) : 1;

  int get totalBaseUnitsDeducted => qty * baseUnitsPerItem;

  int get baseBuyPriceTotal => totalBaseUnitsDeducted * product.buyPrice;

  int get estimatedProfit => subtotal - baseBuyPriceTotal;
}

class CheckoutReceipt {
  final String transactionId;
  final int totalAmount;
  final int totalProfit;
  final int paymentAmount;
  final int changeAmount;
  final int totalItems;
  final bool isKasbon;
  final String? customerName;
  final int? remainingDebt;

  const CheckoutReceipt({
    required this.transactionId,
    required this.totalAmount,
    required this.totalProfit,
    required this.paymentAmount,
    required this.changeAmount,
    required this.totalItems,
    this.isKasbon = false,
    this.customerName,
    this.remainingDebt,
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

  int quantityOf(String productId, {bool isWholesale = false}) {
    final key = '${productId}_${isWholesale ? 'ws' : 'base'}';
    return _items[key]?.qty ?? 0;
  }

  /// Menghitung total unit dasar (eceran) yang sedang ada di keranjang untuk suatu produk
  int totalBaseUnitsInCart(String productId) {
    var sum = 0;
    for (final item in _items.values) {
      if (item.product.id == productId) {
        sum += item.totalBaseUnitsDeducted;
      }
    }
    return sum;
  }

  /// Menambahkan produk ke keranjang (bisa eceran atau grosir)
  bool addProduct(Product product, {bool isWholesale = false}) {
    final neededBaseUnits =
        isWholesale ? (product.wholesaleConversion ?? 1) : 1;
    final currentUsed = totalBaseUnitsInCart(product.id);

    if (currentUsed + neededBaseUnits > product.stock) {
      return false; // Stok fisik tidak cukup
    }

    final key = '${product.id}_${isWholesale ? 'ws' : 'base'}';
    final existing = _items[key];
    if (existing != null) {
      existing.qty += 1;
    } else {
      _items[key] = CartItem(
        product: product,
        qty: 1,
        isWholesale: isWholesale,
      );
    }

    notifyListeners();
    return true;
  }

  void decrementItem(String cartKey) {
    final existing = _items[cartKey];
    if (existing == null) return;

    if (existing.qty <= 1) {
      _items.remove(cartKey);
    } else {
      existing.qty -= 1;
    }
    notifyListeners();
  }

  void decrementProduct(String productId) {
    // Cari item eceran terlebih dahulu, atau item manapun yang cocok
    final baseKey = '${productId}_base';
    if (_items.containsKey(baseKey)) {
      decrementItem(baseKey);
      return;
    }
    final wsKey = '${productId}_ws';
    if (_items.containsKey(wsKey)) {
      decrementItem(wsKey);
      return;
    }
    final key = _items.keys.firstWhere(
      (k) => _items[k]?.product.id == productId,
      orElse: () => '',
    );
    if (key.isNotEmpty) {
      decrementItem(key);
    }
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
      final fresh = productMap[entry.value.product.id];
      if (fresh == null || !fresh.isActive || fresh.stock <= 0) {
        toRemove.add(entry.key);
      } else {
        entry.value.product = fresh;
      }
    }

    for (final id in toRemove) {
      _items.remove(id);
    }

    // Pastikan tidak ada produk yang kuantitasnya melebihi stok fisik terbaru
    final productIds = _items.values.map((i) => i.product.id).toSet();
    for (final pId in productIds) {
      final fresh = productMap[pId];
      if (fresh == null) continue;
      while (totalBaseUnitsInCart(pId) > fresh.stock && _items.isNotEmpty) {
        final item = _items.values.firstWhere((i) => i.product.id == pId);
        if (item.qty > 1) {
          item.qty -= 1;
        } else {
          _items.remove(item.cartKey);
        }
      }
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
              'is_wholesale': item.isWholesale,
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
