import 'package:flutter/material.dart';

import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../utils/dpr_format.dart';
import '../utils/pms_constants.dart';
import '../utils/task_schedule.dart';

/// Project Kanban — summary + columns (web `ProjectBoardPanel`).
class ProjectKanbanPanel extends StatelessWidget {
  const ProjectKanbanPanel({
    super.key,
    required this.board,
    required this.onOpen,
    required this.onChangeStatus,
  });

  final Map<String, dynamic>? board;
  final ValueChanged<String> onOpen;
  final void Function(Map<String, dynamic> task, String status) onChangeStatus;

  static const _coreColumnKeys = {
    'overdue',
    'not_started',
    'in_progress',
    'revise',
    'completed',
  };

  List<Map<String, dynamic>> _allTasksInGroups(Map<String, dynamic> groups) {
    final out = <Map<String, dynamic>>[];
    for (final entry in groups.entries) {
      final list = entry.value;
      if (list is! List) continue;
      for (final item in list) {
        if (item is Map) out.add(Map<String, dynamic>.from(item));
      }
    }
    return out;
  }

  List<Map<String, dynamic>> _overdueTasks(Map<String, dynamic> groups) {
    final seen = <String>{};
    final overdue = <Map<String, dynamic>>[];
    for (final task in _allTasksInGroups(groups)) {
      final id = task['_id']?.toString() ?? '';
      if (id.isEmpty || seen.contains(id) || !isTaskOverdue(task)) continue;
      seen.add(id);
      overdue.add(task);
    }
    return overdue;
  }

  List<Map<String, dynamic>> _columnItems(Map<String, dynamic> groups, String key) {
    if (key == 'overdue') return _overdueTasks(groups);
    final list = groups[key];
    if (list is! List) return const [];
    final items = list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    if (key == 'not_started') {
      return items.where((t) => !isTaskOverdue(t)).toList();
    }
    return items;
  }

  int _countInGroups(Map<String, dynamic> groups, String key) =>
      _columnItems(groups, key).length;

  int _totalTasks(Map<String, dynamic> groups, Map<String, dynamic> counts) {
    var fromCounts = 0;
    counts.forEach((key, n) {
      if (key == 'overdue' || key == 'total') return;
      if (n is num) fromCounts += n.toInt();
    });
    if (fromCounts > 0) return fromCounts;
    var n = 0;
    for (final col in _boardColumns) {
      if (col.$1 == 'overdue') continue;
      n += ((groups[col.$1] is List) ? (groups[col.$1] as List).length : 0);
    }
    return n;
  }

  static const _boardColumns = [
    ('overdue', 'Overdue', Color(0xFFDC2626)),
    ('not_started', 'Pending', Color(0xFF2563EB)),
    ('in_progress', 'In Progress', Color(0xFFD97706)),
    ('revise', 'Revised', Color(0xFFE11D48)),
    ('pending_approval', 'Pending Approval', Color(0xFF7C3AED)),
    ('on_hold', 'On Hold', Color(0xFFEAB308)),
    ('completed', 'Completed', Color(0xFF198754)),
    ('cancelled', 'Cancelled', Color(0xFF64748B)),
  ];

