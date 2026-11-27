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
    final payload = {
      'name': name.trim(),
      'barcode':
          (barcode == null || barcode.trim().isEmpty) ? null : barcode.trim(),
      'unit': unit.trim().isEmpty ? 'pcs' : unit.trim(),
      'buy_price': buyPrice,
      'sell_price': sellPrice,
      'stock': stock,
      'min_stock': minStock,
      'wholesale_unit':
          (wholesaleUnit == null || wholesaleUnit.trim().isEmpty)
              ? null
              : wholesaleUnit.trim(),
      'wholesale_conversion': wholesaleConversion,
      'wholesale_price': wholesalePrice,
      'wholesale_barcode':
          (wholesaleBarcode == null || wholesaleBarcode.trim().isEmpty)
              ? null
              : wholesaleBarcode.trim(),
    };

    final inserted =
        await _client.from('products').insert(payload).select().single();

    return Product.fromJson(inserted);
  }

  Future<Product> updateProduct(Product product) async {
    final updated = await _client
        .from('products')
        .update(product.toUpdateMap())
        .eq('id', product.id)
        .select()
        .single();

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

    final latestRow = await _client
        .from('products')
        .select('stock')
        .eq('id', productId)
        .single();

    final currentStock = (latestRow['stock'] as num).toInt();

    final updatePayload = <String, dynamic>{
      'stock': currentStock + addedQty,
      'buy_price': newBuyPrice,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    if (newSellPrice != null) {
      updatePayload['sell_price'] = newSellPrice;
    }

    final updated = await _client
        .from('products')
        .update(updatePayload)
        .eq('id', productId)
        .select()
        .single();

    return Product.fromJson(updated);
  }

  Future<void> archiveProduct(String productId) async {
    await _client.from('products').update({
      'is_active': false,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', productId);
  }
}
