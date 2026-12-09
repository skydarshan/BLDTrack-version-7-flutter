import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/providers/auth_provider.dart';
import '../../org/org_session.dart';
import '../../settings/utils/permissions.dart';
import '../utils/dpr_format.dart';
import '../utils/org_schedule_estimate.dart';
import '../utils/place_filter.dart';
import 'project_schedule_forecast_panel.dart';
import 'project_timeline_panel.dart';
import 'task_place_filters.dart';

class ProjectTimelineWithForecast extends StatelessWidget {
  const ProjectTimelineWithForecast({
    super.key,
    required this.projectId,
    required this.placeFilter,
    required this.onPlaceFilterChanged,
    required this.timeline,
    required this.forecast,
    required this.forecastBusy,
    required this.archived,
    required this.onRefresh,
    required this.onAccept,
    required this.onReloadForecast,
    required this.forecastLoading,
    this.filtered = false,
    this.criticalPath,
    this.baseline,
    this.onTakeBaseline,
    this.timelineBusy = false,
    this.timelineError,
  });

  final String projectId;
  final TaskPlaceFilter placeFilter;
  final ValueChanged<TaskPlaceFilter> onPlaceFilterChanged;
  final Map<String, dynamic>? timeline;
  final Map<String, dynamic>? forecast;
  final String? forecastBusy;
  final bool archived;
  final bool forecastLoading;
  final bool filtered;
  final Map<String, dynamic>? criticalPath;
  final Map<String, dynamic>? baseline;
  final Future<void> Function()? onTakeBaseline;
  final bool timelineBusy;
  final String? timelineError;
  final VoidCallback onRefresh;
  final void Function(List<String> taskIds, void Function() clear) onAccept;
  final VoidCallback onReloadForecast;

  @override
  Widget build(BuildContext context) {
    final org = context.watch<OrgSession>();
    final perms = Permissions(context.watch<AuthProvider>().user);
    final canEdit = perms.can('task', 'update') || perms.isSuperAdmin;
    final allowAccept = orgScheduleAllowAcceptIntoPlan(org.organization);

    return RefreshIndicator(
      onRefresh: () async => onReloadForecast(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          TaskPlaceFilters(
            projectId: projectId,
            value: placeFilter,
            onChanged: onPlaceFilterChanged,
          ),
          ProjectScheduleForecastPanel(
            forecast: forecast,
            loading: forecastLoading,
            busy: forecastBusy,
            canRefresh: canEdit && !archived,
            canAccept: canEdit && !archived,
            allowAccept: allowAccept,
            onRefresh: onRefresh,
            onAccept: onAccept,
          ),
          Card(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.black.withValues(alpha: 0.06)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (onTakeBaseline != null)
                    OutlinedButton(
                      onPressed: !canEdit || archived ? null : () => onTakeBaseline!(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.brand,
                        side: const BorderSide(color: AppTheme.brand),
                        visualDensity: VisualDensity.compact,
                      ),
                      child: const Text('Take baseline now', style: TextStyle(fontSize: 12)),
                    ),
                  if (criticalPath?['forecast_end'] != null)
                    Text(
                      _criticalPathLine(criticalPath!),
                      style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                    ),
                  Text(
                    baseline?['taken_at'] != null
                        ? 'Baseline taken: ${formatDprDate(baseline!['taken_at'])}'
                        : 'No baseline yet — take one before the programme moves.',
                    style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                  ),
                ],
              ),
            ),
          ),
          ProjectTimelinePanel(
            timeline: timeline,
            busy: timelineBusy,
            error: timelineError,
            filtered: filtered,
            criticalPath: criticalPath,
            baseline: baseline,
            onViewTask: (task) {
              final id = idOf(task);
              if (id != null) context.push('/pms/tasks/$id');
            },
          ),
        ],
      ),
    );
  }

  String _criticalPathLine(Map<String, dynamic> cp) {
    final end = formatDprDate(cp['forecast_end']);
    final slip = cp['slip_days'];
    final path = cp['critical_path'];
    final count = path is List ? path.length : 0;
    var slipText = '';
    if (slip is num) {
      if (slip > 0) {
        slipText = ' · ${slip.toInt()} day(s) later than plan';
      } else if (slip < 0) {
        slipText = ' · ${slip.abs().toInt()} day(s) ahead';
      } else {
        slipText = ' · on plan';
      }
    }
    return 'CPM forecast end: $end$slipText · $count critical task(s)';
  }
}