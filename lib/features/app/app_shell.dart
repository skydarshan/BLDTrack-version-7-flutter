import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/config/mobile_feature_flags.dart';
import '../../core/network/api_helpers.dart';
import '../../core/org/org_modules.dart';
import '../../core/ui/global_fab_visibility.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/modern_widgets.dart';
import '../../core/widgets/motion.dart';
import '../auth/providers/auth_provider.dart';
import '../org/org_session.dart';
import '../platform/services/push_notification_service.dart';
import '../pms/approvals_inbox_badge.dart';
import '../pms/utils/dpr_format.dart';
import '../pms/utils/labour_attendance_utils.dart';
import '../pms/utils/mobile_tab_access.dart';
import '../settings/utils/permissions.dart';
import '../settings/utils/user_management.dart';
import '../ai/widgets/ai_assistant_fab_slot.dart';

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.child});

  final Widget child;

  List<_Tab> _tabs(BuildContext context, OrgSession org) {
    switch (org.workspace) {
      case 'inventory':
        return const [
          _Tab('Home', Icons.warehouse_rounded, Icons.warehouse_outlined, '/inventory', 0),
          _Tab('Issue', Icons.assignment_rounded, Icons.assignment_outlined, '/inventory/imr', 1),
          _Tab('Transfer', Icons.swap_horiz_rounded, Icons.swap_horiz, '/inventory/transfers', 2),
          _Tab('Scrap', Icons.delete_sweep_rounded, Icons.delete_outline, '/inventory/scrap', 3),
          _Tab('More', Icons.grid_view_rounded, Icons.apps_outlined, '/more', 4),
        ];
      case 'project_management':
        final tabs = <_Tab>[
          const _Tab('Home', Icons.home_rounded, Icons.home_outlined, '/pms/home', 0),
          if (showPmsProjectsTab(context))
            const _Tab('Projects', Icons.folder_special_rounded, Icons.folder_outlined, '/pms/projects', 1),
          if (showPmsTasksTab(context))
            const _Tab('Tasks', Icons.task_alt_rounded, Icons.task_alt_outlined, '/pms/tasks', 2),
          if (showPmsApprovalsTab(context))
            const _Tab('Approvals', Icons.fact_check_rounded, Icons.fact_check_outlined, '/pms/approvals', 3),
          const _Tab('More', Icons.apps_rounded, Icons.apps_outlined, '/more', 4),
        ];
        return tabs.isEmpty
            ? const [_Tab('More', Icons.apps_rounded, Icons.apps_outlined, '/more', 4)]
            : tabs;
      default:
        return const [
          _Tab('Home', Icons.home_rounded, Icons.home_outlined, '/home', 0),
          _Tab('RR', Icons.request_quote_rounded, Icons.description_outlined, '/procurement/rr', 1),
          _Tab('Approvals', Icons.verified_rounded, Icons.verified_outlined, '/procurement/approvals', 2),
          _Tab('Orders', Icons.shopping_bag_rounded, Icons.shopping_cart_outlined, '/procurement/po', 3),
          _Tab('More', Icons.grid_view_rounded, Icons.apps_outlined, '/more', 4),
        ];
    }
  }

  int _index(String path, List<_Tab> tabs) {
    if (path.startsWith('/pms/attendance') ||
        path.startsWith('/pms/actions') ||
        path.startsWith('/pms/progress') ||
        path.startsWith('/pms/settings') ||
        path.startsWith('/pms/templates') ||
        path.startsWith('/pms/portfolio') ||
        path.startsWith('/procurement/rc') ||
        path.startsWith('/procurement/rate-approvals') ||
        path.startsWith('/procurement/rr-status') ||
        path.startsWith('/dmr') ||
        path.startsWith('/notifications') ||
        path.startsWith('/billing')) {
      return tabs.length - 1;
    }
    for (var i = tabs.length - 1; i >= 0; i--) {
      if (path == tabs[i].path || path.startsWith('${tabs[i].path}/')) {
        if (tabs[i].path == '/more' && path != '/more') continue;
        return i;
      }
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final org = context.watch<OrgSession>();
    final unread = context.watch<PushNotificationService>().unreadCount;
    final taskApprovalsBadge = context.watch<ApprovalsInboxBadge>().taskTabCount;
    final location = GoRouterState.of(context).uri.path;
    final tabs = _tabs(context, org);
    final index = _index(location, tabs).clamp(0, tabs.length - 1);
    final onWorkspaceHub = isWorkspaceHubPath(location);
    final hideGlobalFab = context.watch<GlobalFabVisibility>().hidden ||
        shouldHideGlobalFabForPath(location);

    if (location == '/home' &&
        org.workspace != 'procurement' &&
        org.accessibleWorkspaces.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.go(workspaceHomePath(org.workspace));
      });
    }

    if (org.accessibleWorkspaces.isNotEmpty &&
        !org.canAccessWorkspace(org.workspace) &&
        !onWorkspaceHub) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          context.go(
            postAuthLandingPath(
              organization: org.organization,
              preferredWorkspace: org.workspace,
              accessibleWorkspaces: org.accessibleWorkspaces,
            ),
          );
        }
      });
    }

    // Must match ModernBottomNav: 68 bar + 12 pad + system gesture inset.
    final navClearance = onWorkspaceHub
        ? 0.0
        : 80 + MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      extendBody: true,
      body: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: EdgeInsets.only(bottom: navClearance),
            child: child,
          ),
          if (!hideGlobalFab)
            AiAssistantFabSlot(bottomInset: navClearance + 8),
        ],
      ),
      bottomNavigationBar: onWorkspaceHub
          ? null
          : ModernBottomNav(
              selectedIndex: index,
              onSelected: (i) {
                final target = tabs[i].path;
                if (location == target) return;
                context.go(target);
              },
              items: [
                for (final tab in tabs)
                  ModernNavItem(
                    label: tab.label,
                    icon: tab.iconOutlined,
                    selectedIcon: tab.iconFilled,
                    color: AppTheme.colorAt(tab.colorIndex),
                    badgeCount: switch (tab.path) {
                      '/more' => unread,
                      '/pms/approvals' => taskApprovalsBadge,
                      _ => 0,
                    },
                  ),
              ],
            ),
    );
  }
}

