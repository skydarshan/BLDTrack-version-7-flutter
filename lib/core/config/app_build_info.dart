import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// Mobile client identity sent on every API call (Phase 1 handoff §2.1).
class AppBuildInfo {
  AppBuildInfo._();

  /// Keep in sync with pubspec `version` (semver segment only).
  static const String semver = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '1.0.11',
  );

  static String get platform {
    if (kIsWeb) return 'web';
    if (defaultTargetPlatform == TargetPlatform.iOS) return 'ios';
    if (defaultTargetPlatform == TargetPlatform.android) return 'android';
    try {
      if (Platform.isIOS) return 'ios';
      if (Platform.isAndroid) return 'android';
    } catch (_) {}
    return 'android';
  }

  static Map<String, String> get mobileHeaders => {
        'X-App-Platform': platform,
        'X-App-Version': semver,
      };
}