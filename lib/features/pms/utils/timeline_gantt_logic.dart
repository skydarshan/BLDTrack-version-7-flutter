import 'package:flutter/material.dart' show Color;

import 'dpr_format.dart';

const timelineDayMs = 86400000;
const timelineRowHeight = 72.0;
const timelineSidebarWidth = 168.0;
const timelineScaleDefaults = {'day': 48.0, 'week': 36.0, 'month': 16.0};
const timelineZoomMin = 10.0;
const timelineZoomMax = 72.0;
const timelineDayLetters = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];

DateTime timelineStartOfDay(dynamic value) {
  final d = parseApiDate(value) ?? DateTime.tryParse('$value');
  if (d == null) return DateTime.now();
  return DateTime(d.year, d.month, d.day);
}

DateTime timelineAddDays(DateTime value, int days) {
  final d = timelineStartOfDay(value);
  return DateTime(d.year, d.month, d.day + days);
}

class TimelineGanttNode {
  TimelineGanttNode(Map<String, dynamic> raw)
      : raw = Map<String, dynamic>.from(raw),
        children = [];

  final Map<String, dynamic> raw;
  final List<TimelineGanttNode> children;

  String get id => raw['_id']?.toString() ?? '';
  String get title => raw['title']?.toString() ?? 'Task';
  String get status => raw['status']?.toString() ?? '';
}

List<TimelineGanttNode> buildTimelineForest(List<Map<String, dynamic>> tasks) {
  final nodes = <String, TimelineGanttNode>{};
  for (final t in tasks) {
    final id = t['_id']?.toString() ?? '';
    if (id.isEmpty) continue;
    nodes[id] = TimelineGanttNode(t);
  }
  final roots = <TimelineGanttNode>[];
  for (final node in nodes.values) {
    final parent = node.raw['parentTask'];
    final pid = parent?.toString() ?? '';
    if (pid.isNotEmpty && nodes.containsKey(pid)) {
      nodes[pid]!.children.add(node);
    } else {
      roots.add(node);
    }
  }
  int byStart(TimelineGanttNode a, TimelineGanttNode b) {
    final sa = parseApiDate(a.raw['start_effective'])?.millisecondsSinceEpoch ?? 1 << 62;
    final sb = parseApiDate(b.raw['start_effective'])?.millisecondsSinceEpoch ?? 1 << 62;
    return sa.compareTo(sb);
  }

  void sortRec(List<TimelineGanttNode> list) {
    list.sort(byStart);
    for (final n in list) {
      sortRec(n.children);
    }
  }

  sortRec(roots);
  return roots;
}

List<String> collectExpandableIds(List<TimelineGanttNode> nodes) {
  final out = <String>[];
  for (final n in nodes) {
    if (n.children.isNotEmpty) {
      out.add(n.id);
      out.addAll(collectExpandableIds(n.children));
    }
  }
  return out;
}

class TimelineFlatRow {
  const TimelineFlatRow({
    required this.node,
    required this.depth,
    required this.hasChildren,
    required this.id,
  });

  final TimelineGanttNode node;
  final int depth;
  final bool hasChildren;
  final String id;
}

List<TimelineFlatRow> flattenTimelineRows(
  List<TimelineGanttNode> nodes,
  Set<String> expandedIds, [
  int depth = 0,
]) {
  final out = <TimelineFlatRow>[];
  for (final node in nodes) {
    final hasChildren = node.children.isNotEmpty;
    out.add(TimelineFlatRow(node: node, depth: depth, hasChildren: hasChildren, id: node.id));
    if (hasChildren && expandedIds.contains(node.id)) {
      out.addAll(flattenTimelineRows(node.children, expandedIds, depth + 1));
    }
  }
  return out;
}

class TimelineRange {
  const TimelineRange({required this.min, required this.max, required this.days});

  final int min;
  final int max;
  final List<int> days;

  int get dayCount => days.length;
}

({int start, int end, bool open})? actualSpan(Map<String, dynamic> task) {
  final startRaw = task['actual_start'];
  if (startRaw == null) return null;
  final start = timelineStartOfDay(startRaw).millisecondsSinceEpoch;
  final end = task['actual_end'] != null
      ? timelineStartOfDay(task['actual_end']).millisecondsSinceEpoch
      : timelineStartOfDay(DateTime.now()).millisecondsSinceEpoch;
  return (start: start, end: end < start ? start : end, open: task['actual_end'] == null);
}

({int start, int end})? lateSpan(Map<String, dynamic> task) {
  final days = task['delayed_by_days'];
  if (days is! num || days <= 0 || task['due_effective'] == null) return null;
  final due = timelineStartOfDay(task['due_effective']).millisecondsSinceEpoch;
  return (start: due + timelineDayMs, end: due + days.toInt() * timelineDayMs);
}

({int start, int end})? estimatedSpan(Map<String, dynamic> task) {
  final finish = task['estimated_finish'];
  if (finish == null) return null;
  final start = task['estimated_start'] != null
      ? timelineStartOfDay(task['estimated_start']).millisecondsSinceEpoch
      : timelineStartOfDay(finish).millisecondsSinceEpoch;
  final end = timelineStartOfDay(finish).millisecondsSinceEpoch;
  return (start: start, end: end < start ? start : end);
}

