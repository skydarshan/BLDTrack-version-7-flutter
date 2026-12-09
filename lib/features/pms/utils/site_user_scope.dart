import '../../../core/network/api_helpers.dart';
import '../../auth/models/user_model.dart';
import '../../settings/utils/permissions.dart';

String normalizeSiteId(dynamic value) {
  if (value == null) return '';
  if (value is String) return value.trim();
  if (value is Map) {
    final id = idOf(value);
    return id ?? '';
  }
  return value.toString().trim();
}

bool isSuperAdminUserRecord(Map<String, dynamic>? user) {
  if (user == null) return false;
  final role = user['role'];
  final name = role is Map
      ? role['name']?.toString() ?? ''
      : user['roleName']?.toString() ?? '';
  final lower = name.trim().toLowerCase();
  return lower.contains('super admin') || lower == 'superadmin';
}

bool isSuperAdminModel(UserModel? user) {
  if (user == null) return false;
  return Permissions(user).isSuperAdmin;
}

List<String> userAssignedSiteIds(Map<String, dynamic> user) {
  final sites = user['sites'];
  if (sites is! List) return [];
  return sites.map(normalizeSiteId).where((id) => id.isNotEmpty).toList();
}

String? resolveEntitySiteId(Map<String, dynamic>? entity) {
  if (entity == null) return null;
  for (final key in ['site', 'site_id']) {
    final raw = entity[key];
  final id = normalizeSiteId(raw);
    if (id.isNotEmpty) return id;
  }
  return null;
}

/// Users assigned to [siteId]. Super Admins always included.
/// [keepIds] keeps current selections visible when editing.
List<Map<String, dynamic>> filterUsersBySiteAccess(
  List<Map<String, dynamic>> users,
  String? siteId, {
  List<String> keepIds = const [],
}) {
  final id = normalizeSiteId(siteId);
  if (id.isEmpty) return [];
  final keep = keepIds.map(normalizeSiteId).where((k) => k.isNotEmpty).toSet();

  return users.where((u) {
    final uid = idOf(u) ?? '';
    if (uid.isNotEmpty && keep.contains(uid)) return true;
    if (isSuperAdminUserRecord(u)) return true;
    return userAssignedSiteIds(u).contains(id);
  }).toList();
}