import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../models/stock_movement.dart';
import '../repositories/stock_movement_repository.dart';

class StockHistoryScreen extends StatefulWidget {
  const StockHistoryScreen({super.key, this.productId, this.productName});

  final String? productId;
  final String? productName;

  @override
  State<StockHistoryScreen> createState() => _StockHistoryScreenState();
}

class _StockHistoryScreenState extends State<StockHistoryScreen> {
  final _repository = StockMovementRepository();
  List<StockMovement> _movements = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final movements = await _repository.fetchMovements(
        productId: widget.productId,
      );
      if (!mounted) return;
      setState(() {
        _movements = movements;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Gagal memuat riwayat stok. Periksa koneksi internet.';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.productName == null
              ? 'RIWAYAT PERUBAHAN STOK'
              : 'RIWAYAT: ${widget.productName!.toUpperCase()}',
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.ink),
            )
          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _errorMessage!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.signalRed),
                        ),
                        const SizedBox(height: 16),
                        OutlinedButton(
                          onPressed: _load,
                          child: const Text('MUAT ULANG'),
                        ),
                      ],
                    ),
                  ),
                )
              : _movements.isEmpty
                  ? const Center(
                      child: Text(
                        'Belum ada perubahan stok yang tercatat.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      color: AppColors.ink,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _movements.length,
                        separatorBuilder: (_, __) =>
                            const Divider(color: AppColors.rule),
                        itemBuilder: (_, index) {
                          final movement = _movements[index];
                          final isAddition = movement.quantityChange > 0;
                          final timestamp = DateFormat(
                            'd MMM yyyy • HH:mm',
                            'id_ID',
                          ).format(movement.createdAt);

                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  alignment: Alignment.center,
                                  color: isAddition
                                      ? AppColors.emerald
                                      : AppColors.signalRed,
                                  child: Icon(
                                    isAddition
                                        ? Icons.add_sharp
                                        : Icons.remove_sharp,
                                    color: AppColors.surface,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        movement.productName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${movement.reason.label} • $timestamp',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.inkSecondary,
                                        ),
                                      ),
                                      if (movement.notes != null &&
                                          movement.notes!.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          movement.notes!,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '${isAddition ? '+' : ''}${movement.quantityChange} ${movement.unit}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        color: isAddition
                                            ? AppColors.emerald
                                            : AppColors.signalRed,
                                        fontFeatures: AppTheme.tabularFigures,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${movement.stockBefore} → ${movement.stockAfter}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppColors.inkSecondary,
                                        fontFeatures: AppTheme.tabularFigures,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
