import 'package:shared_preferences/shared_preferences.dart';

class DeviceTokenStore {
  static const _key = 'registered_push_token';

  Future<String?> read() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key);
  }

  Future<void> write(String? token) async {
    final prefs = await SharedPreferences.getInstance();
    if (token == null || token.isEmpty) {
      await prefs.remove(_key);
      return;
    }
    await prefs.setString(_key, token);
  }
}