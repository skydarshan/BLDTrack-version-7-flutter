import 'package:flutter/foundation.dart';

import 'services/app_config_api.dart';

/// Caches cold-start `/app/config` for features, modules, and upload rules.
class AppConfigStore extends ChangeNotifier {
  AppConfigStore(this._api);

  final AppConfigApi _api;

  bool _loading = false;
  bool _loaded = false;
  String? _error;
  Map<String, dynamic> _config = const {};

  bool get loading => _loading;
  bool get loaded => _loaded;
  String? get error => _error;
  Map<String, dynamic> get config => _config;

  Map<String, dynamic> get features {
    final f = _config['features'];
    return f is Map ? Map<String, dynamic>.from(f) : const {};
  }

  bool get directUploads => features['direct_uploads'] == true;

  bool get offlineClientId => features['offline_client_id'] == true;

  bool get mobilePush => features['mobile_push'] == true;

  List<Map<String, dynamic>> get uploadPurposes {
    final raw = _config['upload_purposes'] ?? _config['uploadPurposes'];
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  DateTime? get serverTime {
    final raw = _config['server_time'] ?? _config['serverTime'];
    if (raw == null) return null;
    return DateTime.tryParse(raw.toString());
  }

  Future<void> bootstrap() async {
    if (_loading) return;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _config = await _api.fetch();
      _loaded = true;
    } catch (e) {
      _error = e.toString();
      _loaded = false;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }
}