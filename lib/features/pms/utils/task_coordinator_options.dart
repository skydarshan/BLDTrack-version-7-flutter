import '../../../core/network/api_helpers.dart';
import 'site_user_scope.dart';

String? taskOwnerRoleId(Map<String, dynamic>? organization) {
  final pm = organization?['project_management_config'];
  if (pm is! Map) return null;
  final taskApproval = pm['task_approval'];
  if (taskApproval is! Map || taskApproval['enabled'] != true) return null;
  final steps = taskApproval['steps'] is num
      ? (taskApproval['steps'] as num).toInt()
      : int.tryParse('${taskApproval['steps']}') ?? 0;
  if (steps < 1) return null;
  final approvers = taskApproval['approvers'];
  if (approvers is! Map) return null;
  return idOf(approvers['step1']);
}

String _userRoleId(Map<String, dynamic> user) {
  final role = user['role'];
  if (role is Map) return idOf(role) ?? '';
  return idOf(role) ?? role?.toString() ?? '';
}

bool isEligibleTaskCoordinator(
  Map<String, dynamic> user,
  Map<String, dynamic>? organization,
) {
  if (isSuperAdminUserRecord(user)) return true;
  final ownerRole = taskOwnerRoleId(organization);
  if (ownerRole == null || ownerRole.isEmpty) return true;
  return _userRoleId(user) == ownerRole;
}

List<Map<String, dynamic>> filterCoordinatorUsers(
  List<Map<String, dynamic>> users,
  Map<String, dynamic>? organization,
) {
  return users.where((u) => isEligibleTaskCoordinator(u, organization)).toList();
}

/// Site-scoped users who may be task coordinator (Ready-for-completion role).
List<Map<String, dynamic>> coordinatorUsersForSite({
  required List<Map<String, dynamic>> users,
  required Map<String, dynamic>? organization,
  required String? siteId,
  List<String> keepIds = const [],
}) {
  final scoped = filterUsersBySiteAccess(users, siteId, keepIds: keepIds);
  return filterCoordinatorUsers(scoped, organization);
}

String? pickEligibleCoordinatorId({
  required String? preferredId,
  required List<Map<String, dynamic>> users,
  required Map<String, dynamic>? organization,
}) {
  final eligible = filterCoordinatorUsers(users, organization);
  if (preferredId != null && preferredId.isNotEmpty) {
    if (eligible.any((u) => idOf(u) == preferredId)) return preferredId;
  }
  for (final u in eligible) {
    final id = idOf(u);
    if (id != null && id.isNotEmpty) return id;
  }
  return null;
}

String? coordinatorEligibilityError({
  required String? coordinatorId,
  required List<Map<String, dynamic>> users,
  required Map<String, dynamic>? organization,
}) {
  if (coordinatorId == null || coordinatorId.isEmpty) return null;
  final ownerRole = taskOwnerRoleId(organization);
  if (ownerRole == null || ownerRole.isEmpty) return null;
  final match = users.where((u) => idOf(u) == coordinatorId);
  if (match.isEmpty) {
    return 'Coordinator must have the Ready for completion role for this site';
  }
  if (!isEligibleTaskCoordinator(match.first, organization)) {
    return 'Coordinator must have the Ready for completion role';
  }
  return null;
}