import 'package:flutter/widgets.dart';

import 'models/store_access.dart';

class StoreAccessScope extends InheritedWidget {
  const StoreAccessScope({
    super.key,
    required this.access,
    required super.child,
  });

  final StoreAccess access;

  static StoreAccess of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<StoreAccessScope>();
    if (scope == null) {
      throw StateError('StoreAccessScope tidak ditemukan.');
    }
    return scope.access;
  }

  @override
  bool updateShouldNotify(StoreAccessScope oldWidget) =>
      access != oldWidget.access;
}
