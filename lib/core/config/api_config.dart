import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// API configuration.
///
/// **Production / TestFlight / Play (native):** always uses the live API.
/// Default: [liveApiBaseUrl].
///
/// **Flutter web (Chrome) local demo against live API:** browsers block CORS to
/// the live host from localhost. Use the proxy:
/// ```bash
/// node scripts/dev_api_proxy.js
/// flutter run -d chrome --web-hostname=127.0.0.1 \
///   --dart-define=API_BASE_URL=http://127.0.0.1:8787
/// ```
/// The proxy forwards to [liveApiBaseUrl].
///
/// Override any build with:
/// `--dart-define=API_BASE_URL=https://api.bldtrack.ai`
class ApiConfig {
  ApiConfig._();

  /// Canonical live backend (same as React production).
  static const String liveApiBaseUrl = 'https://api.bldtrack.ai';

  /// Windows emulator: host forwards to [liveApiBaseUrl] when the AVD has no internet.
  /// Run `node scripts/dev_api_proxy.js` and `adb reverse tcp:8787 tcp:8787`.
  static const String liveApiEmulatorProxy = 'http://127.0.0.1:8787';

  /// Android emulator → host: `10.0.2.2` (macOS/Linux). Release builds stay on live.
  static const String localEmulatorApiBaseUrl = 'http://10.0.2.2:5000';

  /// Windows often blocks inbound `10.0.2.2` from the emulator (firewall). Use with:
  /// `adb reverse tcp:5000 tcp:5000` so the app's localhost reaches your Node API.
  static const String localAndroidAdbReverseBaseUrl = 'http://127.0.0.1:5000';

  static const String _envApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  static String? _resolvedBaseUrl;

  static void setResolvedBaseUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isNotEmpty) _resolvedBaseUrl = trimmed;
  }

  /// Local Node staging (`npm run dev` on port 5000).
  static bool get isLocalStaging {
    final u = apiBaseUrl.toLowerCase();
    if (u.contains('bldtrack.ai') || u.contains('avidus')) return false;
    return u.contains(':5000');
  }

  static String get apiBaseUrl {
    if (_resolvedBaseUrl != null && _resolvedBaseUrl!.isNotEmpty) {
      return _resolvedBaseUrl!;
    }
    if (_envApiBaseUrl.isNotEmpty) return _envApiBaseUrl;
    if (kDebugMode &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        Platform.isWindows) {
      return liveApiEmulatorProxy;
    }
    return liveApiBaseUrl;
  }

  static String get apiV1Base => '$apiBaseUrl/api/v1';

  static const Duration connectTimeout = Duration(seconds: 30);
  static const Duration receiveTimeout = Duration(seconds: 30);

  /// True when talking to the real hosted API (not a local proxy / local node).
  static bool get isLiveApi {
    final u = apiBaseUrl.toLowerCase();
    return u.contains('bldtrack.ai') || u.contains('avidus');
  }

  /// Local CORS proxy in front of live (Chrome web only).
  static bool get isLiveApiProxy {
    final u = apiBaseUrl.toLowerCase();
    return u.contains('127.0.0.1:8787') || u.contains('localhost:8787');
  }

  /// Shown on auth screens in debug only (never in release / store builds).
  static String get debugLabel {
    if (!kDebugMode) return '';
    if (isLiveApiProxy) return 'API: live (via proxy $apiBaseUrl)';
    if (isLocalStaging) return 'API: $apiBaseUrl';
    if (!isLiveApi && _envApiBaseUrl.isNotEmpty) return 'API: $apiBaseUrl';
    return '';
  }

  static bool get isLikelyWebCorsIssue =>
      kIsWeb &&
      apiBaseUrl.startsWith('https://') &&
      (apiBaseUrl.contains('bldtrack.ai') || apiBaseUrl.contains('avidus'));
}
