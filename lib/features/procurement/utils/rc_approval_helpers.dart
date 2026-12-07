import '../../../core/network/api_helpers.dart';
import '../../settings/services/settings_apis.dart';

String _trim(dynamic value) => value?.toString().trim() ?? '';

/// Mirrors backend PO delivery_address fallback when site.location is blank.
String resolveSiteDeliveryLocation(Map<String, dynamic> site) {
  final direct = _trim(site['location']);
  if (direct.isNotEmpty) return direct;
  final addr = site['address'];
  if (addr is Map) {
    for (final key in ['city', 'state', 'street_address']) {
      final text = _trim(addr[key]);
      if (text.isNotEmpty) return text;
    }
  }
  final siteName = _trim(site['site_name']);
  if (siteName.isNotEmpty) return siteName;
  return _trim(site['code']);
}

Future<Map<String, dynamic>?> resolveRateComparativeSite(
  SettingsApis settings,
  Map<String, dynamic> doc,
) async {
  final siteRef = doc['site'];
  final siteId = mongoId(siteRef);
  if (siteId == null) return null;
  if (siteRef is Map) {
    final map = Map<String, dynamic>.from(siteRef);
    if (_trim(map['site_name']).isNotEmpty || _trim(map['code']).isNotEmpty) {
      return map;
    }
  }
  return settings.sites.getById(siteId);
}

/// Final RC approval creates POs; PO delivery_address requires site location.
/// Back-fill site.location from city / site name when empty (best-effort).
Future<String?> prepareSiteBeforeRateComparativeApproval(
  SettingsApis settings,
  Map<String, dynamic> doc,
) async {
  final site = await resolveRateComparativeSite(settings, doc);
  if (site == null) {
    return 'This comparative has no site. Link a site before approving.';
  }
  if (_trim(site['site_name']).isEmpty || _trim(site['code']).isEmpty) {
    return 'Site name and code must be set under Settings → Sites before approval.';
  }
  if (_trim(site['location']).isNotEmpty) return null;

  final resolved = resolveSiteDeliveryLocation(site);
  if (resolved.isEmpty) {
    return 'Add a location on the site (Settings → Sites), then approve.';
  }

  final siteId = mongoId(site['_id']) ?? mongoId(doc['site']);
  if (siteId == null) return null;

  try {
    await settings.sites.update(siteId, {'location': resolved});
  } catch (_) {
    // May lack site update permission; PO creation can still succeed if API has fallbacks.
  }
  return null;
}