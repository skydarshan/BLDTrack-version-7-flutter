import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_helpers.dart';
import '../../../core/org/org_modules.dart';
import '../../app/app_services.dart';
import '../../auth/models/user_model.dart';
import '../../auth/providers/auth_provider.dart';
import '../../org/org_session.dart';
import '../../settings/utils/permissions.dart';
import '../services/pms_services.dart';
import 'dpr_format.dart';
import 'labour_attendance_utils.dart';
const inboxTypeLabels = {
  'dpr': 'Daily report',
  'task_completion': 'Task completion',
  'requisition_request': 'Requisition',
  'rate_comparative': 'Rate comparative',
  'document': 'Document',
  'snag': 'Quality snag',
  'attendance': 'Site attendance',
};

const inboxStageLabels = {
  'step1': 'Step 1',
  'step2': 'Final step',
  'approval': 'Approval',
  'ready': 'Ready to close',
  'final_approval': 'Final approval',
};

String inboxTypeLabel(String? type) {
  if (type == null || type.isEmpty) return 'Approval';
  final labeled = inboxTypeLabels[type];
  if (labeled != null) return labeled;
  final human = type.replaceAll('_', ' ');
  if (human.isEmpty) return 'Approval';
  return human[0].toUpperCase() + human.substring(1);
}

String inboxStageLabel(String? stage) {
  if (stage == null || stage.isEmpty) return '';
  final labeled = inboxStageLabels[stage];
  if (labeled != null) return labeled;
  final human = stage.replaceAll('_', ' ');
  if (human.isEmpty) return '';
  return human[0].toUpperCase() + human.substring(1);
}

String? inboxItemPath(Map<String, dynamic> item) {
  final id = idOf(item);
  final type = item['type']?.toString() ?? '';
  final stage = item['stage']?.toString() ?? '';
  if (id == null) return null;
  switch (type) {
    case 'dpr':
      return '/pms/dpr/approvals?open=$id';
    case 'task_completion':
      if (stage == 'ready') return '/pms/approvals';
      return '/pms/approvals';
    case 'requisition_request':
      return '/procurement/approvals';
    case 'rate_comparative':
      return '/procurement/rate-approvals';
    case 'document':
      return '/pms/documents/$id';
    case 'snag':
      final projectId =
          idOf(item['project_id']) ?? idOf(item['project']) ?? '';
      if (projectId.isNotEmpty) {
        return '/pms/quality?project=$projectId&snag=$id';
      }
      return '/pms/quality';
    case 'attendance':
      return '/pms/attendance/approvals?open=$id';
    default:
      return null;
  }
}

({bool approve, bool sendBack, bool remarksRequired}) inboxRowActions(
  Map<String, dynamic> item,
) {
  final type = item['type']?.toString();
  switch (type) {
    case 'dpr':
    case 'task_completion':
    case 'document':
    case 'snag':
    case 'attendance':
      return (approve: true, sendBack: true, remarksRequired: true);
    case 'requisition_request':
      return (approve: true, sendBack: true, remarksRequired: false);
    default:
      return (approve: false, sendBack: false, remarksRequired: false);
  }
}

String waitingSinceLabel(dynamic value) {
  if (value == null) return '';
  final t = DateTime.tryParse(value.toString());
  if (t == null) return '';
  final hours = DateTime.now().difference(t).inHours;
  if (hours < 1) return 'under an hour';
  if (hours < 24) return '$hours h';
  final days = hours ~/ 24;
  return '$days day${days == 1 ? '' : 's'}';
}

/// Web inbox column: requested_by.name or email.
String inboxRequestedByLabel(Map<String, dynamic> item) {
  final rb = item['requested_by'];
  if (rb is Map) {
    final name = rb['name']?.toString().trim();
    if (name != null && name.isNotEmpty) return name;
    final email = rb['email']?.toString().trim();
    if (email != null && email.isNotEmpty) return email;
  }
  return '—';
}

String inboxWaitingSince(Map<String, dynamic> item) {
  final label = waitingSinceLabel(
    item['requested_at'] ?? item['waiting_since'] ?? item['createdAt'],
  );
  return label.isEmpty ? '—' : label;
}

String? inboxProjectName(Map<String, dynamic> item) {
  final project = item['project'];
  if (project is Map) {
    final name = project['project_name']?.toString().trim();
    if (name != null && name.isNotEmpty) return name;
  }
  return null;
}

String _roleIdOf(dynamic raw) {
  if (raw is Map) return (raw['_id'] ?? raw['id'] ?? '').toString();
  return raw?.toString() ?? '';
}

