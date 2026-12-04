import '../../../core/config/app_build_info.dart';
import '../../../core/network/api_client.dart';

class DevicesApi {
  DevicesApi(this._client);

  final ApiClient _client;

  Future<void> register({
    required String token,
    String? deviceName,
  }) async {
    await _client.post<Map<String, dynamic>>(
      '/devices',
      data: {
        'token': token,
        'platform': AppBuildInfo.platform,
        'app_version': AppBuildInfo.semver,
        if (deviceName != null && deviceName.isNotEmpty) 'device_name': deviceName,
      },
    );
  }

  Future<void> unregister(String fcmToken) async {
    final encoded = Uri.encodeComponent(fcmToken);
    await _client.delete<Map<String, dynamic>>('/devices/$encoded');
  }
}