import 'api_exception.dart';

/// Shown when the app calls an HTTP route the API does not expose (404 "Route … not found").
const String kUnsupportedBackendMessage =
    'Not supported yet. This action is not available on the server—please use the web dashboard.';

/// Mobile features that are intentionally hidden until the backend exposes the route.
/// Keep in sync with `AvidusProduct-Beckend` route files and the React API clients.
abstract final class BackendCapability {
  static const bool imprestDmrUpdate = false;
  static const bool imprestDmrDelete = false;
  static const bool rateComparativeDelete = false;
  static const bool requisitionOrderDelete = false;
  /// Plan creation is server/admin only (see web dashboard); mobile must never POST.
  static const bool subscriptionPlanCreate = false;
}

bool isBackendRouteNotFoundMessage(String? message) {
  if (message == null || message.isEmpty) return false;
  final m = message.toLowerCase();
  return m.startsWith('route ') && m.contains(' not found');
}

String humanizeApiMessage(String? message, {int? statusCode}) {
  if (statusCode == 404 && isBackendRouteNotFoundMessage(message)) {
    return kUnsupportedBackendMessage;
  }
  final trimmed = message?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return kUnsupportedBackendMessage;
  }
  return trimmed;
}

void ensureBackendSupported(bool supported, {String? actionLabel}) {
  if (supported) return;
  final prefix = actionLabel?.trim();
  throw ApiException(
    message: prefix == null || prefix.isEmpty
        ? kUnsupportedBackendMessage
        : '$prefix: $kUnsupportedBackendMessage',
  );
}