bool _userMatchesApprovalRole(
  UserModel? user,
  Map<String, dynamic>? config,
  int steps,
) {
  final roleId = _roleIdOf(user?.role);
  if (roleId.isEmpty) return false;
  final approvers = config?['approvers'];
  if (approvers is! Map) return false;
  final step1 = _roleIdOf(approvers['step1']);
  final step2 = _roleIdOf(approvers['step2']);
  if (step1.isNotEmpty && step1 == roleId) return true;
  if (steps == 2 && step2.isNotEmpty && step2 == roleId) return true;
  return false;
}

Map<String, dynamic>? _approvalSection(
  Map<String, dynamic>? organization,
  List<String> path,
) {
  dynamic node = organization;
  for (final key in path) {
    if (node is! Map) return null;
    node = node[key];
  }
  return node is Map ? Map<String, dynamic>.from(node) : null;
}

bool userCanAccessProcurementApproval(
  UserModel? user,
  Map<String, dynamic>? organization,
  String section,
) {
  final perms = Permissions(user);
  if (perms.isSuperAdmin) return true;
  final cfg = _approvalSection(organization, ['procurement_config', section]);
  if (cfg == null) return false;
  final steps = (cfg['steps'] as num?)?.toInt() ?? 0;
  if (cfg['enabled'] != true || steps <= 0) return false;
  return _userMatchesApprovalRole(user, cfg, steps);
}

bool userCanAccessDocumentApprovals(
  Map<String, dynamic>? organization,
  UserModel? user,
) {
  final perms = Permissions(user);
  if (!perms.can('document', 'approve')) return false;
  if (perms.isSuperAdmin) return true;
  final cfg = _approvalSection(organization, ['documents_config', 'document_approval']);
  if (cfg == null) return false;
  final steps = (cfg['steps'] as num?)?.toInt() ?? 0;
  if (cfg['enabled'] != true || steps <= 0) return false;
  return _userMatchesApprovalRole(user, cfg, steps);
}

bool userCanAccessQualityApprovals(
  Map<String, dynamic>? organization,
  UserModel? user,
) {
  final perms = Permissions(user);
  if (!perms.can('snag', 'approve')) return false;
  if (perms.isSuperAdmin) return true;
  final cfg = _approvalSection(organization, ['project_management_config', 'quality_approval']);
  if (cfg == null) return false;
  final steps = (cfg['steps'] as num?)?.toInt() ?? 0;
  if (cfg['enabled'] != true || steps < 1) return false;
  return _userMatchesApprovalRole(user, cfg, steps);
}

/// May approve/decline a fixed snag (not your own fix) — mirrors web `canActOnSnagApproval`.
bool canActOnSnagApproval(
  Map<String, dynamic>? snag,
  Map<String, dynamic>? organization,
  UserModel? user,
) {
  if (snag == null || snag['status']?.toString() != 'fixed' || user == null) return false;
  if (!userCanAccessQualityApprovals(organization, user)) return false;
  final perms = Permissions(user);
  if (perms.isSuperAdmin) return true;
  final fixer = idOf(snag['fixed_by']) ?? snag['fixed_by']?.toString() ?? '';
  final me = user.id;
  if (fixer.isNotEmpty && me.isNotEmpty && fixer == me) return false;
  return true;
}

int _taskApprovalSteps(Map<String, dynamic>? organization) {
  final cfg = _approvalSection(organization, ['project_management_config', 'task_approval']);
  if (cfg == null || cfg['enabled'] != true) return 0;
  return (cfg['steps'] as num?)?.toInt() ?? 0;
}

bool userCanAccessTaskReadyCompletions(
  Map<String, dynamic>? organization,
  UserModel? user,
) {
  final perms = Permissions(user);
  final steps = _taskApprovalSteps(organization);
  if (steps < 1) return false;
  if (perms.isSuperAdmin) return true;
  final cfg = _approvalSection(organization, ['project_management_config', 'task_approval']);
  return _userMatchesApprovalRole(user, cfg, steps);
}

bool userCanAccessTaskFinalApprovals(
  Map<String, dynamic>? organization,
  UserModel? user,
) {
  final perms = Permissions(user);
  if (!perms.can('task', 'approve')) return false;
  final steps = _taskApprovalSteps(organization);
  if (steps != 2) return false;
  if (perms.isSuperAdmin) return true;
  final cfg = _approvalSection(organization, ['project_management_config', 'task_approval']);
  return _userMatchesApprovalRole(user, cfg, steps);
}

