import 'package:flutter/material.dart';

import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../utils/dpr_format.dart';

class ProjectScheduleForecastPanel extends StatefulWidget {
  const ProjectScheduleForecastPanel({
    super.key,
    required this.forecast,
    required this.loading,
    required this.busy,
    required this.canRefresh,
    required this.canAccept,
    required this.allowAccept,
    required this.onRefresh,
    required this.onAccept,
  });

  final Map<String, dynamic>? forecast;
  final bool loading;
  final String? busy;
  final bool canRefresh;
  final bool canAccept;
  final bool allowAccept;
  final VoidCallback onRefresh;
  final void Function(List<String> taskIds, void Function() clearSelection) onAccept;

  @override
  State<ProjectScheduleForecastPanel> createState() => _ProjectScheduleForecastPanelState();
}

class _ProjectScheduleForecastPanelState extends State<ProjectScheduleForecastPanel> {
  final _selected = <String>{};

  void _toggleAll(List<String> ids, bool on) {
    setState(() {
      _selected
        ..clear()
        ..addAll(on ? ids : const []);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.loading && widget.forecast == null) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Text('Loading schedule forecast…', style: TextStyle(color: AppTheme.muted, fontSize: 13)),
      );
    }
    final forecast = widget.forecast;
    if (forecast == null) return const SizedBox.shrink();

    final driving = asMapList(forecast['driving_tasks'] is List ? forecast['driving_tasks'] as List : const []);
    final tl = forecast['project'] is Map
        ? (forecast['project'] as Map)['timeline'] is Map
            ? Map<String, dynamic>.from((forecast['project'] as Map)['timeline'] as Map)
            : const <String, dynamic>{}
        : const <String, dynamic>{};
    final allIds = driving
        .map((t) => idOf(t['task_id']) ?? idOf(t['task']) ?? '')
        .where((id) => id.isNotEmpty)
        .toList();

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Schedule forecast', style: AppTheme.titleSmall),
                      const SizedBox(height: 4),
                      Text(
                        'Model ${forecast['model_version'] ?? 'p1-deterministic-v1'} — refresh after progress updates.',
                        style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
                      ),
                    ],
                  ),
                ),
                if (widget.canRefresh)
                  OutlinedButton(
                    onPressed: widget.busy != null ? null : widget.onRefresh,
                    child: Text(widget.busy == 'refresh' ? 'Refreshing…' : 'Refresh estimates'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _stat('Planned finish', formatDprDate(tl['end_date'])),
                ),
                Expanded(
                  child: _stat('Estimated finish', formatDprDate(tl['estimated_end_date'])),
                ),
              ],
            ),
            if (tl['estimated_vs_planned_days'] != null) ...[
              const SizedBox(height: 8),
              Text(
                'Vs plan: ${tl['estimated_vs_planned_days']} day(s)',
                style: AppTheme.bodySmall.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
            if (driving.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Driving tasks', style: AppTheme.titleSmall.copyWith(fontSize: 14)),
              CheckboxListTile(
                value: _selected.length == allIds.length && allIds.isNotEmpty,
                tristate: _selected.isNotEmpty && _selected.length < allIds.length,
                onChanged: (v) => _toggleAll(allIds, v == true),
                title: const Text('Select all', style: TextStyle(fontSize: 13)),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
              ),
              for (final t in driving.take(12))
                CheckboxListTile(
                  value: _selected.contains(idOf(t['task_id']) ?? idOf(t['task'])),
                  onChanged: (v) {
                    final id = idOf(t['task_id']) ?? idOf(t['task']) ?? '';
                    if (id.isEmpty) return;
                    setState(() {
                      if (v == true) {
                        _selected.add(id);
                      } else {
                        _selected.remove(id);
                      }
                    });
                  },
                  title: Text(t['title']?.toString() ?? 'Task', style: const TextStyle(fontSize: 13)),
                  subtitle: Text(
                    formatDprDate(t['estimated_end_date'] ?? t['due_date']),
                    style: const TextStyle(fontSize: 12),
                  ),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                ),
              if (widget.canAccept && widget.allowAccept)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: FilledButton(
                    onPressed: _selected.isEmpty || widget.busy != null
                        ? null
                        : () => widget.onAccept(_selected.toList(), () => setState(_selected.clear)),
                    child: Text(widget.busy == 'accept' ? 'Applying…' : 'Accept selected into plan'),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTheme.bodySmall.copyWith(color: AppTheme.muted)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    );
  }
}