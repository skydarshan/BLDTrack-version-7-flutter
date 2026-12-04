import 'package:flutter/foundation.dart';

import '../../core/network/api_exception.dart';

/// Blocking update gate when API returns 426 / APP_UPDATE_REQUIRED.
class AppUpdateController extends ChangeNotifier {
  AppUpdateRequiredInfo? _info;
  String? _message;

  AppUpdateRequiredInfo? get info => _info;
  String? get message => _message;
  bool get blocking => _info != null;

  void setRequired(AppUpdateRequiredInfo info, {String? message}) {
    _info = info;
    _message = message;
    notifyListeners();
  }
}