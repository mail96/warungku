import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/product_model.dart';

class ProductRepository {
  final SupabaseClient _client;

  ProductRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  Future<List<Product>> fetchActiveProducts() async {
    final data = await _client
        .from('products')
        .select()
        .eq('is_active', true)
        .order('name', ascending: true);

    return (data as List<dynamic>)
        .map((row) => Product.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  /// Mencari produk aktif berdasarkan kode barcode (baik barcode eceran maupun barcode dus).
  /// Mengembalikan `null` jika barcode belum pernah didaftarkan.
  Future<Product?> findProductByBarcode(String barcode) async {
    final clean = barcode.trim();
    if (clean.isEmpty) return null;

    final data = await _client
        .from('products')
        .select()
        .eq('is_active', true)
        .or('barcode.eq.$clean,wholesale_barcode.eq.$clean')
        .maybeSingle();

    if (data == null) return null;
    return Product.fromJson(data);
  }

  Future<Product> createProduct({
    required String name,
    String? barcode,
    required String unit,
    required int buyPrice,
    required int sellPrice,
    required int stock,
    required int minStock,
    String? wholesaleUnit,
    int? wholesaleConversion,
    int? wholesalePrice,
    String? wholesaleBarcode,
  }) async {
    final productId = await _client.rpc(
      'create_product_with_stock_history',
      params: {
        'p_name': name,
        'p_barcode': barcode,
        'p_unit': unit,
        'p_buy_price': buyPrice,
        'p_sell_price': sellPrice,
        'p_stock': stock,
        'p_min_stock': minStock,
        'p_wholesale_unit': wholesaleUnit,
        'p_wholesale_conversion': wholesaleConversion,
        'p_wholesale_price': wholesalePrice,
        'p_wholesale_barcode': wholesaleBarcode,
      },
    );

    final inserted = await _client
        .from('products')
        .select()
        .eq('id', productId as String)
        .single();

    return Product.fromJson(inserted);
  }

  Future<Product> updateProduct(Product product) async {
    await _client.rpc(
      'update_product_with_stock_history',
      params: {
        'p_product_id': product.id,
        'p_name': product.name,
        'p_barcode': product.barcode,
        'p_unit': product.unit,
        'p_buy_price': product.buyPrice,
        'p_sell_price': product.sellPrice,
        'p_stock': product.stock,
        'p_min_stock': product.minStock,
        'p_wholesale_unit': product.wholesaleUnit,
        'p_wholesale_conversion': product.wholesaleConversion,
        'p_wholesale_price': product.wholesalePrice,
        'p_wholesale_barcode': product.wholesaleBarcode,
      },
    );

    final updated =
        await _client.from('products').select().eq('id', product.id).single();

    return Product.fromJson(updated);
  }

  /// Kulakan / Restock: membaca stok terbaru dari server sebelum menjumlahkan
  /// agar tidak menimpa pengurangan stok yang baru terjadi dari kasir.
  Future<Product> restockProduct({
    required String productId,
    required int addedQty,
    required int newBuyPrice,
    int? newSellPrice,
  }) async {
    if (addedQty <= 0) {
      throw ArgumentError('Jumlah kulakan harus lebih dari 0');
    }

    await _client.rpc(
      'restock_product',
      params: {
        'p_product_id': productId,
        'p_added_qty': addedQty,
        'p_new_buy_price': newBuyPrice,
        'p_new_sell_price': newSellPrice,
      },
    );

    final updated =
        await _client.from('products').select().eq('id', productId).single();

    return Product.fromJson(updated);
  }

  Future<void> archiveProduct(String productId) async {
    await _client.rpc(
      'archive_product_with_stock_history',
      params: {'p_product_id': productId},
    );
  }
}
