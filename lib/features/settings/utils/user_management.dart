/// Parity with web `utils/superAdmin.js` (User Management list/actions).

const _superAdminRoleName = 'super admin';

bool isSuperAdminRole(dynamic role) {
  final name = role is Map
      ? role['name']?.toString() ?? ''
      : role?.toString() ?? '';
  final normalized = name.trim().toLowerCase();
  return normalized == _superAdminRoleName || normalized == 'superadmin';
}

bool isSuperAdminUserRecord(Map<String, dynamic> user) {
  final roleName = user['roleName']?.toString() ?? '';
  final normalized = roleName.trim().toLowerCase();
  if (normalized.contains(_superAdminRoleName) || normalized == 'superadmin') {
    return true;
  }
  return isSuperAdminRole(user['role']);
}

bool canManageUserRecord(Map<String, dynamic> user) =>
    !isSuperAdminUserRecord(user);

bool canManageRoleRecord(Map<String, dynamic> role) => !isSuperAdminRole(role);

List<Map<String, dynamic>> filterUsersForManagement(
  List<Map<String, dynamic>> users,
) =>
    users.where(canManageUserRecord).toList();

/// Roles list / dropdowns (Super Admin role excluded — web `filterRolesForManagement`).
List<Map<String, dynamic>> filterRolesForManagement(
  List<Map<String, dynamic>> roles,
) =>
    roles.where(canManageRoleRecord).toList();

/// Profile / header — do not show the literal “Super Admin” label (access unchanged).
String displayRoleLabelForUi({
  String? roleName,
  dynamic role,
  String fallback = 'User',
}) {
  if (isSuperAdminUserRecord({
    if (roleName != null) 'roleName': roleName,
    if (role != null) 'role': role,
  })) {
    return 'Administrator';
  }
  final fromRole = role is Map ? role['name']?.toString() ?? '' : '';
  final label = (roleName?.trim().isNotEmpty == true ? roleName! : fromRole).trim();
  return label.isEmpty ? fallback : label;
}