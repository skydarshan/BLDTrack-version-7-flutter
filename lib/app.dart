import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'dart:async';

import 'core/config/staging_api_resolver.dart';
import 'core/ui/global_fab_visibility.dart';
import 'core/network/api_client.dart';
import 'core/push/fcm_registration_service.dart';
import 'core/storage/token_storage.dart';
import 'core/theme/app_theme.dart';
import 'features/ai/services/ai_chat_controller.dart';
import 'features/ai/services/ai_model_manager.dart';
import 'features/app/app_services.dart';
import 'features/app/splash_screen.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/platform/app_config_store.dart';
import 'features/platform/app_update_controller.dart';
import 'features/platform/device_token_store.dart';
import 'features/platform/screens/app_update_required_screen.dart';
import 'features/platform/services/push_notification_service.dart';
import 'features/auth/services/auth_api.dart';
import 'features/org/org_session.dart';
import 'features/pms/approvals_inbox_badge.dart';
import 'features/pms/services/pms_services.dart';
import 'features/settings/services/settings_apis.dart';
import 'router/app_router.dart';
import 'router/app_router_refresh.dart';

class AvidusApp extends StatefulWidget {
  const AvidusApp({super.key});

  @override
  State<AvidusApp> createState() => _AvidusAppState();
}

class _AvidusAppState extends State<AvidusApp> {
  late final AuthProvider _authProvider;
  late final OrgSession _orgSession;
  late final AppServices _appServices;
  late final PmsServices _pmsServices;
  late final SettingsApis _settingsApis;
  late final AppRouterRefresh _routerRefresh;
  late final GoRouter _router;
  late final PushNotificationService _push;
  late final AiModelManager _aiModels;
  late final AiChatController _aiChat;
  late final AppConfigStore _appConfig;
  late final AppUpdateController _appUpdate;
  late final ApprovalsInboxBadge _inboxBadge;
  late final FcmRegistrationService _fcm;
  late final GlobalFabVisibility _globalFabVisibility;
  final _deviceTokenStore = DeviceTokenStore();

  @override
  void initState() {
    super.initState();

    final tokenStorage = TokenStorage();
    late final AuthProvider authProvider;
    late final AppUpdateController appUpdate;

    appUpdate = AppUpdateController();

    final apiClient = ApiClient(
      tokenStorage: tokenStorage,
      onUnauthorized: () => authProvider.handleUnauthorized(),
      onAppUpdateRequired: (info, message) {
        appUpdate.setRequired(info, message: message);
      },
    );
    StagingApiResolver.bindApiClient(apiClient);
    final authApi = AuthApi(apiClient);

    _appServices = AppServices(apiClient);
    authProvider = AuthProvider(
      authApi: authApi,
      tokenStorage: tokenStorage,
      devicesApi: _appServices.devices,
      deviceTokenStore: _deviceTokenStore,
    );

    _authProvider = authProvider;
    _appUpdate = appUpdate;
    _settingsApis = SettingsApis(apiClient);
    _pmsServices = PmsServices(apiClient);
    _appConfig = AppConfigStore(_appServices.appConfig);
    _inboxBadge = ApprovalsInboxBadge(_pmsServices);
    _globalFabVisibility = GlobalFabVisibility();
    _orgSession = OrgSession(
      settingsApis: _settingsApis,
      tokenStorage: tokenStorage,
      auth: _authProvider,
    );
    _routerRefresh = AppRouterRefresh(_authProvider, _orgSession);
    _router = createAppRouter(_authProvider, _orgSession, _routerRefresh);
    _push = PushNotificationService(_appServices.notifications);
    _push.attachRouter(_router);
    _aiModels = AiModelManager();
    _aiChat = AiChatController(
      models: _aiModels,
      services: _appServices,
      org: _orgSession,
      auth: _authProvider,
    );
    _fcm = FcmRegistrationService(
      devicesApi: _appServices.devices,
      tokenStore: _deviceTokenStore,
    );
    unawaited(_initFcm());
    _authProvider.addListener(_syncPush);
    _syncPush();
    _appConfig.bootstrap();
    _authProvider.bootstrap().then((_) async {
      await _orgSession.bootstrap();
      if (_authProvider.isAuthenticated) {
        await _fcm.registerIfNeeded();
        await _authProvider.syncDeviceRegistration();
        await _inboxBadge.refresh();
      }
    });
  }

  Future<void> _initFcm() async {
    await _fcm.bootstrap();
    _fcm.listenForeground((message) => unawaited(_push.showFcmMessage(message)));
    _fcm.listenOpened((message) => _push.handleFcmData(message.data));
    final initial = await _fcm.initialMessage();
    if (initial != null) {
      _push.handleFcmData(initial.data);
    }
  }

  void _syncPush() {
    if (_authProvider.isAuthenticated) {
      _push.start();
      unawaited(_fcm.registerIfNeeded());
      unawaited(_authProvider.syncDeviceRegistration());
      unawaited(_inboxBadge.refresh());
    } else if (_authProvider.status == AuthStatus.unauthenticated) {
      _push.stop();
    }
  }

  @override
  void dispose() {
    _authProvider.removeListener(_syncPush);
    _aiChat.dispose();
    _aiModels.dispose();
    _push.dispose();
    _routerRefresh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: _authProvider),
        ChangeNotifierProvider<OrgSession>.value(value: _orgSession),
        ChangeNotifierProvider<PushNotificationService>.value(value: _push),
        ChangeNotifierProvider<AiModelManager>.value(value: _aiModels),
        ChangeNotifierProvider<AiChatController>.value(value: _aiChat),
        ChangeNotifierProvider<AppConfigStore>.value(value: _appConfig),
        ChangeNotifierProvider<AppUpdateController>.value(value: _appUpdate),
        ChangeNotifierProvider<ApprovalsInboxBadge>.value(value: _inboxBadge),
        ChangeNotifierProvider<GlobalFabVisibility>.value(
          value: _globalFabVisibility,
        ),
        Provider<AppServices>.value(value: _appServices),
        Provider<PmsServices>.value(value: _pmsServices),
        Provider<SettingsApis>.value(value: _settingsApis),
      ],
      child: Consumer<AppUpdateController>(
        builder: (context, update, _) {
          if (update.blocking && update.info != null) {
            return MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light(),
              home: AppUpdateRequiredScreen(
                info: update.info!,
                message: update.message,
              ),
            );
          }
          return MaterialApp.router(
            title: 'BldTrack',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            routerConfig: _router,
            builder: (context, child) {
              return SplashOverlay(child: child ?? const SizedBox.shrink());
            },
          );
        },
      ),
    );
  }
}