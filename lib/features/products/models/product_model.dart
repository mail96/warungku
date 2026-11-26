class Product {
  final String id;
  final String userId;
  final String name;
  final String? barcode;
  final String unit;
  final int buyPrice;
  final int sellPrice;
  final int stock;
  final int minStock;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Product({
    required this.id,
    required this.userId,
    required this.name,
    this.barcode,
    required this.unit,
    required this.buyPrice,
    required this.sellPrice,
    required this.stock,
    required this.minStock,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isLowStock => stock <= minStock;
  bool get isOutOfStock => stock == 0;
  int get unitProfit => sellPrice - buyPrice;

  double get marginPercent =>
      sellPrice > 0 ? (unitProfit / sellPrice) * 100 : 0.0;

  factory Product.fromJson(Map<String, dynamic> json) {
    return Product(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      name: json['name'] as String,
      barcode: json['barcode'] as String?,
      unit: (json['unit'] as String?) ?? 'pcs',
      buyPrice: (json['buy_price'] as num).toInt(),
      sellPrice: (json['sell_price'] as num).toInt(),
      stock: (json['stock'] as num).toInt(),
      minStock: (json['min_stock'] as num).toInt(),
      isActive: (json['is_active'] as bool?) ?? true,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toInsertMap() {
    return {
      'name': name.trim(),
      'barcode':
          (barcode == null || barcode!.trim().isEmpty) ? null : barcode!.trim(),
      'unit': unit.trim().isEmpty ? 'pcs' : unit.trim(),
      'buy_price': buyPrice,
      'sell_price': sellPrice,
      'stock': stock,
      'min_stock': minStock,
    };
  }

  Map<String, dynamic> toUpdateMap() {
    return {
      ...toInsertMap(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
  }
}
