import 'package:flutter/foundation.dart';

class StockSyncNotifier {
  StockSyncNotifier._();

  /// Counter yang bertambah setiap kali agen AI mengeksekusi restock
  static final ValueNotifier<int> counter = ValueNotifier<int>(0);

  static void notifyStockUpdated() {
    counter.value++;
  }
}
