import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../auth/models/user_model.dart';
import '../../auth/providers/auth_provider.dart';
import '../../org/org_session.dart';
import '../../settings/utils/permissions.dart';

/// Mirrors web `RequisitionApprovalsPage` / `RateApprovalsPage` role queues.
Map<String, dynamic>? procurementApprovalConfig(
  Map<String, dynamic>? organization,
  String section,
) {
  final root = organization?['procurement_config'];
  if (root is! Map) return null;
  final cfg = root[section];
  return cfg is Map ? Map<String, dynamic>.from(cfg) : null;
}

String _roleIdOf(dynamic raw) {
  if (raw is Map) return (raw['_id'] ?? raw['id'] ?? '').toString();
  return raw?.toString() ?? '';
}

String _currentUserRoleId(UserModel? user) {
  final role = user?.role;
  if (role is Map) return _roleIdOf(role);
  return user?.role?.toString() ?? '';
}

bool _approvalEnabled(Map<String, dynamic>? cfg) {
  if (cfg == null) return false;
  if (cfg['enabled'] != true) return false;
  final steps = (cfg['steps'] as num?)?.toInt() ?? 0;
  return steps > 0;
}

int _approvalSteps(Map<String, dynamic>? cfg) =>
    (cfg?['steps'] as num?)?.toInt() ?? 0;

/// Step `1` or `2` queue visibility — same rules as React dashboard.
bool canSeeProcurementApprovalStep(
  UserModel? user,
  Map<String, dynamic>? organization,
  String section,
  int step,
) {
  final perms = Permissions(user);
  // Super Admin sees both queues on mobile (same as web), even if org payload omits config.
  if (perms.isSuperAdmin) return true;
  final cfg = procurementApprovalConfig(organization, section);
  if (!_approvalEnabled(cfg)) return false;
  if (step == 2 && _approvalSteps(cfg) != 2) return false;
  final approvers = cfg?['approvers'];
  if (approvers is! Map) return false;
  final roleId = _currentUserRoleId(user);
  if (roleId.isEmpty) return false;
  if (step == 1) {
    final step1 = _roleIdOf(approvers['step1']);
    return step1.isNotEmpty && step1 == roleId;
  }
  final step2 = _roleIdOf(approvers['step2']);
  return step2.isNotEmpty && step2 == roleId;
}

bool _rrStatusAllowsApproval(String status) {
  final s = status.toLowerCase();
  return s == 'pending' || s == 'revised' || s == 'revise';
}

/// RR status action — approver role + inbox step (backend `first_approval` / `second_approval`).
bool canActOnRrApproval(
  BuildContext context,
  Map<String, dynamic>? doc,
) {
  if (doc == null) return false;
  final status = doc['status']?.toString() ?? '';
  if (!_rrStatusAllowsApproval(status)) return false;

  final user = context.read<AuthProvider>().user;
  final org = context.read<OrgSession>().organization;
  final perms = Permissions(user);
  if (!perms.can('requisitionrequest', 'read')) return false;
  if (perms.isSuperAdmin) return true;

  final first = doc['first_approval'] == true;
  final second = doc['second_approval'] == true;
  if (!first) {
    return canSeeProcurementApprovalStep(user, org, 'rr_approval', 1);
  }
  if (first && !second) {
    return canSeeProcurementApprovalStep(user, org, 'rr_approval', 2);
  }
  return false;
}

bool _rateStageAllowsApproval(Map<String, dynamic> doc) {
  final stage = doc['stage']?.toString() ?? '';
  if (stage != 'rate_approval') return false;
  final status = doc['status']?.toString() ?? '';
  return _rrStatusAllowsApproval(status);
}

/// Mirrors web `canActOnRateApproval` on rate approval detail.
bool canActOnRateComparativeApproval(
  BuildContext context,
  Map<String, dynamic>? doc,
) {
  if (doc == null || !_rateStageAllowsApproval(doc)) return false;

  final user = context.read<AuthProvider>().user;
  final org = context.read<OrgSession>().organization;
  final perms = Permissions(user);
  if (!(perms.can('ratecomparative', 'create') ||
      perms.can('ratecomparative', 'update'))) {
    return false;
  }
  if (perms.isSuperAdmin) return true;

  final initial = doc['initial_approved'] == true;
  final finalApproved = doc['final_approved'] == true;
  if (!initial) {
    return canSeeProcurementApprovalStep(user, org, 'rate_approval', 1);
  }
  if (initial && !finalApproved) {
    return canSeeProcurementApprovalStep(user, org, 'rate_approval', 2);
  }
  return false;
}

/// Mirrors web `canRoApprove` on purchase order approval.
bool canPoRoApprove(BuildContext context, String normalizedStatus) {
  if (normalizedStatus != 'approval_pending') return false;
  final perms = Permissions(context.read<AuthProvider>().user);
  return perms.isSuperAdmin || perms.can('requisitionorder', 'ro_approval');
}

bool canPoRoReject(BuildContext context, Map<String, dynamic>? doc) {
  if (doc?['_rejectPO'] != true) return false;
  final status = doc?['status']?.toString() ?? '';
  if (status.toLowerCase() == 'rejected') return false;
  return canPoRoApprove(context, 'approval_pending');
}

/// Web: `can.requisitionorder.create_DMR` — link PO to gate receive (DMR order).
bool canCreateDmrFromPo(BuildContext context) {
  final perms = Permissions(context.read<AuthProvider>().user);
  return perms.isSuperAdmin || perms.can('requisitionorder', 'create_DMR');
}