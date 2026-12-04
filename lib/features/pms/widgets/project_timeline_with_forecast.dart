import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../auth/providers/auth_provider.dart';
import '../../org/org_session.dart';
import '../../settings/utils/permissions.dart';
import '../utils/dpr_format.dart';
import '../utils/org_schedule_estimate.dart';
import '../widgets/pms_widgets.dart';
import 'project_schedule_forecast_panel.dart';

class ProjectTimelineWithForecast extends StatelessWidget {
  const ProjectTimelineWithForecast({
    super.key,
    required this.timeline,
    required this.forecast,
    required this.forecastBusy,
    required this.archived,
    required this.onRefresh,
    required this.onAccept,
    required this.onReloadForecast,
    required this.forecastLoading,
  });

  final Map<String, dynamic>? timeline;
  final Map<String, dynamic>? forecast;
  final String? forecastBusy;
  final bool archived;
  final bool forecastLoading;
  final VoidCallback onRefresh;
  final void Function(List<String> taskIds, void Function() clear) onAccept;
  final VoidCallback onReloadForecast;

  @override
  Widget build(BuildContext context) {
    final org = context.watch<OrgSession>();
    final perms = Permissions(context.watch<AuthProvider>().user);
    final showForecast = orgScheduleEstimateEnabled(org.organization);
    final canEdit = perms.can('task', 'update') || perms.isSuperAdmin;
    final allowAccept = orgScheduleAllowAcceptIntoPlan(org.organization);

    final tasks = (timeline?['tasks'] is List)
        ? (timeline!['tasks'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];

    if (tasks.isEmpty && !showForecast) {
      return const EmptyState(message: 'No timeline data');
    }

    return RefreshIndicator(
      onRefresh: () async {
        onReloadForecast();
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (showForecast)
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
          if (tasks.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: EmptyState(message: 'No timeline tasks'),
            )
          else
            ..._timelineBars(tasks),
        ],
      ),
    );
  }

  List<Widget> _timelineBars(List<Map<String, dynamic>> tasks) {
    DateTime? min;
    DateTime? max;
    for (final t in tasks) {
      final s = parseApiDate(t['start_date']);
      final e = parseApiDate(t['due_date'] ?? t['end_date']);
      if (s != null && (min == null || s.isBefore(min))) min = s;
      if (e != null && (max == null || e.isAfter(max))) max = e;
      if (s != null && (max == null || s.isAfter(max))) max = s;
      if (e != null && (min == null || e.isBefore(min))) min = e;
    }
    final span = (min != null && max != null) ? max.difference(min).inDays.clamp(1, 36500) : 1;

    return [
      for (var i = 0; i < tasks.length; i++)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tasks[i]['title']?.toString() ?? 'Task', style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(
                '${formatDprDate(tasks[i]['start_date'])} → ${formatDprDate(tasks[i]['due_date'] ?? tasks[i]['end_date'])}',
                style: const TextStyle(color: AppTheme.muted, fontSize: 12),
              ),
              const SizedBox(height: 6),
              LayoutBuilder(
                builder: (context, constraints) {
                  final start = parseApiDate(tasks[i]['start_date']);
                  final end = parseApiDate(tasks[i]['due_date'] ?? tasks[i]['end_date']);
                  var left = 0.0;
                  var width = 1.0;
                  if (min != null && start != null && end != null) {
                    left = start.difference(min).inDays / span;
                    width = (end.difference(start).inDays / span).clamp(0.02, 1.0);
                  }
                  final barLeft = left * constraints.maxWidth;
                  final barWidth = (width * constraints.maxWidth).clamp(8.0, constraints.maxWidth);
                  return SizedBox(
                    height: 10,
                    child: Stack(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            color: AppTheme.border,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        Positioned(
                          left: barLeft.clamp(0.0, constraints.maxWidth - 8),
                          width: barWidth,
                          top: 0,
                          bottom: 0,
                          child: Container(
                            decoration: BoxDecoration(
                              color: AppTheme.accent,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
    ];
  }
}