List<String> approvalsInboxTypesForContext(BuildContext context) {
  final user = context.read<AuthProvider>().user;
  final org = context.read<OrgSession>().organization;
  final perms = Permissions(user);
  final types = <String>[];

  if (orgHasModule(org, 'project_management', 'dpr') &&
      perms.can('dpr', 'approve') &&
      canAccessDprApprovals(context)) {
    types.add('dpr');
  }
  if (orgHasModule(org, 'project_management', 'task_progress') &&
      perms.can('task', 'read') &&
      (userCanAccessTaskReadyCompletions(org, user) ||
          userCanAccessTaskFinalApprovals(org, user))) {
    types.add('task_completion');
  }
  if (orgHasModule(org, 'procurement', 'requisition') &&
      perms.can('requisitionrequest', 'read') &&
      userCanAccessProcurementApproval(user, org, 'rr_approval')) {
    types.add('requisition_request');
  }
  if (orgHasModule(org, 'procurement', 'rate_comparison') &&
      perms.can('ratecomparative', 'read') &&
      userCanAccessProcurementApproval(user, org, 'rate_approval')) {
    types.add('rate_comparative');
  }
  if (orgHasModule(org, 'project_management', 'documents') &&
      (perms.can('document', 'read') || perms.can('document', 'approve')) &&
      userCanAccessDocumentApprovals(org, user)) {
    types.add('document');
  }
  if (orgHasModule(org, 'project_management', 'quality') &&
      perms.can('snag', 'read') &&
      userCanAccessQualityApprovals(org, user)) {
    types.add('snag');
  }
  if (orgHasModule(org, 'project_management', 'attendance') &&
      perms.can('labourattendance', 'approve') &&
      canAccessLabourAttendanceApprovals(context)) {
    types.add('attendance');
  }
  return types;
}

Future<String> runInboxAction(
  BuildContext context,
  Map<String, dynamic> item,
  String action, {
  String remarks = '',
}) async {
  final note = remarks.trim();
  final approve = action == 'approve';
  final type = item['type']?.toString() ?? '';
  final id = idOf(item);
  if (id == null) throw Exception('Missing item id');

  final pms = context.read<PmsServices>();
  final app = context.read<AppServices>();

  if (type == 'dpr') {
    if (approve) {
      final res = await pms.dpr.approve(id, remarks: note.isNotEmpty ? note : '');
      return res['status']?.toString() == 'pending'
          ? 'Sent to final approval'
          : 'Daily report approved';
    }
    await pms.dpr.revise(id, remarks: note);
    return 'Daily report sent back for revision';
  }
  if (type == 'task_completion') {
    final body = note.isNotEmpty ? {'remarks': note} : <String, dynamic>{};
    final stage = item['stage']?.toString() ?? '';
    if (stage == 'final_approval') {
      if (approve) {
        await pms.tasks.approveCompletion(id, data: body);
        return 'Completion approved';
      }
      await pms.tasks.reviseCompletion(id, data: {'remarks': note});
      return 'Sent back to Ready for completion';
    }
    if (approve) {
      final res = await pms.tasks.markComplete(id, data: body);
      final status = res['status']?.toString();
      return status == 'completion_requested'
          ? 'Sent for final approval'
          : 'Task marked complete';
    }
    await pms.tasks.reviseReadyCompletion(id, data: {'remarks': note});
    return 'Sent back to the assignees';
  }
  if (type == 'requisition_request') {
    await app.rr.updateStatus(id, {'status': approve ? 'approved' : 'revise'});
    return approve ? 'Requisition approved' : 'Requisition sent back for revision';
  }
  if (type == 'document') {
    if (approve) {
      final res = await pms.documents.setStatus(
        id,
        note.isNotEmpty ? {'status': 'approved', 'remarks': note} : {'status': 'approved'},
      );
      final status = res['status']?.toString();
      return status == 'for_review'
          ? 'Sent to the next approval step'
          : 'Document approved';
    }
    await pms.documents.setStatus(id, {'status': 'draft', 'remarks': note});
    return 'Document sent back';
  }
  if (type == 'snag') {
    final projectId = idOf(item['project_id']) ?? idOf(item['project']);
    if (projectId == null) throw Exception('Missing project for this snag');
    if (approve) {
      await pms.quality.approveSnag(
        projectId,
        id,
        data: note.isNotEmpty ? {'remarks': note} : const {},
      );
      return 'Snag approved';
    }
    await pms.quality.declineSnag(projectId, id, {'remarks': note});
    return 'Snag sent back to open';
  }
  if (type == 'attendance') {
    if (approve) {
      final res = await pms.labour.approveAttendance(
        id,
        data: note.isNotEmpty ? {'remarks': note} : const {},
      );
      final status = res['status']?.toString();
      return status == 'pending' ? 'Sent to final approval' : 'Attendance approved';
    }
    await pms.labour.declineAttendance(id, {'remarks': note});
    return 'Attendance sent back for revision';
  }
  throw Exception('This item can only be approved from its own page');
}