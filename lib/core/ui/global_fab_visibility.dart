import 'package:flutter/foundation.dart';

/// Hides the global Ask BldTrack FAB while modals/sheets are open.
class GlobalFabVisibility extends ChangeNotifier {
  int _suppressCount = 0;

  bool get hidden => _suppressCount > 0;

  void suppress() {
    _suppressCount += 1;
    notifyListeners();
  }

  void unsuppress() {
    if (_suppressCount <= 0) return;
    _suppressCount -= 1;
    notifyListeners();
  }
}

bool shouldHideGlobalFabForPath(String path) {
  if (path == '/ai') return true;
  if (path.startsWith('/pms/settings')) return true;
  if (path.startsWith('/settings')) return true;
  // Project detail uses its own primary action (+ Add task).
  if (RegExp(r'^/pms/projects/[^/]+$').hasMatch(path)) return true;
  return false;
}