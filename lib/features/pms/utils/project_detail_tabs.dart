import '../../../core/org/org_modules.dart';
import '../../org/org_session.dart';
import '../../settings/utils/permissions.dart';
import '../screens/project_constraints_screen.dart' show canSeeProjectConstraints;
import 'structure_access.dart';

/// Main project detail tabs — same order/visibility as web `ProjectDetailPage`.
enum ProjectDetailTab {
  overview,
  taskList,
  gantt,
  kanban,
  progressModel,
  structure,
  constraints,
  import,
}

String projectDetailTabLabel(ProjectDetailTab tab) => switch (tab) {
      ProjectDetailTab.overview => 'Overview',
      ProjectDetailTab.taskList => 'Task List',
      ProjectDetailTab.gantt => 'Gantt Chart',
      ProjectDetailTab.kanban => 'Kanban',
      ProjectDetailTab.progressModel => 'Progress Model',
      ProjectDetailTab.structure => 'Structure',
      ProjectDetailTab.constraints => 'Constraints',
      ProjectDetailTab.import => 'Import',
    };

bool projectTasksTabEnabled(OrgSession org, Permissions perms) {
  return orgHasModule(org.organization, 'project_management', 'tasks') &&
      (perms.can('task', 'read') || perms.isSuperAdmin);
}

List<ProjectDetailTab> visibleProjectDetailTabs({
  required OrgSession org,
  required Permissions perms,
  required bool archived,
}) {
  final tabs = <ProjectDetailTab>[ProjectDetailTab.overview];
  if (projectTasksTabEnabled(org, perms)) {
    tabs.addAll([
      ProjectDetailTab.taskList,
      ProjectDetailTab.gantt,
      ProjectDetailTab.kanban,
    ]);
  }
  if (showProgressModelTab(org, perms)) {
    tabs.add(ProjectDetailTab.progressModel);
  }
  if (showStructureEditor(org, perms)) {
    tabs.add(ProjectDetailTab.structure);
  }
  if (canSeeProjectConstraints(org, perms)) {
    tabs.add(ProjectDetailTab.constraints);
  }
  if (projectTasksTabEnabled(org, perms) &&
      (perms.can('task', 'create') || perms.isSuperAdmin) &&
      !archived) {
    tabs.add(ProjectDetailTab.import);
  }
  return tabs;
}

int? indexOfProjectDetailTab(List<ProjectDetailTab> tabs, ProjectDetailTab tab) {
  final i = tabs.indexOf(tab);
  return i < 0 ? null : i;
}