import 'package:flutter/foundation.dart';

/// Broadcasts progress changes (XP, level, counts) so every visible screen can
/// refresh immediately, without waiting for a navigation or manual refresh.
class ProgressEvents extends ChangeNotifier {
  ProgressEvents._();

  static final ProgressEvents instance = ProgressEvents._();

  void refresh() => notifyListeners();
}
