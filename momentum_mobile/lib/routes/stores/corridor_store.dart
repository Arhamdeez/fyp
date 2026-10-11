import 'package:flutter/foundation.dart';

import '../models/detected_route.dart';
import '../services/commute_tracker.dart';

class CorridorStore extends ChangeNotifier {
  CorridorStore._();
  static final CorridorStore instance = CorridorStore._();

  List<DetectedRoute> routes = const [];
  bool loading = false;
  bool _booted = false;

  DetectedRoute? get usual =>
      routes.where((r) => r.isUsual).firstOrNull ?? routes.firstOrNull;

  Future<void> refresh({bool silent = false}) async {
    if (!silent) {
      loading = true;
      notifyListeners();
    }
    try {
      routes = await CommuteTracker.instance.learned();
    } catch (_) {
      routes = const [];
    } finally {
      loading = false;
      _booted = true;
      notifyListeners();
    }
  }

  Future<void> ensure() async {
    if (_booted || loading) return;
    await refresh();
  }
}
