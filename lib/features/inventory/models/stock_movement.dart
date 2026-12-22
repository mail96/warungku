enum StockMovementReason {
  sale,
  saleVoided,
  restock,
  manualAdjustment,
  productCreated,
  productArchived,
  approvedRestock;

  static StockMovementReason fromValue(String value) {
    return StockMovementReason.values.firstWhere(
      (reason) => reason.value == value,
      orElse: () => StockMovementReason.manualAdjustment,
    );
  }

  String get value {
    switch (this) {
      case StockMovementReason.sale:
        return 'sale';
      case StockMovementReason.saleVoided:
        return 'sale_voided';
      case StockMovementReason.restock:
        return 'restock';
      case StockMovementReason.manualAdjustment:
        return 'manual_adjustment';
      case StockMovementReason.productCreated:
        return 'product_created';
      case StockMovementReason.productArchived:
        return 'product_archived';
      case StockMovementReason.approvedRestock:
        return 'approved_restock';
    }
  }

  String get label {
    switch (this) {
      case StockMovementReason.sale:
        return 'Penjualan';
      case StockMovementReason.saleVoided:
        return 'Pembatalan Penjualan';
      case StockMovementReason.restock:
        return 'Kulakan';
      case StockMovementReason.manualAdjustment:
        return 'Koreksi Manual';
      case StockMovementReason.productCreated:
        return 'Barang Baru';
      case StockMovementReason.productArchived:
        return 'Barang Dihapus';
      case StockMovementReason.approvedRestock:
        return 'Kulakan AI';
    }
  }
}

class StockMovement {
  final String id;
  final String? productId;
  final String productName;
  final String unit;
  final int quantityChange;
  final int stockBefore;
  final int stockAfter;
  final StockMovementReason reason;
  final String? notes;
  final DateTime createdAt;

  const StockMovement({
    required this.id,
    required this.productId,
    required this.productName,
    required this.unit,
    required this.quantityChange,
    required this.stockBefore,
    required this.stockAfter,
    required this.reason,
    required this.notes,
    required this.createdAt,
  });

  factory StockMovement.fromJson(Map<String, dynamic> json) {
    return StockMovement(
      id: json['id'] as String,
      productId: json['product_id'] as String?,
      productName: json['product_name'] as String,
      unit: json['unit'] as String,
      quantityChange: (json['quantity_change'] as num).toInt(),
      stockBefore: (json['stock_before'] as num).toInt(),
      stockAfter: (json['stock_after'] as num).toInt(),
      reason: StockMovementReason.fromValue(json['reason'] as String),
      notes: json['notes'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
    );
  }
}
