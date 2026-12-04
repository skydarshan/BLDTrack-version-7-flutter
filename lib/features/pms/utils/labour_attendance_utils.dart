import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_helpers.dart';
import '../../auth/providers/auth_provider.dart';
import '../../org/org_session.dart';
import '../../settings/utils/permissions.dart';
import '../utils/dpr_format.dart';

bool canLabourAttendance(BuildContext context, String action) {
  return Permissions(context.read<AuthProvider>().user).can('labourattendance', action);
}

bool canLabourTrade(BuildContext context, String action) {
  return Permissions(context.read<AuthProvider>().user).can('labourtrade', action);
}

bool canDocument(BuildContext context, String action) {
  return Permissions(context.read<AuthProvider>().user).can('document', action);
}

/// Mirrors web `documentAccess` — desk, uploads, and drawings share `/documents`.
bool canViewDocumentsDesk(BuildContext context) {
  final perms = Permissions(context.read<AuthProvider>().user);
  if (perms.isSuperAdmin) return true;
  return perms.can('document', 'read') || perms.can('drawing', 'read');
}

bool canCreateDocumentsDesk(BuildContext context) {
  final perms = Permissions(context.read<AuthProvider>().user);
  if (perms.isSuperAdmin) return true;
  return perms.can('document', 'create') || perms.can('drawing', 'create');
}

bool canSnag(BuildContext context, String action) {
  return Permissions(context.read<AuthProvider>().user).can('snag', action);
}

bool canQualityChecklist(BuildContext context, String action) {
  return Permissions(context.read<AuthProvider>().user).can('qualitychecklist', action);
}

bool canPinDrawing(BuildContext context) {
  final perms = Permissions(context.read<AuthProvider>().user);
  return perms.can('drawing', 'update') || perms.can('document', 'update');
}

const attendanceStatusLabels = {
  'draft': 'Draft',
  'pending': 'Pending approval',
  'approved': 'Approved',
  'revision_requested': 'Sent back',
};

String attendanceStatusLabel(String? status) =>
    attendanceStatusLabels[status] ??
    dprStatusLabel(status == 'revision_requested' ? status : status);

String _roleIdOf(dynamic raw) {
  if (raw is Map) return (raw['_id'] ?? raw['id'] ?? '').toString();
  return raw?.toString() ?? '';
}

bool canAccessLabourAttendanceApprovals(BuildContext context) {
  final user = context.read<AuthProvider>().user;
  if (user == null) return false;
  if (Permissions(user).isSuperAdmin) return true;
  if (!canLabourAttendance(context, 'approve')) return false;
  final org = context.read<OrgSession>().organization;
  final pm = org?['project_management_config'];
  final cfg = pm is Map ? pm['labour_attendance_approval'] : null;
  if (cfg is! Map) return false;
  final steps = (cfg['steps'] as num?)?.toInt() ?? 0;
  if (cfg['enabled'] != true || steps <= 0) return false;
  final roleId = _roleIdOf(user.role);
  if (roleId.isEmpty) return false;
  final approvers = cfg['approvers'];
  if (approvers is! Map) return false;
  final step1 = _roleIdOf(approvers['step1']);
  final step2 = _roleIdOf(approvers['step2']);
  if (step1.isNotEmpty && step1 == roleId) return true;
  if (steps == 2 && step2.isNotEmpty && step2 == roleId) return true;
  return false;
}

bool canActOnLabourAttendanceApproval(
  BuildContext context,
  Map<String, dynamic> sheet,
) {
  if (!canLabourAttendance(context, 'approve')) return false;
  final user = context.read<AuthProvider>().user;
  if (user == null) return false;
  if (Permissions(user).isSuperAdmin) return true;
  final author = idOf(sheet['prepared_by']) ??
      idOf(sheet['submitted_by']) ??
      idOf(sheet['created_by']);
  return author == null || author.isEmpty || author != user.id;
}

bool attendanceHasNextPage(Map<String, dynamic>? pagination, int page) =>
    dprHasNextPage(pagination, page);

Map<String, dynamic> emptyAttendanceLine() => {
      'project': '',
      'project_label': '',
      'contractor': '',
      'contractor_name': '',
      'trade': '',
      'category': 'unskilled',
      'headcount': '',
      'task': '',
      'remarks': '',
    };

