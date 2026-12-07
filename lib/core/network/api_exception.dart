import 'package:dio/dio.dart';

import '../config/api_config.dart';
import 'unsupported_backend.dart';

class AppUpdateRequiredInfo {
  const AppUpdateRequiredInfo({
    required this.storeUrl,
    this.minVersion,
    this.latestVersion,
    this.platform,
  });

  final String storeUrl;
  final String? minVersion;
  final String? latestVersion;
  final String? platform;

  static AppUpdateRequiredInfo? fromResponse(Map<String, dynamic>? root) {
    if (root == null) return null;
    final nested = root['data'];
    final map = nested is Map
        ? Map<String, dynamic>.from(nested)
        : root;
    final code = map['code']?.toString() ?? root['code']?.toString();
    if (code != 'APP_UPDATE_REQUIRED') return null;
    final store =
        map['store_url']?.toString() ?? map['storeUrl']?.toString() ?? '';
    if (store.isEmpty) return null;
    return AppUpdateRequiredInfo(
      storeUrl: store,
      minVersion: map['min_version']?.toString() ?? map['minVersion']?.toString(),
      latestVersion:
          map['latest_version']?.toString() ?? map['latestVersion']?.toString(),
      platform: map['platform']?.toString(),
    );
  }
}

class ApiException implements Exception {
  ApiException({
    required this.message,
    this.statusCode,
    this.errors = const [],
    this.appUpdate,
  });

  final String message;
  final int? statusCode;
  final List<dynamic> errors;
  final AppUpdateRequiredInfo? appUpdate;

  bool get isAppUpdateRequired => statusCode == 426 || appUpdate != null;

  bool get isForbiddenSite =>
      statusCode == 403 &&
      message.toLowerCase().contains('not assigned to this site');

  factory ApiException.fromDio(DioException error) {
    final response = error.response;
    final data = response?.data;
    final status = response?.statusCode;

    if (data is Map<String, dynamic>) {
      final message = data['message']?.toString();
      final errors = _readErrorList(data);
      final appUpdate = status == 426 ? AppUpdateRequiredInfo.fromResponse(data) : null;
      final resolved = (message != null && message.isNotEmpty)
          ? message
          : _fallbackMessage(error);
      return ApiException(
        message: humanizeApiMessage(resolved, statusCode: status),
        statusCode: status,
        errors: errors,
        appUpdate: appUpdate,
      );
    }

    return ApiException(
      message: humanizeApiMessage(_fallbackMessage(error), statusCode: status),
      statusCode: status,
    );
  }

  static List<dynamic> _readErrorList(Map<String, dynamic> data) {
    if (data['errors'] is List) return data['errors'] as List;
    if (data['details'] is List) return data['details'] as List;
    return const [];
  }

  /// Joi / API validation details (`errors` or `details` array).
  List<dynamic> get fieldErrors => errors;

  /// Human-readable message; includes first Joi/Mongoose field when present.
  String get displayMessage {
    for (final entry in fieldErrors) {
      if (entry is! Map) continue;
      final field = entry['field']?.toString();
      final detail = entry['message']?.toString();
      if (detail == null || detail.isEmpty) continue;
      if (field != null && field.isNotEmpty) return '$field: $detail';
      return detail;
    }
    return message;
  }

  static String _fallbackMessage(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Connection timed out. Please try again.';
      case DioExceptionType.connectionError:
        if (ApiConfig.isLikelyWebCorsIssue) {
          return 'Cannot reach the live API from Chrome (CORS).\n'
              'Run: ./scripts/run_live_web.sh\n'
              '(proxy → https://api.bldtrack.ai)';
        }
        return 'Unable to connect to the server. Check your network and API URL.';
      case DioExceptionType.badResponse:
        return 'Something went wrong (${error.response?.statusCode ?? 'error'}).';
      case DioExceptionType.cancel:
        return 'Request was cancelled.';
      default:
        final raw = error.message?.trim();
        if (raw != null && raw.isNotEmpty && raw != 'null') return raw;
        return 'Request failed. Pull to refresh or sign in again.';
    }
  }

  @override
  String toString() => message;
}
