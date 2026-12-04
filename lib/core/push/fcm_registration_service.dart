import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';
import '../../features/platform/device_token_store.dart';
import '../../features/platform/services/devices_api.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

/// Registers FCM token with `POST /devices` when Firebase is configured.
class FcmRegistrationService {
  FcmRegistrationService({
    required DevicesApi devicesApi,
    required DeviceTokenStore tokenStore,
  })  : _devicesApi = devicesApi,
        _tokenStore = tokenStore;

  final DevicesApi _devicesApi;
  final DeviceTokenStore _tokenStore;

  bool _ready = false;

  Future<void> bootstrap() async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    if (!DefaultFirebaseOptions.configured) return;
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  Future<void> registerIfNeeded() async {
    if (!_ready) return;
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      final token = await messaging.getToken();
      if (token == null || token.isEmpty) return;
      final prev = await _tokenStore.read();
      if (prev == token) return;
      await _devicesApi.register(token: token);
      await _tokenStore.write(token);
    } catch (_) {}
  }

  void listenForeground(void Function(RemoteMessage message) onMessage) {
    if (!_ready) return;
    FirebaseMessaging.onMessage.listen(onMessage);
  }

  void listenOpened(void Function(RemoteMessage message) onOpen) {
    if (!_ready) return;
    FirebaseMessaging.onMessageOpenedApp.listen(onOpen);
  }

  Future<RemoteMessage?> initialMessage() async {
    if (!_ready) return null;
    return FirebaseMessaging.instance.getInitialMessage();
  }
}