import '../../../core/network/api_helpers.dart';
import '../../auth/models/user_model.dart';
import '../../settings/utils/permissions.dart';

enum ProjectActivityBlockReason { ok, archived, notAssigned, noUser }

class ProjectActivityAccess {
  const ProjectActivityAccess({
    required this.canContribute,
    required this.reason,
  });

  final bool canContribute;
  final ProjectActivityBlockReason reason;

  static ProjectActivityAccess evaluate(
    Map<String, dynamic>? project,
    UserModel? user,
  ) {
    if (user == null || user.id.isEmpty) {
      return const ProjectActivityAccess(
        canContribute: false,
        reason: ProjectActivityBlockReason.noUser,
      );
    }
    if (project == null) {
      return const ProjectActivityAccess(
        canContribute: false,
        reason: ProjectActivityBlockReason.notAssigned,
      );
    }
    if (project['status']?.toString() == 'archived') {
      return const ProjectActivityAccess(
        canContribute: false,
        reason: ProjectActivityBlockReason.archived,
      );
    }
    if (Permissions(user).isSuperAdmin) {
      return const ProjectActivityAccess(
        canContribute: true,
        reason: ProjectActivityBlockReason.ok,
      );
    }
    if (!isProjectAssignee(project, user.id)) {
      return const ProjectActivityAccess(
        canContribute: false,
        reason: ProjectActivityBlockReason.notAssigned,
      );
    }
    return const ProjectActivityAccess(
      canContribute: true,
      reason: ProjectActivityBlockReason.ok,
    );
  }
}

void _addAssigneeId(Set<String> ids, dynamic value) {
  final id = idOf(value);
  if (id != null && id.isNotEmpty) ids.add(id);
}

List<String> collectProjectAssigneeIds(Map<String, dynamic>? project) {
  if (project == null) return const [];
  final ids = <String>{};
  _addAssigneeId(ids, project['default_coordinator']);
  _addAssigneeId(ids, project['project_manager']);
  _addAssigneeId(ids, project['project_lead']);
  _addAssigneeId(ids, project['created_by']);
  final site = project['site'];
  if (site is Map) {
    _addAssigneeId(ids, site['project_manager']);
    _addAssigneeId(ids, site['project_director']);
  }
  return ids.toList();
}

bool isProjectAssignee(Map<String, dynamic>? project, String userId) {
  if (userId.isEmpty) return false;
  return collectProjectAssigneeIds(project).contains(userId);
}

String projectActivityRestrictedMessage(ProjectActivityBlockReason reason) {
  return switch (reason) {
    ProjectActivityBlockReason.archived =>
      'Comments and media are view-only while this project is archived.',
    ProjectActivityBlockReason.notAssigned =>
      'Only people assigned to this project (project manager or lead) can add comments or photos. You can still view existing activity.',
    ProjectActivityBlockReason.noUser => 'Sign in to add comments or media.',
    ProjectActivityBlockReason.ok => '',
  };
}