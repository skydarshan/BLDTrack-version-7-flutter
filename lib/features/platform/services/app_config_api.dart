import 'package:dio/dio.dart';

import '../../../core/config/app_build_info.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_helpers.dart';

/// `GET /app/config` — no login required (§3.3).
class AppConfigApi {
  AppConfigApi(this._client);

  final ApiClient _client;

  Future<Map<String, dynamic>> fetch() async {
    final res = await _client.get<Map<String, dynamic>>(
      '/app/config',
      queryParameters: {
        'platform': AppBuildInfo.platform,
        'version': AppBuildInfo.semver,
      },
      options: Options(extra: ApiClient.publicExtra),
    );
    return unwrapDataMap(res.data);
  }
}