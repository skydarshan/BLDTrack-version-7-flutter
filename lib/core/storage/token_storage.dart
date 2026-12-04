import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../features/auth/models/user_model.dart';

/// Persists access token and lightweight user profile securely.
class TokenStorage {
  TokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                encryptedSharedPreferences: true,
              ),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock,
              ),
              wOptions: WindowsOptions(),
            );

  static const _tokenKey = 'accessToken';
  static const _refreshKey = 'refreshToken';
  static const _userKey = 'user';
  static const _workspaceKey = 'activeWorkspace';
  static const _diskTimeout = Duration(seconds: 10);
  static const _warmUpAttempts = 3;

  final FlutterSecureStorage _storage;

  String? _cachedAccessToken;
  String? _cachedRefreshToken;
  UserModel? _cachedUser;
  bool _accessTokenPrimed = false;
  bool _sessionWarmDone = false;

  /// Cold start: read token and profile with retries so a slow secure store is not
  /// mistaken for "logged out".
  Future<void> warmUp() async {
    if (_sessionWarmDone) return;

    for (var attempt = 0; attempt < _warmUpAttempts; attempt++) {
      try {
        final token = await _readKey(_tokenKey);
        final refresh = await _readKey(_refreshKey);
        final userRaw = await _readKey(_userKey);

        _cachedAccessToken = token;
        _cachedRefreshToken = refresh;
        _cachedUser = _decodeUser(userRaw);

        _accessTokenPrimed = true;
        _sessionWarmDone = true;
        return;
      } on TimeoutException {
        if (attempt + 1 >= _warmUpAttempts) {
          _accessTokenPrimed = true;
          _sessionWarmDone = true;
          return;
        }
        await Future<void>.delayed(Duration(milliseconds: 400 * (attempt + 1)));
      }
    }
  }

  Future<String?> _readKey(String key) async {
    try {
      return await _storage.read(key: key).timeout(
        _diskTimeout,
        onTimeout: () => throw TimeoutException(
          'flutter_secure_storage read',
          _diskTimeout,
        ),
      );
    } on TimeoutException {
      rethrow;
    } catch (_) {
      return null;
    }
  }

  UserModel? _decodeUser(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return UserModel.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSession({
    required String accessToken,
    String? refreshToken,
    required UserModel user,
  }) async {
    _cachedAccessToken = accessToken;
    _accessTokenPrimed = true;
    _sessionWarmDone = true;
    if (refreshToken != null && refreshToken.isNotEmpty) {
      _cachedRefreshToken = refreshToken;
    }
    _cachedUser = user;

    await _storage.write(key: _tokenKey, value: accessToken);
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await _storage.write(key: _refreshKey, value: refreshToken);
    }
    await _storage.write(key: _userKey, value: jsonEncode(user.toJson()));
  }

  /// In-memory cache avoids secure-storage round-trips on every API call (emulator).
  Future<String?> getAccessToken() async {
    if (!_accessTokenPrimed) {
      await warmUp();
    }
    return _cachedAccessToken;
  }

  Future<String?> getRefreshToken() async {
    if (_cachedRefreshToken != null) return _cachedRefreshToken;
    if (!_sessionWarmDone) await warmUp();
    if (_cachedRefreshToken != null) return _cachedRefreshToken;
    _cachedRefreshToken = await _readKey(_refreshKey);
    return _cachedRefreshToken;
  }

  Future<UserModel?> getUser() async {
    if (_cachedUser != null) return _cachedUser;
    if (!_sessionWarmDone) await warmUp();
    return _cachedUser;
  }

  Future<void> updateUser(UserModel user) async {
    _cachedUser = user;
    await _storage.write(key: _userKey, value: jsonEncode(user.toJson()));
  }

  Future<void> clear() async {
    _cachedAccessToken = null;
    _cachedRefreshToken = null;
    _cachedUser = null;
    _accessTokenPrimed = true;
    _sessionWarmDone = true;
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _refreshKey);
    await _storage.delete(key: _userKey);
    await _storage.delete(key: _workspaceKey);
  }

  Future<void> saveWorkspace(String workspace) =>
      _storage.write(key: _workspaceKey, value: workspace);

  Future<String?> getWorkspace() => _readKey(_workspaceKey);
}