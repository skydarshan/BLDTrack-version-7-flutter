import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/org/org_modules.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/modern_widgets.dart';
import '../../core/widgets/motion.dart';
import '../app/app_services.dart';
import '../auth/providers/auth_provider.dart';
import '../dashboard/utils/dashboard_values.dart';
import '../org/org_session.dart';
import '../pms/widgets/pms_widgets.dart';
import '../settings/utils/permissions.dart';
import 'app_shell.dart' show UserProfileButton, WorkspaceSwitcherButton;

/// Common dashboard hub — parity with web `/dashboard` (`WorkspaceHub.jsx`).
class WorkspaceHubScreen extends StatefulWidget {
  const WorkspaceHubScreen({super.key});

  @override
  State<WorkspaceHubScreen> createState() => _WorkspaceHubScreenState();
}

class _WorkspaceHubScreenState extends State<WorkspaceHubScreen> {
  bool _loading = true;
  DashboardOverview? _overview;
  int _pendingRequisitions = 0;
  int _openDmr = 0;
  Map<String, dynamic>? _pms;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final org = context.read<OrgSession>();
    final organization = org.organization;
    final enabled = getEnabledWorkspaces(organization)
        .where((k) => org.accessibleWorkspaces.contains(k))
        .toList();
    final hasProcurement = enabled.contains('procurement');
    final hasInventory = enabled.contains('inventory');
    final hasPm = enabled.contains('project_management');
    final perms = Permissions(context.read<AuthProvider>().user);
    final services = context.read<AppServices>();

