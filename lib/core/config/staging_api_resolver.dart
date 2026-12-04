import 'dart:io';

import 'package:flutter/foundation.dart';

import '../network/api_client.dart';
import 'api_config.dart';

/// Staging builds: pick first working host (emulator, USB reverse, Wi-Fi LAN).
class StagingApiResolver {
  StagingApiResolver._();

  static const String _baked = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  static const String _lanFallback = String.fromEnvironment(
    'STAGING_LAN_FALLBACK',
    defaultValue: '',
  );

  static ApiClient? _apiClient;

  static void bindApiClient(ApiClient client) => _apiClient = client;

  static bool get isStagingBuild =>
      _baked.isNotEmpty && _baked.contains(':5000');

  static Future<bool> ensureResolved() async {
    if (!isStagingBuild) return true;
    return _pickHost();
  }

  static Future<bool> rediscover() async {
    if (!ApiConfig.isLocalStaging) return false;
    return _pickHost();
  }

  static Future<bool> _pickHost() async {
    final order = <String>[];
    void add(String? u) {
      if (u == null || u.isEmpty) return;
      if (!order.contains(u)) order.add(u);
    }

    add(_baked);
    add(_lanFallback);
    add(ApiConfig.localAndroidAdbReverseBaseUrl);
    add(ApiConfig.localEmulatorApiBaseUrl);

    for (final base in order) {
      if (await _healthOk(base)) {
        ApiConfig.setResolvedBaseUrl(base);
        _apiClient?.syncStagingBaseUrl();
        return true;
      }
    }

    final fallback = _baked.isNotEmpty
        ? _baked
        : ApiConfig.localEmulatorApiBaseUrl;
    ApiConfig.setResolvedBaseUrl(fallback);
    _apiClient?.syncStagingBaseUrl();
    return false;
  }

  static Future<bool> _healthOk(String baseUrl) async {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 5);
    try {
      final res = await (await client.getUrl(
        Uri.parse('$baseUrl/api/v1/health'),
      )).close();
      return res.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }
}