List<Map<String, dynamic>> attendanceSheetToForm(Map<String, dynamic> sheet) {
  final lines = sheet['lines'];
  if (lines is! List) return [emptyAttendanceLine()];
  return lines.whereType<Map>().map((row) {
    final line = Map<String, dynamic>.from(row);
    return {
      'project': idOf(line['project']) ?? '',
      'project_label': line['project'] is Map
          ? labelOf(line['project'])
          : (line['project_label']?.toString() ?? ''),
      'contractor': idOf(line['contractor']) ?? '',
      'contractor_name': line['contractor_master'] is Map
          ? labelOf(line['contractor_master'])
          : line['contractor'] is Map
              ? labelOf(line['contractor'])
              : (line['contractor_name']?.toString() ?? ''),
      'trade': line['labour_trade'] is Map
          ? labelOf(line['labour_trade'])
          : (line['trade']?.toString() ?? ''),
      'category': line['category']?.toString() ?? 'unskilled',
      'headcount': line['headcount']?.toString() ?? '',
      'task': idOf(line['task']) ?? '',
      'task_label': line['task'] is Map ? labelOf(line['task']) : '',
      'structure_node': idOf(line['structure_node']) ?? '',
      'remarks': line['remarks']?.toString() ?? '',
    };
  }).toList();
}

List<Map<String, dynamic>> sheetLinesToPayload(List<Map<String, dynamic>> lines) {
  final out = <Map<String, dynamic>>[];
  for (final row in lines) {
    final trade = (row['trade']?.toString() ?? '').trim();
    final headcountRaw = row['headcount'];
    final headcount = headcountRaw == null || headcountRaw == ''
        ? null
        : num.tryParse(headcountRaw.toString());
    final contractor = (row['contractor']?.toString() ?? '').trim();
    final contractorName = (row['contractor_name']?.toString() ?? '').trim();
  if (headcount == null || (!contractor.isNotEmpty && contractorName.isEmpty && trade.isEmpty)) {
      continue;
    }
    final payload = <String, dynamic>{
      'trade': trade,
      'category': row['category']?.toString() ?? 'unskilled',
      'headcount': headcount,
      'remarks': (row['remarks']?.toString() ?? '').trim(),
    };
    final project = (row['project']?.toString() ?? '').trim();
    if (project.isNotEmpty) payload['project'] = project;
    if (contractor.isNotEmpty) {
      payload['contractor'] = contractor;
    } else if (contractorName.isNotEmpty) {
      payload['contractor_name'] = contractorName;
    }
    final task = (row['task']?.toString() ?? '').trim();
    final node = (row['structure_node']?.toString() ?? '').trim();
    if (task.isNotEmpty) payload['task'] = task;
    if (node.isNotEmpty) payload['structure_node'] = node;
    out.add(payload);
  }
  return out;
}

int totalAttendanceHeadcount(List<Map<String, dynamic>> lines) {
  var total = 0;
  for (final row in lines) {
    final n = num.tryParse('${row['headcount'] ?? ''}');
    if (n != null && n >= 0) total += n.round();
  }
  return total;
}

/// Map `GET /labour-attendance/dpr-preview` rows into DPR editor labour rows.
List<Map<String, dynamic>> attendancePreviewToDprLabour(List<dynamic> rows) {
  final out = <Map<String, dynamic>>[];
  for (final raw in rows) {
    if (raw is! Map) continue;
    final row = Map<String, dynamic>.from(raw);
    final contractor = row['contractor'];
    final trade = row['labour_trade'];
    final task = row['task'];
    final node = row['structure_node'];
    out.add({
      'contractor': idOf(contractor) ?? (contractor is String ? contractor : ''),
      'contractor_name': contractor is Map ? labelOf(contractor) : (row['contractor_name']?.toString() ?? ''),
      'trade': trade is Map ? labelOf(trade) : (row['trade']?.toString() ?? ''),
      'category': row['category']?.toString() ?? 'unskilled',
      'headcount': row['headcount'] ?? '',
      'task': idOf(task) ?? '',
      'task_label': task is Map ? labelOf(task) : (row['task_label']?.toString() ?? ''),
      'structure_node': idOf(node) ?? (node is String ? node : ''),
      'structure_node_label': node is Map
          ? [node['code'], node['name']].where((e) => '$e'.trim().isNotEmpty).join(' · ')
          : '',
      'remarks': row['remarks']?.toString() ?? '',
    });
  }
  return out;
}