  try {
      if (hasProcurement || hasInventory) {
        final raw = await services.pms.dashboard.overview();
        if (mounted) {
          setState(() => _overview = normalizeDashboardOverview(raw));
        }
      } else if (mounted) {
        setState(() => _overview = null);
      }

      if (hasProcurement &&
          orgHasModule(organization, 'procurement', 'requisition') &&
          perms.can('requisitionrequest', 'read')) {
        try {
          final counts = await services.rr.statusCounts();
          final sc = counts['statusCounts'];
          if (sc is Map && mounted) {
            setState(() {
              _pendingRequisitions = _toInt(sc['pending']);
            });
          }
        } catch (_) {}
      }

      if (hasProcurement &&
          orgHasModule(organization, 'procurement', 'dmr') &&
          (perms.can('dmrpurchaseorder', 'read') || perms.can('dmrentry', 'read'))) {
        try {
          final counts = await services.dmr.orderStatusCounts();
          final sc = counts['statusCounts'];
          if (sc is Map && mounted) {
            setState(() {
              _openDmr = _toInt(sc['pending']) + _toInt(sc['partial']);
            });
          }
        } catch (_) {}
      }

      if (hasPm) {
        try {
          final pms = await services.pms.dashboard.pmsOverview();
          if (mounted) setState(() => _pms = pms);
        } catch (_) {}
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int _toInt(dynamic v) {
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 0;
  }

  Future<void> _openModule(String workspace, [String? path]) async {
    final org = context.read<OrgSession>();
    await org.setWorkspace(workspace);
    if (!mounted) return;
    context.go(path?.trim().isNotEmpty == true ? path! : workspaceHomePath(workspace));
  }

  @override
  Widget build(BuildContext context) {
    final org = context.watch<OrgSession>();
    final organization = org.organization;
    final enabled = getEnabledWorkspaces(organization)
        .where((k) => org.accessibleWorkspaces.contains(k))
        .toList();
    final hasProcurement = enabled.contains('procurement');
    final hasInventory = enabled.contains('inventory');
    final hasPm = enabled.contains('project_management');
    final perms = Permissions(context.watch<AuthProvider>().user);

    final overview = _overview;
    final askedCount = overview?.prCount ?? 0;
    final pendingPrs = _pendingRequisitions > 0
        ? _pendingRequisitions
        : (overview?.prPending ?? 0);
    final pendingReceiptLines = overview?.pendingLines ?? 0;
    final stockValue = formatCompactInr(
      overview?.inventoryValue,
      overview?.inventoryFormatted,
    );
    final myWork = _pms?['my_work'];
    final myWorkMap = myWork is Map ? myWork : const {};
    final tasks = _pms?['tasks'];
    final tasksMap = tasks is Map ? tasks : const {};
    final projects = _pms?['projects'];
    final projectsMap = projects is Map ? projects : const {};
    final overdueTasks = _toInt(myWorkMap['overdue'] ?? tasksMap['overdue']);
    final activeProjects = _toInt(projectsMap['total']);

    final canReadRr = perms.can('requisitionrequest', 'read') || perms.isSuperAdmin;
    final canReadDmr = perms.can('dmrpurchaseorder', 'read') ||
        perms.can('dmrentry', 'read') ||
        perms.isSuperAdmin;
    final rrSubOn = orgHasModule(organization, 'procurement', 'requisition');
    final dmrSubOn = orgHasModule(organization, 'procurement', 'dmr');
    final canReadProjects = perms.can('project', 'read') || perms.isSuperAdmin;

    final pipeline = <_PipelineStep>[
      if (hasProcurement)
        _PipelineStep(
          label: 'Ask',
          module: 'Procurement',
          value: '$askedCount',
          hint: pendingPrs > 0
              ? '$pendingPrs pending approval'
              : 'Requisitions this period',
          icon: Icons.shopping_cart_outlined,
          pending: pendingPrs > 0,
          onTap: () => _openModule(
            'procurement',
            canReadRr && rrSubOn ? '/procurement/rr' : null,
          ),
        ),
      if (hasProcurement)
        _PipelineStep(
          label: 'Arrive',
          module: 'Procurement → Inventory',
          value: '$pendingReceiptLines',
          hint: _openDmr > 0
              ? '$_openDmr open DMR'
              : 'Line items yet to receive',
          icon: Icons.local_shipping_outlined,
          pending: pendingReceiptLines > 0 || _openDmr > 0,
          onTap: () => _openModule(
            'procurement',
            canReadDmr && dmrSubOn ? '/dmr/status' : null,
          ),
        ),
      if (hasInventory)
        _PipelineStep(
          label: 'Stock',
          module: 'Inventory',
          value: stockValue,
          hint: 'On-hand value across sites',
          icon: Icons.home_work_outlined,
          pending: false,
          onTap: () => _openModule('inventory', '/inventory'),
        ),
      if (hasPm)
        _PipelineStep(
          label: 'Build',
          module: 'Project Management',
          value: '$activeProjects',
          hint: overdueTasks > 0
              ? '$overdueTasks overdue tasks'
              : 'Active projects',
          icon: Icons.folder_open_outlined,
          pending: overdueTasks > 0,
          onTap: () => _openModule(
            'project_management',
            canReadProjects ? '/pms/projects' : null,
          ),
        ),
    ];

    final cards = [
      for (final key in enabled)
        _ModuleCardData(
          key: key,
          label: workspaceLabels[key] ?? key,
          description: _workspaceHubMeta[key] ?? '',
          submodules: enabledSubmoduleLabels(organization, key),
          badge: switch (key) {
            'procurement' when pendingPrs + _openDmr > 0 =>
              '${pendingPrs + _openDmr} waiting',
            'inventory' when pendingReceiptLines > 0 =>
              '$pendingReceiptLines to receive',
            'project_management' when overdueTasks > 0 =>
              '$overdueTasks overdue',
            _ => null,
          },
        ),
    ];

    final shortcuts = <_Shortcut>[
      if (perms.canAny('site') || perms.isSuperAdmin)
        _Shortcut('Sites', Icons.account_tree_outlined, '/pms/settings/sites'),
      if (perms.canAny('user') || perms.isSuperAdmin)
        _Shortcut('Users', Icons.people_outline, '/pms/settings/users'),
      if (perms.canAny('auditlog') || perms.isSuperAdmin)
        _Shortcut('Audit logs', Icons.history_rounded, '/pms/settings/audit-logs'),
      _Shortcut('Settings', Icons.settings_outlined, '/more'),
    ];

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: const ModernAppBar(
        title: 'Dashboard',
        actions: [
          WorkspaceSwitcherButton(),
          UserProfileButton(),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const CenteredScrollLoader()
            : ListView(
                padding: AppTheme.pagePadding,
                children: [
                  Text(
                    'How work moves across your modules. Open a module for its full dashboard.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppTheme.muted,
                          height: 1.4,
                        ),
                  ),
                  const SizedBox(height: 20),
                  if (pipeline.isNotEmpty) ...[
                    _sectionLabel('Across modules'),
                    const SizedBox(height: 10),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 0.88,
                      ),
                      itemCount: pipeline.length,
                      itemBuilder: (_, i) => _PipelineCard(step: pipeline[i]),
                    ),
                    const SizedBox(height: 24),
                  ],
                  _sectionLabel('Modules'),
                  const SizedBox(height: 10),
                  for (final card in cards) ...[
                    _ModuleCard(
                      data: card,
                      icon: _iconFor(card.key),
                      accent: _accentFor(card.key),
                      onOpen: () => _openModule(card.key),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (shortcuts.isNotEmpty) ...[
                    _sectionLabel('Shared'),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final s in shortcuts)
                          ActionChip(
                            avatar: Icon(s.icon, size: 18, color: AppTheme.brand),
                            label: Text(s.label),
                            onPressed: () => context.push(s.path),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 32),
                ],
              ),
      ),
    );
  }

  static Widget _sectionLabel(String text) => Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: AppTheme.muted,
        ),
      );

  static IconData _iconFor(String key) => switch (key) {
        'inventory' => Icons.warehouse_rounded,
        'project_management' => Icons.folder_special_rounded,
        _ => Icons.shopping_bag_rounded,
      };

  static Color _accentFor(String key) => switch (key) {
        'inventory' => AppTheme.success,
        'project_management' => AppTheme.accent,
        _ => AppTheme.warning,
      };
}

