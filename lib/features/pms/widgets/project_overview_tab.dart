import 'package:flutter/material.dart';

import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import 'pms_widgets.dart';
import 'project_linked_records_panel.dart';

/// Overview layout aligned with web project detail (linked + activity + sidebar).
class ProjectOverviewTab extends StatelessWidget {
  const ProjectOverviewTab({
    super.key,
    required this.projectId,
    required this.project,
    required this.overview,
    required this.activity,
    this.onOpenTaskList,
  });

  final String projectId;
  final Map<String, dynamic>? project;
  final Map<String, dynamic>? overview;
  final Widget activity;
  final VoidCallback? onOpenTaskList;

  @override
  Widget build(BuildContext context) {
    final counts = (overview?['tasks'] is Map)
        ? Map<String, dynamic>.from(overview!['tasks'] as Map)
        : (overview?['task_counts'] is Map)
            ? Map<String, dynamic>.from(overview!['task_counts'] as Map)
            : const <String, dynamic>{};
    final total = counts['total'] ?? counts['count'] ?? 0;
    final overdue = counts['overdue'] ?? 0;
    final progress = num.tryParse(
          '${project?['current_progress'] ?? project?['progress'] ?? overview?['progress'] ?? 0}',
        )?.toDouble() ??
        0;
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 720;

    final sidebar = _ProjectDetailsSidebar(
      project: project,
      progress: progress.clamp(0, 100),
      totalTasks: total is num ? total.toInt() : int.tryParse('$total') ?? 0,
      overdue: overdue is num ? overdue.toInt() : int.tryParse('$overdue') ?? 0,
      onOpenTaskList: onOpenTaskList,
    );

    final workspace = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ProjectLinkedRecordsPanel(projectId: projectId),
        const SizedBox(height: 12),
        activity,
      ],
    );

    return ListView(
      padding: AppTheme.formPadding,
      children: [
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: workspace),
              const SizedBox(width: 16),
              Expanded(flex: 2, child: sidebar),
            ],
          )
        else ...[
          sidebar,
          const SizedBox(height: 16),
          workspace,
        ],
      ],
    );
  }
}

class _ProjectDetailsSidebar extends StatelessWidget {
  const _ProjectDetailsSidebar({
    required this.project,
    required this.progress,
    required this.totalTasks,
    required this.overdue,
    this.onOpenTaskList,
  });

  final Map<String, dynamic>? project;
  final double progress;
  final int totalTasks;
  final int overdue;
  final VoidCallback? onOpenTaskList;

  @override
  Widget build(BuildContext context) {
    final name = project?['project_name']?.toString() ?? 'Project';
    final code = project?['code']?.toString() ?? project?['project_code']?.toString();
    final desc = project?['description']?.toString().trim() ?? '';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Project details',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: AppTheme.muted,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              name,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            if (code != null && code.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(code, style: const TextStyle(color: AppTheme.muted, fontSize: 12)),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _KpiTile(
                    label: 'Progress',
                    value: '${progress.round()}%',
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: progress / 100,
                        minHeight: 6,
                        backgroundColor: AppTheme.border,
                        color: AppTheme.brand,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _KpiTile(label: 'Tasks', value: '$totalTasks'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _KpiTile(
                    label: 'Overdue',
                    value: '$overdue',
                    warn: overdue > 0,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Text(
              'Description',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
            const SizedBox(height: 6),
            Text(
              desc.isEmpty ? 'No description yet' : desc,
              style: TextStyle(
                color: desc.isEmpty ? AppTheme.muted : null,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Properties',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
            const SizedBox(height: 8),
            _PropRow(label: 'Status', child: StatusChip(status: project?['status']?.toString())),
            _PropRow(
              label: 'Priority',
              child: PriorityChip(priority: project?['priority']?.toString()),
            ),
            _PropRow(label: 'Site', value: labelOf(project?['site'])),
            _PropRow(
              label: 'Timeline',
              value:
                  '${formatDate(project?['timeline']?['start_date'])} → ${formatDate(project?['timeline']?['end_date'])}',
            ),
            _PropRow(label: 'Manager', value: labelOf(project?['project_manager'])),
            _PropRow(label: 'Lead', value: labelOf(project?['project_lead'])),
            if (onOpenTaskList != null) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onOpenTaskList,
                icon: const Icon(Icons.arrow_forward, size: 18),
                label: const Text('Open task list'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    this.child,
    this.warn = false,
  });

  final String label;
  final String value;
  final Widget? child;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.muted)),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: warn ? AppTheme.danger : null,
            ),
          ),
          if (child != null) ...[const SizedBox(height: 6), child!],
        ],
      ),
    );
  }
}

class _PropRow extends StatelessWidget {
  const _PropRow({
    required this.label,
    this.value,
    this.child,
  });

  final String label;
  final String? value;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
          ),
          Expanded(
            child: child ??
                Text(
                  (value == null || value!.isEmpty || value == '—') ? '—' : value!,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
          ),
        ],
      ),
    );
  }
}