  @override
  Widget build(BuildContext context) {
    final groups = (board?['groups'] is Map)
        ? Map<String, dynamic>.from(board!['groups'] as Map)
        : <String, dynamic>{};
    final counts = (board?['counts'] is Map)
        ? Map<String, dynamic>.from(board!['counts'] as Map)
        : <String, dynamic>{};
    final total = (counts['total'] is num)
        ? (counts['total'] as num).toInt()
        : _totalTasks(groups, counts);

    final summary = <_KanbanStat>[
      _KanbanStat('Total Tasks', total, Icons.list_alt_rounded, const Color(0xFF334155), 'total'),
      _KanbanStat(
        'Overdue',
        _overdueTasks(groups).length,
        Icons.warning_amber_rounded,
        const Color(0xFFDC2626),
        'overdue',
      ),
      _KanbanStat(
        'Completed',
        _countInGroups(groups, 'completed'),
        Icons.check_circle_outline,
        const Color(0xFF198754),
        'done',
      ),
      _KanbanStat(
        'In Progress',
        _countInGroups(groups, 'in_progress'),
        Icons.autorenew,
        const Color(0xFFD97706),
        'progress',
      ),
      _KanbanStat(
        'Pending',
        _columnItems(groups, 'not_started').length,
        Icons.hourglass_empty_outlined,
        const Color(0xFF2563EB),
        'pending',
      ),
      _KanbanStat(
        'Revised',
        _countInGroups(groups, 'revise'),
        Icons.edit_outlined,
        const Color(0xFFE11D48),
        'revise',
      ),
    ];

    final visibleColumns = _boardColumns.where((col) {
      final items = _columnItems(groups, col.$1);
      if (_coreColumnKeys.contains(col.$1)) return true;
      return items.isNotEmpty;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.35,
            children: [for (final s in summary) _SummaryCard(stat: s)],
          ),
        ),
        if (total == 0)
          Expanded(
            child: Card(
              margin: const EdgeInsets.all(12),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.view_kanban_outlined,
                        size: 44,
                        color: AppTheme.brand.withValues(alpha: 0.45),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'No tasks on the Kanban',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Add a task to start tracking this project on the Kanban.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppTheme.muted, height: 1.35),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
        else
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              children: [
                for (final col in visibleColumns)
                  SizedBox(
                    width: 260,
                    child: Card(
                      margin: const EdgeInsets.only(right: 10),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            color: col.$3.withValues(alpha: 0.08),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    col.$2,
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                                  ),
                                ),
                                Text(
                                  '${_columnItems(groups, col.$1).length}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                    color: col.$3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: _KanbanColumn(
                              tone: col.$1,
                              items: _columnItems(groups, col.$1),
                              onOpen: onOpen,
                              onChangeStatus: onChangeStatus,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _KanbanStat {
  const _KanbanStat(this.label, this.value, this.icon, this.color, this.tone);
  final String label;
  final int value;
  final IconData icon;
  final Color color;
  final String tone;
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.stat});
  final _KanbanStat stat;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.black.withValues(alpha: 0.06)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    stat.label.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.4,
                      color: AppTheme.muted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${stat.value}',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 22,
                      height: 1,
                      color: stat.tone == 'total' ? const Color(0xFF0F172A) : stat.color,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: stat.color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(stat.icon, size: 18, color: stat.color),
            ),
          ],
        ),
      ),
    );
  }
}

class _KanbanColumn extends StatelessWidget {
  const _KanbanColumn({
    required this.tone,
    required this.items,
    required this.onOpen,
    required this.onChangeStatus,
  });

  final String tone;
  final List<Map<String, dynamic>> items;
  final ValueChanged<String> onOpen;
  final void Function(Map<String, dynamic> task, String status) onChangeStatus;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const Center(
        child: Text('No tasks', style: TextStyle(color: AppTheme.muted, fontSize: 12)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: items.length,
      itemBuilder: (context, i) => _BoardTaskCard(
        task: items[i],
        tone: tone,
        onOpen: onOpen,
        onChangeStatus: onChangeStatus,
      ),
    );
  }
}

class _BoardTaskCard extends StatelessWidget {
  const _BoardTaskCard({
    required this.task,
    required this.tone,
    required this.onOpen,
    required this.onChangeStatus,
  });

  final Map<String, dynamic> task;
  final String tone;
  final ValueChanged<String> onOpen;
  final void Function(Map<String, dynamic> task, String status) onChangeStatus;

  @override
  Widget build(BuildContext context) {
    final id = idOf(task);
    final prog = ((task['current_progress'] is num) ? task['current_progress'] as num : 0)
        .toDouble()
        .clamp(0, 100);
    final overdueLabel = tone == 'overdue' ? formatTaskOverdueLabel(task) : null;
    final start = formatDprDate(task['start_date']);
    final due = formatDprDate(task['due_date']);
    String? range;
    if (start != '—' && due != '—') {
      range = '$start – $due';
    } else if (due != '—') {
      range = 'Due $due';
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: id == null ? null : () => onOpen(id),
        onLongPress: () async {
          final picked = await showModalBottomSheet<String>(
            context: context,
            builder: (ctx) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final s in PmsConstants.taskSettableStatuses)
                    ListTile(
                      title: Text(s.$2),
                      onTap: () => Navigator.pop(ctx, s.$1),
                    ),
                ],
              ),
            ),
          );
          if (picked != null) onChangeStatus(task, picked);
        },
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                task['title']?.toString() ?? 'Task',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              if (range != null) ...[
                const SizedBox(height: 4),
                Text(range, style: const TextStyle(fontSize: 11, color: AppTheme.muted)),
              ],
              if (overdueLabel != null) ...[
                const SizedBox(height: 4),
                Text(
                  overdueLabel,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFDC2626)),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: prog / 100,
                        minHeight: 6,
                        backgroundColor: const Color(0xFFE2E8F0),
                        color: AppTheme.brand,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('${prog.round()}%', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}