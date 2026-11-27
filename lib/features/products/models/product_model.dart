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

  // Multi-Satuan Grosir / Dus
  final String? wholesaleUnit;
  final int? wholesaleConversion;
  final int? wholesalePrice;
  final String? wholesaleBarcode;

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
    this.wholesaleUnit,
    this.wholesaleConversion,
    this.wholesalePrice,
    this.wholesaleBarcode,
  });

  bool get isLowStock => stock <= minStock;
  bool get isOutOfStock => stock == 0;
  int get unitProfit => sellPrice - buyPrice;

  double get marginPercent =>
      sellPrice > 0 ? (unitProfit / sellPrice) * 100 : 0.0;

  bool get hasWholesale =>
      wholesaleUnit != null &&
      wholesaleUnit!.trim().isNotEmpty &&
      wholesaleConversion != null &&
      wholesaleConversion! > 1 &&
      wholesalePrice != null &&
      wholesalePrice! > 0;

  int get wholesaleProfit =>
      hasWholesale ? wholesalePrice! - (buyPrice * wholesaleConversion!) : 0;

  int get wholesaleStockCount =>
      hasWholesale ? stock ~/ wholesaleConversion! : 0;

  int get wholesaleRemainingUnits =>
      hasWholesale ? stock % wholesaleConversion! : 0;

  String get stockDisplay {
    if (!hasWholesale) return '$stock $unit';
    final ws = wholesaleStockCount;
    final rem = wholesaleRemainingUnits;
    if (ws > 0 && rem > 0) {
      return '$stock $unit ($ws $wholesaleUnit + $rem $unit)';
    } else if (ws > 0) {
      return '$stock $unit ($ws $wholesaleUnit)';
    } else {
      return '$stock $unit';
    }
  }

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
      wholesaleUnit: json['wholesale_unit'] as String?,
      wholesaleConversion: json['wholesale_conversion'] != null
          ? (json['wholesale_conversion'] as num).toInt()
          : null,
      wholesalePrice: json['wholesale_price'] != null
          ? (json['wholesale_price'] as num).toInt()
          : null,
      wholesaleBarcode: json['wholesale_barcode'] as String?,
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
      'wholesale_unit': (wholesaleUnit == null || wholesaleUnit!.trim().isEmpty)
          ? null
          : wholesaleUnit!.trim(),
      'wholesale_conversion': wholesaleConversion,
      'wholesale_price': wholesalePrice,
      'wholesale_barcode':
          (wholesaleBarcode == null || wholesaleBarcode!.trim().isEmpty)
              ? null
              : wholesaleBarcode!.trim(),
    };
  }

  Map<String, dynamic> toUpdateMap() {
    return {
      ...toInsertMap(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
  }
}