TimelineRange? computeTimelineRange(List<Map<String, dynamic>> tasks) {
  int? min;
  int? max;
  void take(int? ms) {
    if (ms == null) return;
    min = min == null ? ms : (ms < min! ? ms : min);
    max = max == null ? ms : (ms > max! ? ms : max);
  }

  for (final t in tasks) {
    if (t['start_effective'] != null) {
      take(timelineStartOfDay(t['start_effective']).millisecondsSinceEpoch);
    }
    if (t['due_effective'] != null) {
      take(timelineStartOfDay(t['due_effective']).millisecondsSinceEpoch);
    }
    final actual = actualSpan(t);
    if (actual != null) {
      take(actual.start);
      take(actual.end);
    }
    final late = lateSpan(t);
    if (late != null) take(late.end);
    final est = estimatedSpan(t);
    if (est != null) {
      take(est.start);
      take(est.end);
    }
  }
  if (min == null || max == null) return null;
  var lo = timelineAddDays(DateTime.fromMillisecondsSinceEpoch(min!), -2).millisecondsSinceEpoch;
  var hi = timelineAddDays(DateTime.fromMillisecondsSinceEpoch(max!), 3).millisecondsSinceEpoch;
  if (hi <= lo) hi = timelineAddDays(DateTime.fromMillisecondsSinceEpoch(lo), 7).millisecondsSinceEpoch;
  final days = <int>[];
  for (var t = lo; t <= hi; t += timelineDayMs) {
    days.add(t);
  }
  return TimelineRange(min: lo, max: hi, days: days);
}

class TimelineBand {
  const TimelineBand({required this.key, required this.label, required this.days});

  final String key;
  final String label;
  final List<int> days;
}

String formatWeekBand(DateTime start, DateTime end) {
  final sameYear = start.year == end.year;
  final left = '${start.day.toString().padLeft(2, '0')} ${_monthShort(start.month)}';
  final right = sameYear
      ? '${end.day.toString().padLeft(2, '0')} ${_monthShort(end.month)}'
      : '${end.day.toString().padLeft(2, '0')} ${_monthShort(end.month)} ${end.year}';
  return '$left – $right, ${end.year}';
}

String _monthShort(int m) {
  const names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return names[m - 1];
}

String formatMonthBand(int ts) {
  final d = DateTime.fromMillisecondsSinceEpoch(ts);
  return '${_monthLong(d.month)} ${d.year}';
}

String _monthLong(int m) {
  const names = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return names[m - 1];
}

List<TimelineBand> computeTimelineBands(TimelineRange? range, String scale) {
  if (range == null || range.days.isEmpty) return const [];
  if (scale == 'month') {
    final groups = <TimelineBand>[];
    for (final ts in range.days) {
      final d = DateTime.fromMillisecondsSinceEpoch(ts);
      final key = '${d.year}-${d.month}';
      if (groups.isNotEmpty && groups.last.key == key) {
        groups[groups.length - 1] = TimelineBand(
          key: key,
          label: groups.last.label,
          days: [...groups.last.days, ts],
        );
      } else {
        groups.add(TimelineBand(key: key, label: formatMonthBand(ts), days: [ts]));
      }
    }
    return groups;
  }
  final groups = <TimelineBand>[];
  for (final ts in range.days) {
    final d = DateTime.fromMillisecondsSinceEpoch(ts);
    final weekStart = timelineAddDays(d, -((d.weekday + 6) % 7));
    final key = weekStart.toIso8601String().substring(0, 10);
    if (groups.isNotEmpty && groups.last.key == key) {
      groups[groups.length - 1] = TimelineBand(
        key: key,
        label: groups.last.label,
        days: [...groups.last.days, ts],
      );
    } else {
      final weekEnd = timelineAddDays(weekStart, 6);
      groups.add(
        TimelineBand(
          key: key,
          label: formatWeekBand(weekStart, weekEnd),
          days: [ts],
        ),
      );
    }
  }
  return groups;
}

String taskRowStatusTone(String? status) {
  if (status == 'completion_requested' || status == 'pending_approval') return 'purple';
  if (status == 'in_progress') return 'blue';
  if (status == 'completed') return 'green';
  if (status == 'revise') return 'orange';
  if (status == 'on_hold') return 'yellow';
  if (status == 'cancelled') return 'red';
  if (status == 'not_started') return 'sky';
  return 'gray';
}

String timelineStatusLabel(String? status) {
  if (status == null || status.isEmpty) return 'Unknown';
  if (status == 'completion_requested' || status == 'pending_approval') {
    return 'Pending Approval';
  }
  if (status == 'revise') return 'Needs Revision';
  final raw = status.replaceAll('_', ' ');
  return raw.split(' ').map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}').join(' ');
}

Color toneColor(String tone) {
  switch (tone) {
    case 'purple':
      return const Color(0xFF7C3AED);
    case 'green':
      return const Color(0xFF22C55E);
    case 'blue':
      return const Color(0xFF3B82F6);
    case 'sky':
      return const Color(0xFF0EA5E9);
    case 'yellow':
      return const Color(0xFFEAB308);
    case 'orange':
      return const Color(0xFFF97316);
    case 'red':
      return const Color(0xFFEF4444);
    default:
      return const Color(0xFF94A3B8);
  }
}
