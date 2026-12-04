import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../core/config/mobile_feature_flags.dart';
import '../../auth/providers/auth_provider.dart';
import '../../org/org_session.dart';
import '../../settings/utils/permissions.dart';
import 'dpr_format.dart';
import 'labour_attendance_utils.dart';

bool showPmsProjectsTab(BuildContext context) {
  final org = context.read<OrgSession>();
  final perms = Permissions(context.read<AuthProvider>().user);
  return org.hasModule('project_management', 'projects') &&
      (perms.isSuperAdmin || perms.can('project', 'read'));
}

bool showPmsTasksTab(BuildContext context) {
  final org = context.read<OrgSession>();
  final perms = Permissions(context.read<AuthProvider>().user);
  return org.hasModule('project_management', 'tasks') &&
      (perms.isSuperAdmin || perms.can('task', 'read'));
}

bool showPmsApprovalsTab(BuildContext context) {
  final org = context.read<OrgSession>();
  final perms = Permissions(context.read<AuthProvider>().user);
  return org.hasModule('project_management', 'tasks') &&
      (perms.isSuperAdmin || perms.can('task', 'read') || perms.can('task', 'update'));
}

bool showPmsProgressTab(BuildContext context) {
  if (!MobileFeatureFlags.progressHubEnabled) return false;
  final org = context.read<OrgSession>();
  final perms = Permissions(context.read<AuthProvider>().user);
  return (org.hasModule('project_management', 'structure') ||
          org.hasModule('project_management', 'progress_model')) &&
      (perms.isSuperAdmin ||
          perms.can('projectstructure', 'read') ||
          perms.can('projectmodel', 'read'));
}

bool showPmsDprTab(BuildContext context) => canDpr(context, 'read');

bool showPmsActionsTab(BuildContext context) {
  if (!MobileFeatureFlags.approvalsInboxEnabled) return false;
  final perms = Permissions(context.read<AuthProvider>().user);
  return perms.isSuperAdmin ||
      canDpr(context, 'approve') ||
      perms.can('task', 'update') ||
      perms.can('document', 'update') ||
      perms.can('drawing', 'update') ||
      perms.can('snag', 'approve') ||
      (canLabourAttendance(context, 'approve') && canAccessLabourAttendanceApprovals(context));
}

bool showPmsDocumentsInMore(BuildContext context) {
  final org = context.read<OrgSession>();
  final perms = Permissions(context.read<AuthProvider>().user);
  final docs = org.hasModule('project_management', 'documents') ||
      orgHasLegacyDocuments(org.organization);
  return docs &&
      (perms.isSuperAdmin || perms.can('document', 'read') || perms.can('drawing', 'read'));
}

bool showPmsQualityInMore(BuildContext context) {
  final org = context.read<OrgSession>();
  final perms = Permissions(context.read<AuthProvider>().user);
  return org.hasModule('project_management', 'quality') &&
      (perms.isSuperAdmin ||
          perms.can('qualitychecklist', 'read') ||
          perms.can('snag', 'read'));
}

bool orgHasLegacyDocuments(Map<String, dynamic>? organization) {
  final mod = organization?['modules'];
  if (mod is! Map) return false;
  final docs = mod['documents'];
  return docs is Map && docs['enabled'] == true;
}