class _Tab {
  const _Tab(
    this.label,
    this.iconFilled,
    this.iconOutlined,
    this.path,
    this.colorIndex,
  );
  final String label;
  final IconData iconFilled;
  final IconData iconOutlined;
  final String path;
  final int colorIndex;
}

class WorkspaceSwitcherButton extends StatelessWidget {
  const WorkspaceSwitcherButton({super.key});

  @override
  Widget build(BuildContext context) {
    final org = context.watch<OrgSession>();
    final enabled = org.accessibleWorkspaces;
    if (enabled.length < 2) return const SizedBox.shrink();
    final path = GoRouterState.of(context).uri.path;
    final onHub = isWorkspaceHubPath(path);
    return PopupMenuButton<String>(
      tooltip: 'Switch module',
      position: PopupMenuPosition.under,
      offset: const Offset(0, 10),
      elevation: 10,
      shadowColor: Colors.black.withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: Colors.white,
      constraints: const BoxConstraints(minWidth: 248),
      icon: const Icon(Icons.workspaces_rounded, size: 28),
      onSelected: (value) async {
        if (value == workspaceHubPath) {
          if (context.mounted) context.go(workspaceHubPath);
          return;
        }
        if (!onHub && value == org.workspace) return;
        await org.setWorkspace(value);
        if (context.mounted) context.go(workspaceHomePath(value));
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: workspaceHubPath,
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: _WorkspaceMenuRow(
            icon: Icons.apps_rounded,
            color: AppTheme.brand,
            label: 'All modules',
            selected: onHub,
          ),
        ),
        const PopupMenuDivider(height: 8),
        for (final key in enabled)
          PopupMenuItem(
            value: key,
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: _WorkspaceMenuRow(
              icon: _workspaceIcon(key),
              color: _workspaceColor(key),
              label: workspaceLabels[key] ?? key,
              selected: !onHub && key == org.workspace,
            ),
          ),
      ],
    );
  }

  static IconData _workspaceIcon(String key) => switch (key) {
        'inventory' => Icons.warehouse_rounded,
        'project_management' => Icons.folder_special_rounded,
        _ => Icons.shopping_bag_rounded,
      };

  static Color _workspaceColor(String key) => switch (key) {
        'inventory' => AppTheme.success,
        'project_management' => AppTheme.accent,
        _ => AppTheme.warning,
      };
}

class _WorkspaceMenuRow extends StatelessWidget {
  const _WorkspaceMenuRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.selected,
  });

  final IconData icon;
  final Color color;
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        AppIconBadge(icon: icon, color: color, size: 34, iconSize: 17),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              fontSize: 14,
              color: selected ? AppTheme.brand : AppTheme.primary,
            ),
          ),
        ),
        if (selected)
          const Icon(Icons.check_circle_rounded, size: 20, color: AppTheme.brand),
      ],
    );
  }
}