const _workspaceHubMeta = {
  'procurement': 'Requisitions, rate comparison, purchase orders, and DMR.',
  'inventory': 'Stock, material issue, intersite transfer, and scrap.',
  'project_management':
      'Projects, tasks, templates, progress tracking, and daily reports.',
};

class _PipelineStep {
  const _PipelineStep({
    required this.label,
    required this.module,
    required this.value,
    required this.hint,
    required this.icon,
    required this.pending,
    required this.onTap,
  });

  final String label;
  final String module;
  final String value;
  final String hint;
  final IconData icon;
  final bool pending;
  final VoidCallback onTap;
}

class _PipelineCard extends StatelessWidget {
  const _PipelineCard({required this.step});

  final _PipelineStep step;

  @override
  Widget build(BuildContext context) {
    final pending = step.pending;
    final accent = pending ? AppTheme.warning : AppTheme.brand;
    return PressScale(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: step.onTap,
          borderRadius: BorderRadius.circular(20),
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white,
                  pending
                      ? AppTheme.warning.withValues(alpha: 0.06)
                      : AppTheme.brandLight.withValues(alpha: 0.35),
                ],
              ),
              border: Border.all(
                color: pending
                    ? AppTheme.warning.withValues(alpha: 0.35)
                    : AppTheme.border,
              ),
              boxShadow: AppTheme.softShadow,
            ),
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(step.icon, size: 17, color: accent),
                    ),
                    const Spacer(),
                    Text(
                      step.label.toUpperCase(),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 10,
                        letterSpacing: 0.6,
                        color: accent,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    step.value,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      height: 1,
                      color: AppTheme.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  step.hint,
                  style: TextStyle(
                    fontSize: 11,
                    color: pending ? AppTheme.warning : AppTheme.muted,
                    height: 1.25,
                    fontWeight: pending ? FontWeight.w600 : FontWeight.w500,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                const Spacer(),
                Text(
                  step.module,
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppTheme.muted,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModuleCardData {
  const _ModuleCardData({
    required this.key,
    required this.label,
    required this.description,
    required this.submodules,
    this.badge,
  });

  final String key;
  final String label;
  final String description;
  final List<String> submodules;
  final String? badge;
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({
    required this.data,
    required this.icon,
    required this.accent,
    required this.onOpen,
  });

  final _ModuleCardData data;
  final IconData icon;
  final Color accent;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AppIconBadge(icon: icon, color: accent, size: 44, iconSize: 22),
                    const Spacer(),
                    if (data.badge != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.brandLight,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          data.badge!,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.brand,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  data.label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                    color: AppTheme.primary,
                  ),
                ),
                if (data.description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    data.description,
                    style: const TextStyle(color: AppTheme.muted, height: 1.35),
                  ),
                ],
                if (data.submodules.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final tag in data.submodules.take(8))
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppTheme.surface,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppTheme.border),
                          ),
                          child: Text(
                            tag,
                            style: const TextStyle(fontSize: 11, color: AppTheme.primary),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                const Row(
                  children: [
                    Text(
                      'Open dashboard',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.brand,
                      ),
                    ),
                    SizedBox(width: 4),
                    Icon(Icons.arrow_forward_rounded, size: 18, color: AppTheme.brand),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Shortcut {
  const _Shortcut(this.label, this.icon, this.path);
  final String label;
  final IconData icon;
  final String path;
}