class UserProfileButton extends StatelessWidget {
  const UserProfileButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Profile',
      onPressed: () => _showProfile(context),
      icon: const Icon(Icons.account_circle_rounded),
    );
  }

  Future<void> _showProfile(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return _ProfileSheet(
          onLogout: () async {
            Navigator.pop(sheetContext);
            await context.read<AuthProvider>().logout();
            if (context.mounted) context.go('/login');
          },
        );
      },
    );
  }
}

class _ProfileSheet extends StatefulWidget {
  const _ProfileSheet({required this.onLogout});

  final Future<void> Function() onLogout;

  @override
  State<_ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<_ProfileSheet> {
  bool _detailsOpen = true;

  String? _organisationLabel(dynamic organisation) {
    if (organisation == null) return null;
    if (organisation is Map) {
      final name = organisation['organizationName'] ??
          organisation['organisationName'] ??
          organisation['name'];
      final text = name?.toString().trim() ?? '';
      if (text.isEmpty || looksLikeObjectId(text)) return null;
      return text;
    }
    final text = organisation.toString().trim();
    if (text.isEmpty || looksLikeObjectId(text)) return null;
    return text;
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final name = (user?.name ?? '').trim();
    final email = (user?.email ?? '').trim();
    final role = displayRoleLabelForUi(
      roleName: user?.roleName,
      role: user?.role,
    );
    final org = _organisationLabel(user?.organisation);
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();
    final media = MediaQuery.of(context);
    final wide = media.size.width >= 720;

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SafeArea(
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: wide ? 480 : double.infinity),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: AppTheme.elevatedShadow,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ProfileHeader(
                        initial: initial,
                        name: name.isEmpty ? 'Signed in' : name,
                        email: email,
                        role: role,
                        expanded: _detailsOpen,
                        onTap: () => setState(() => _detailsOpen = !_detailsOpen),
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topCenter,
                        child: _detailsOpen
                            ? Padding(
                                padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                                child: Column(
                                  children: [
                                    _ProfileDetailTile(
                                      icon: Icons.badge_rounded,
                                      label: 'Role',
                                      value: role,
                                      color: AppTheme.brand,
                                    ),
                                    const SizedBox(height: 8),
                                    _ProfileDetailTile(
                                      icon: Icons.mail_rounded,
                                      label: 'Email',
                                      value: email.isEmpty ? 'Not available' : email,
                                      color: AppTheme.info,
                                    ),
                                    const SizedBox(height: 8),
                                    const _ProfileDetailTile(
                                      icon: Icons.verified_rounded,
                                      label: 'Account',
                                      value: 'Signed in',
                                      color: AppTheme.success,
                                      valueColor: AppTheme.success,
                                    ),
                                    if (org != null) ...[
                                      const SizedBox(height: 8),
                                      _ProfileDetailTile(
                                        icon: Icons.apartment_rounded,
                                        label: 'Organisation',
                                        value: org,
                                        color: AppTheme.accent,
                                      ),
                                    ],
                                  ],
                                ),
                              )
                            : const SizedBox(width: double.infinity),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                        child: Material(
                          color: AppTheme.info.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(16),
                          child: InkWell(
                            onTap: () {
                              Navigator.pop(context);
                              context.push('/profile');
                            },
                            borderRadius: BorderRadius.circular(16),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              child: Row(
                                children: [
                                  _ProfileIconBadge(
                                    icon: Icons.person_rounded,
                                    color: AppTheme.brand,
                                  ),
                                  SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Full profile',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 15,
                                          ),
                                        ),
                                        SizedBox(height: 2),
                                        Text(
                                          'Password, notifications, organisation',
                                          style: TextStyle(
                                            color: AppTheme.muted,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(Icons.chevron_right_rounded, color: AppTheme.muted),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                        child: Material(
                          color: const Color(0xFFFFF1F2),
                          borderRadius: BorderRadius.circular(16),
                          child: InkWell(
                            onTap: widget.onLogout,
                            borderRadius: BorderRadius.circular(16),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              child: Row(
                                children: [
                                  _ProfileIconBadge(
                                    icon: Icons.logout_rounded,
                                    color: AppTheme.danger,
                                  ),
                                  SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Logout',
                                          style: TextStyle(
                                            color: AppTheme.danger,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 15,
                                          ),
                                        ),
                                        SizedBox(height: 2),
                                        Text(
                                          'Sign out of this account',
                                          style: TextStyle(
                                            color: Color(0xFFFB7185),
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.initial,
    required this.name,
    required this.email,
    required this.role,
    required this.expanded,
    required this.onTap,
  });

  final String initial;
  final String name;
  final String email;
  final String role;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(gradient: AppTheme.brandGradient),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 12, 16),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.38)),
                  ),
                  child: Text(
                    initial,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 22,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.32)),
                        ),
                        child: Text(
                          role,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (email.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.86),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(
                  expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                  color: Colors.white,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileIconBadge extends StatelessWidget {
  const _ProfileIconBadge({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 18, color: color),
    );
  }
}

class _ProfileDetailTile extends StatelessWidget {
  const _ProfileDetailTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.valueColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            _ProfileIconBadge(icon: icon, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(color: AppTheme.muted, fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: valueColor ?? AppTheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MoreHubScreen extends StatelessWidget {
  const MoreHubScreen({super.key});

  static const _tiles = [
    _MoreTile('Ask BldTrack', Icons.auto_awesome_rounded, '/ai', 2, null, null),
    _MoreTile(
      'Actions required',
      Icons.move_to_inbox_rounded,
      '/pms/actions',
      15,
      null,
      null,
      gateActionsInbox: true,
    ),
    _MoreTile(
      'Progress model',
      Icons.insights_rounded,
      '/pms/progress',
      16,
      null,
      null,
      gateProgressHub: true,
    ),
    _MoreTile(
      'Labour trades',
      Icons.groups_rounded,
      '/pms/settings/labour-trades',
      14,
      'project_management',
      'projects',
      gateLabourTrades: true,
    ),
    _MoreTile('Requisitions', Icons.request_quote_rounded, '/procurement/rr', 1, 'procurement', 'requisition'),
    _MoreTile('RR Approvals', Icons.verified_rounded, '/procurement/approvals', 2, 'procurement', 'requisition'),
    _MoreTile('Rate Comparatives', Icons.analytics_rounded, '/procurement/rc', 3, 'procurement', 'rate_comparison'),
    _MoreTile('Rate Approvals', Icons.gavel_rounded, '/procurement/rate-approvals', 4, 'procurement', 'rate_comparison'),
    _MoreTile('Purchase Orders', Icons.shopping_bag_rounded, '/procurement/po', 5, 'procurement', 'purchase_order'),
    _MoreTile('RR Status', Icons.timeline_rounded, '/procurement/rr-status', 6, 'procurement', 'requisition'),
    _MoreTile('Create DMR', Icons.add_box_rounded, '/dmr/create', 0, 'procurement', 'dmr'),
    _MoreTile('DMR Status', Icons.local_shipping_rounded, '/dmr/status', 7, 'procurement', 'dmr'),
    _MoreTile('Inventory', Icons.warehouse_rounded, '/inventory', 0, 'inventory', 'inventory'),
    _MoreTile('Issued Material', Icons.assignment_rounded, '/inventory/imr', 1, 'inventory', 'material_issue'),
    _MoreTile('Intersite Transfer', Icons.swap_horiz_rounded, '/inventory/transfers', 2, 'inventory', 'inter_site_transfer'),
    _MoreTile('Scrap', Icons.delete_sweep_rounded, '/inventory/scrap', 3, 'inventory', 'scrape_disposal'),
    _MoreTile('Projects', Icons.folder_special_rounded, '/pms/projects', 1, 'project_management', 'projects'),
    _MoreTile('Portfolio', Icons.business_rounded, '/pms/portfolio', 12, 'project_management', 'projects'),
    _MoreTile('Tasks', Icons.task_alt_rounded, '/pms/tasks', 2, 'project_management', 'tasks'),
    _MoreTile('Templates', Icons.copy_all_rounded, '/pms/templates', 3, 'project_management', 'templates'),
    _MoreTile('Task Approvals', Icons.verified_rounded, '/pms/approvals', 4, 'project_management', 'task_progress'),
    _MoreTile('Daily Reports', Icons.calendar_month_rounded, '/pms/dpr', 5, 'project_management', 'dpr'),
    _MoreTile('DPR Approvals', Icons.fact_check_rounded, '/pms/dpr/approvals', 6, 'project_management', 'dpr'),
    _MoreTile('Site attendance', Icons.how_to_reg_rounded, '/pms/attendance', 10, 'project_management', 'attendance', gateAttendance: true),
    _MoreTile('Attendance approvals', Icons.rule_rounded, '/pms/attendance/approvals', 11, 'project_management', 'attendance', gateAttendanceApprovals: true),
    _MoreTile('Documents', Icons.folder_open_rounded, '/pms/documents', 8, 'project_management', 'documents', gateDocuments: true),
    _MoreTile('Quality', Icons.fact_check_outlined, '/pms/quality', 9, 'project_management', 'quality', gateQuality: true),
    _MoreTile('Notifications', Icons.notifications_active_rounded, '/notifications', 5, null, null),
    _MoreTile('Plans & Payments', Icons.credit_card_rounded, '/billing', 6, null, null),
    _MoreTile('Settings & Masters', Icons.settings_suggest_rounded, '/pms/settings', 7, null, null),
  ];

  @override
  Widget build(BuildContext context) {
    final org = context.watch<OrgSession>();
    final perms = Permissions(context.read<AuthProvider>().user);
    final visible = _tiles.where((t) {
      if (t.gateActionsInbox) {
        if (!org.canAccessWorkspace('project_management')) return false;
        return showPmsActionsTab(context);
      }
      if (t.gateProgressHub) {
        if (!org.canAccessWorkspace('project_management')) return false;
        return showPmsProgressTab(context);
      }
      if (t.module == null) return true;
      if (!org.canUseSubmodule(t.module!, t.submodule!)) return false;
      if (t.path == '/pms/dpr') return canDpr(context, 'read');
      if (t.path == '/pms/dpr/approvals') return canAccessDprApprovals(context);
      if (t.gateAttendance &&
          (!org.hasModule('project_management', 'attendance') ||
              !(canLabourAttendance(context, 'read') ||
                  canLabourAttendance(context, 'create')))) {
        return false;
      }
      if (t.gateAttendanceApprovals && !canAccessLabourAttendanceApprovals(context)) {
        return false;
      }
      if (t.gateDocuments && !showPmsDocumentsInMore(context)) return false;
      if (t.gateQuality && !showPmsQualityInMore(context)) return false;
      if (t.gateLabourTrades &&
          !perms.isSuperAdmin &&
          !canLabourTrade(context, 'read')) {
        return false;
      }
      return true;
    }).toList();

    return Scaffold(
      extendBody: false,
      backgroundColor: AppTheme.surface,
      appBar: const ModernAppBar(
        title: 'More',
        animateTitle: true,
        actions: const [
          WorkspaceSwitcherButton(),
          UserProfileButton(),
        ],
      ),
      body: StaggeredEntrance(
        maxIndex: 3,
        slide: 12,
        itemMs: 280,
        stepMs: 24,
        scaleFrom: 0.98,
        child: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.spacePage,
              AppTheme.spaceSm,
              AppTheme.spacePage,
              0,
            ),
            child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.45,
              ),
              itemCount: visible.length,
              itemBuilder: (context, i) => EntranceItem(
                index: i,
                child: PressScale(
                  child: _MoreTileButton(tile: visible[i]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MoreTile {
  const _MoreTile(
    this.title,
    this.icon,
    this.path,
    this.colorIndex,
    this.module,
    this.submodule, {
    this.gateDocuments = false,
    this.gateQuality = false,
    this.gateAttendance = false,
    this.gateAttendanceApprovals = false,
    this.gateLabourTrades = false,
    this.gateActionsInbox = false,
    this.gateProgressHub = false,
  });
  final String title;
  final IconData icon;
  final String path;
  final int colorIndex;
  final String? module;
  final String? submodule;
  final bool gateDocuments;
  final bool gateQuality;
  final bool gateAttendance;
  final bool gateAttendanceApprovals;
  final bool gateLabourTrades;
  final bool gateActionsInbox;
  final bool gateProgressHub;
}

class _MoreTileButton extends StatelessWidget {
  const _MoreTileButton({required this.tile});

  final _MoreTile tile;

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.colorAt(tile.colorIndex);
    final badgeCount = switch (tile.path) {
      '/notifications' => context.watch<PushNotificationService>().unreadCount,
      '/pms/actions' when MobileFeatureFlags.approvalsInboxEnabled =>
        context.watch<ApprovalsInboxBadge>().count, // full Actions inbox
      _ => 0,
    };
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => context.push(tile.path),
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: Colors.white,
            boxShadow: AppTheme.cardShadow,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                color.withValues(alpha: 0.08),
                Colors.white,
              ],
            ),
          ),
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CountBadge(
                count: badgeCount,
                child: AppIconBadge(icon: tile.icon, color: color),
              ),
              const SizedBox(height: 8),
              Text(
                tile.title,
                style: AppTheme.titleSmall,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

int paginationTotalPages(Map<String, dynamic>? pagination) {
  final pages = pagination?['totalPages'];
  if (pages is num) return pages.toInt().clamp(1, 9999);
  return 1;
}
