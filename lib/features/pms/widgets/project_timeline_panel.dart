import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../utils/dpr_format.dart';
import '../utils/task_schedule.dart';
import '../utils/timeline_gantt_logic.dart';

/// Gantt chart (web `ProjectTimelinePanel.jsx`).
class ProjectTimelinePanel extends StatefulWidget {
  const ProjectTimelinePanel({
    super.key,
    required this.timeline,
    this.busy = false,
    this.error,
    this.filtered = false,
    this.criticalPath,
    this.baseline,
    this.onViewTask,
  });

  final Map<String, dynamic>? timeline;
  final bool busy;
  final String? error;
  final bool filtered;
  final Map<String, dynamic>? criticalPath;
  final Map<String, dynamic>? baseline;
  final void Function(Map<String, dynamic> task)? onViewTask;

  @override
  State<ProjectTimelinePanel> createState() => _ProjectTimelinePanelState();
}

class _ProjectTimelinePanelState extends State<ProjectTimelinePanel> {
  String _scale = 'week';
  double _pxPerDay = timelineScaleDefaults['week']!;
  late Set<String> _expandedIds;
  final _headH = ScrollController();
  final _chartH = ScrollController();
  final _bodyV = ScrollController();
  bool _syncing = false;
  bool _didAutoToday = false;

  @override
  void initState() {
    super.initState();
    _expandedIds = {};
    _headH.addListener(() => _syncH(_headH, _chartH));
    _chartH.addListener(() => _syncH(_chartH, _headH));
  }

  @override
  void dispose() {
    _headH.dispose();
    _chartH.dispose();
    _bodyV.dispose();
    super.dispose();
  }

  void _syncH(ScrollController source, ScrollController target) {
    if (_syncing || !source.hasClients || !target.hasClients) return;
    _syncing = true;
    target.jumpTo(source.offset);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncing = false);
  }

  List<Map<String, dynamic>> get _tasks {
    final raw = widget.timeline?['tasks'];
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Set<String> get _criticalIds {
    final list = widget.criticalPath?['critical_path'];
    if (list is! List) return {};
    return list.map((e) => e.toString()).toSet();
  }

  Map<String, Map<String, dynamic>> get _baselineByTask {
    final list = widget.baseline?['tasks'];
    if (list is! List) return {};
    final out = <String, Map<String, dynamic>>{};
    for (final row in list) {
      if (row is! Map) continue;
      final m = Map<String, dynamic>.from(row);
      final id = m['task_id']?.toString() ?? '';
      if (id.isNotEmpty) out[id] = m;
    }
    return out;
  }

  @override
  void didUpdateWidget(covariant ProjectTimelinePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.timeline != widget.timeline) {
      final forest = buildTimelineForest(_tasks);
      _expandedIds = collectExpandableIds(forest).toSet();
      _didAutoToday = false;
    }
  }

  void _scrollBoth(double left) {
    if (_headH.hasClients) _headH.jumpTo(left);
    if (_chartH.hasClients) _chartH.jumpTo(left);
  }

  void _handleToday(double? todayLeft, double viewport) {
    if (todayLeft == null) return;
    _scrollBoth((todayLeft - viewport / 2).clamp(0, double.infinity));
  }

  void _handleFit(TimelineRange? range, double viewport) {
    if (range == null || range.dayCount == 0) return;
    final next = (viewport / range.dayCount).floorToDouble();
    setState(() {
      _pxPerDay = next.clamp(timelineZoomMin, timelineZoomMax);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.busy) {
      return const Card(
        margin: EdgeInsets.symmetric(horizontal: 12),
        child: Padding(
          padding: EdgeInsets.all(48),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    if (widget.error != null && widget.error!.isNotEmpty) {
      return Card(
        margin: const EdgeInsets.symmetric(horizontal: 12),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Text('Could not load Gantt Chart', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(widget.error!, style: const TextStyle(color: AppTheme.muted)),
            ],
          ),
        ),
      );
    }

    final forest = buildTimelineForest(_tasks);
    if (_expandedIds.isEmpty && forest.isNotEmpty) {
      _expandedIds = collectExpandableIds(forest).toSet();
    }
    final rows = flattenTimelineRows(forest, _expandedIds);
    final range = computeTimelineRange(_tasks);
    final bands = computeTimelineBands(range, _scale);
    final chartWidth = range != null ? range.dayCount * _pxPerDay : 0.0;
    final todayMs = timelineStartOfDay(DateTime.now()).millisecondsSinceEpoch;
    final todayLeft = range != null ? ((todayMs - range.min) / timelineDayMs) * _pxPerDay : null;
    final showToday = range != null && todayMs >= range.min && todayMs <= range.max;
    final datedCount = _tasks
        .where((t) => t['start_effective'] != null && t['due_effective'] != null)
        .length;
    final matchedCount = _tasks.where((t) => t['matched'] != false).length;

    final emptyGantt = _tasks.isEmpty || range == null;

    if (!_didAutoToday && !emptyGantt && showToday && todayLeft != null) {
      _didAutoToday = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_chartH.hasClients) return;
        _handleToday(todayLeft, _chartH.position.viewportDimension);
      });
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      elevation: 0.5,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.black.withValues(alpha: 0.06)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Gantt Chart',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            Text(
              emptyGantt
                  ? 'Visual schedule of project phases and tasks'
                  : 'Visual schedule of project phases and tasks · $datedCount scheduled / ${_tasks.length} tasks'
                      '${widget.filtered ? ' · $matchedCount match the filter${matchedCount < _tasks.length ? ', parents shown in grey' : ''}' : ''}',
              style: const TextStyle(fontSize: 11, color: AppTheme.muted, height: 1.35),
            ),
            const SizedBox(height: 10),
            _Toolbar(
              scale: _scale,
              onToday: !emptyGantt && showToday
                  ? () {
                      if (_chartH.hasClients) {
                        _handleToday(todayLeft, _chartH.position.viewportDimension);
                      }
                    }
                  : null,
              onFit: emptyGantt
                  ? null
                  : () {
                      final r = range;
                      if (r == null || !_chartH.hasClients) return;
                      _handleFit(r, _chartH.position.viewportDimension);
                    },
              onExpand: emptyGantt
                  ? null
                  : () => setState(() => _expandedIds = collectExpandableIds(forest).toSet()),
              onCollapse: emptyGantt ? null : () => setState(() => _expandedIds = {}),
              onZoom: (d) => setState(() {
                _pxPerDay = (_pxPerDay + d).clamp(timelineZoomMin, timelineZoomMax);
              }),
              onScale: (s) => setState(() {
                _scale = s;
                _pxPerDay = timelineScaleDefaults[s] ?? _pxPerDay;
              }),
            ),
            const SizedBox(height: 10),
            if (emptyGantt)
              SizedBox(
                height: 220,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0xFFEEF2F7)),
                    borderRadius: BorderRadius.circular(12),
                    color: Colors.white,
                  ),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.calendar_month_outlined,
                            size: 36,
                            color: AppTheme.brand.withValues(alpha: 0.45),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            widget.filtered ? 'No tasks match the filter' : 'No Gantt Chart data',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            widget.filtered
                                ? 'Try another location or work type.'
                                : 'Tasks need start and due dates to appear on the schedule.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppTheme.muted, fontSize: 13, height: 1.35),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
            else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 520),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: const Color(0xFFEEF2F7)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    SizedBox(
                      height: 64,
                      child: Row(
                        children: [
                          const SizedBox(
                            width: timelineSidebarWidth,
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(10, 0, 8, 10),
                              child: Align(
                                alignment: Alignment.bottomLeft,
                                child: Text(
                                  'TASK / PHASE',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.4,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: SingleChildScrollView(
                              controller: _headH,
                              scrollDirection: Axis.horizontal,
                              child: SizedBox(
                                width: chartWidth,
                                child: Column(
                                  children: [
                                    Row(
                                      children: [
                                        for (final band in bands)
                                          Container(
                                            width: band.days.length * _pxPerDay,
                                            padding: const EdgeInsets.symmetric(vertical: 6),
                                            decoration: const BoxDecoration(
                                              border: Border(bottom: BorderSide(color: Color(0xFFEEF2F7))),
                                            ),
                                            child: Text(
                                              band.label,
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                                            ),
                                          ),
                                      ],
                                    ),
                                    Row(
                                      children: [
                                        for (final ts in range.days)
                                          _DayCell(ts: ts, width: _pxPerDay, scale: _scale),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: SingleChildScrollView(
                        controller: _bodyV,
                        child: SizedBox(
                          height: rows.length * timelineRowHeight,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: timelineSidebarWidth,
                                child: Column(
                                  children: [
                                    for (var i = 0; i < rows.length; i++)
                                      SizedBox(
                                        height: timelineRowHeight,
                                        child: _SidebarRow(
                                          row: rows[i],
                                          expanded: _expandedIds.contains(rows[i].id),
                                          onToggle: () => setState(() {
                                            final id = rows[i].id;
                                            if (_expandedIds.contains(id)) {
                                              _expandedIds.remove(id);
                                            } else {
                                              _expandedIds.add(id);
                                            }
                                          }),
                                          onOpen: widget.onViewTask == null
                                              ? null
                                              : () => widget.onViewTask!(rows[i].node.raw),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: SingleChildScrollView(
                                  controller: _chartH,
                                  scrollDirection: Axis.horizontal,
                                  child: SizedBox(
                                    width: chartWidth,
                                    height: rows.length * timelineRowHeight,
                                    child: Stack(
                                      children: [
                                        for (var i = 0; i < range.days.length; i++)
                                          Positioned(
                                            left: i * _pxPerDay,
                                            top: 0,
                                            bottom: 0,
                                            width: _pxPerDay,
                                            child: ColoredBox(
                                              color: _gridColor(range.days[i], i),
                                            ),
                                          ),
                                        if (showToday && todayLeft != null)
                                          Positioned(
                                            left: todayLeft + _pxPerDay / 2,
                                            top: 0,
                                            bottom: 0,
                                            width: 2,
                                            child: const ColoredBox(color: Color(0xFFDC2626)),
                                          ),
                                        for (var i = 0; i < rows.length; i++)
                                          ..._barsForRow(
                                            rows[i],
                                            i,
                                            range,
                                            _pxPerDay,
                                            _criticalIds,
                                            _baselineByTask,
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (!emptyGantt) ...[
              const SizedBox(height: 10),
              const _Legend(),
            ],
          ],
        ),
      ),
    );
  }

  Color _gridColor(int ts, int index) {
    final d = DateTime.fromMillisecondsSinceEpoch(ts);
    final weekend = d.weekday == DateTime.saturday || d.weekday == DateTime.sunday;
    if (weekend) return const Color(0xFFF8FAFC);
    return index.isEven ? Colors.white : const Color(0xFFFAFBFC);
  }

  List<Widget> _barsForRow(
    TimelineFlatRow row,
    int index,
    TimelineRange range,
    double pxPerDay,
    Set<String> criticalIds,
    Map<String, Map<String, dynamic>> baselineByTask,
  ) {
    final task = row.node.raw;
    final id = row.id;
    final matched = task['matched'] != false;
    final start = task['start_effective'] != null
        ? timelineStartOfDay(task['start_effective']).millisecondsSinceEpoch
        : null;
    final end = task['due_effective'] != null
        ? timelineStartOfDay(task['due_effective']).millisecondsSinceEpoch
        : null;
    final top = index * timelineRowHeight;
    final widgets = <Widget>[];

    void placeBar({
      required double barTop,
      required int barStart,
      required int barEnd,
      required Color color,
      String? label,
      double height = 10,
      bool outline = false,
    }) {
      final left = ((barStart - range.min) / timelineDayMs) * pxPerDay + 4;
      final days = ((barEnd - barStart) / timelineDayMs).round() + 1;
      final width = (days * pxPerDay - 8).clamp(12.0, chartMax(range, pxPerDay));
      widgets.add(
        Positioned(
          left: left,
          top: barTop,
          width: width,
          height: height,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: matched ? color : const Color(0xFFE2E8F0),
              borderRadius: BorderRadius.circular(4),
              border: outline ? Border.all(color: const Color(0xFFDC2626), width: 2) : null,
            ),
            child: label != null
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 9, color: matched ? Colors.white : const Color(0xFF64748B)),
                    ),
                  )
                : null,
          ),
        ),
      );
    }

    final late = lateSpan(task);
    if (late != null) {
      placeBar(
        barTop: top + 14,
        barStart: late.start,
        barEnd: late.end,
        color: const Color(0xFFFECACA),
        height: 6,
      );
    }

    final base = baselineByTask[id];
    if (base?['baseline_start'] != null && base?['baseline_due'] != null) {
      placeBar(
        barTop: top + 30,
        barStart: timelineStartOfDay(base!['baseline_start']).millisecondsSinceEpoch,
        barEnd: timelineStartOfDay(base['baseline_due']).millisecondsSinceEpoch,
        color: const Color(0xFFCBD5E1).withValues(alpha: 0.9),
        height: 5,
      );
    }

    if (start == null || end == null) {
      widgets.add(
        Positioned(
          left: 8,
          top: top + 22,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFE2E8F0),
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Text('No dates set', style: TextStyle(fontSize: 10, color: Color(0xFF64748B))),
          ),
        ),
      );
    } else {
      final tone = task['status']?.toString() == 'not_started'
          ? 'gray'
          : taskRowStatusTone(task['status']?.toString());
      final isCritical = criticalIds.contains(id);
      placeBar(
        barTop: top + 10,
        barStart: start,
        barEnd: end,
        color: toneColor(tone),
        label: formatDprDate(task['start_effective']),
        outline: isCritical,
      );
    }

    final est = estimatedSpan(task);
    if (est != null) {
      placeBar(
        barTop: top + 40,
        barStart: est.start,
        barEnd: est.end,
        color: const Color(0xFF38BDF8).withValues(alpha: 0.55),
        height: 5,
      );
    }
    final actual = actualSpan(task);
    if (actual != null) {
      placeBar(
        barTop: top + 54,
        barStart: actual.start,
        barEnd: actual.end,
        color: const Color(0xFF059669).withValues(alpha: 0.75),
        height: 5,
      );
    }
    return widgets;
  }

  double chartMax(TimelineRange range, double px) => range.dayCount * px;
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.ts, required this.width, required this.scale});

  final int ts;
  final double width;
  final String scale;

  @override
  Widget build(BuildContext context) {
    final d = DateTime.fromMillisecondsSinceEpoch(ts);
    final weekend = d.weekday == DateTime.saturday || d.weekday == DateTime.sunday;
    return Container(
      width: width,
      padding: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: weekend ? const Color(0xFFF8FAFC) : null,
        border: const Border(right: BorderSide(color: Color(0xFFEEF2F7))),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Text('${d.day}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600)),
          if (scale != 'month')
            Text(
              timelineDayLetters[d.weekday % 7],
              style: const TextStyle(fontSize: 9, color: Color(0xFF94A3B8)),
            ),
        ],
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.scale,
    required this.onToday,
    required this.onFit,
    required this.onExpand,
    required this.onCollapse,
    required this.onZoom,
    required this.onScale,
  });

  final String scale;
  final VoidCallback? onToday;
  final VoidCallback? onFit;
  final VoidCallback? onExpand;
  final VoidCallback? onCollapse;
  final void Function(double delta) onZoom;
  final ValueChanged<String> onScale;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      alignment: WrapAlignment.end,
      children: [
        OutlinedButton(
          onPressed: onToday,
          style: _btn,
          child: const Text('Today', style: TextStyle(fontSize: 11)),
        ),
        OutlinedButton(onPressed: onFit, style: _btn, child: const Text('Fit', style: TextStyle(fontSize: 11))),
        OutlinedButton(onPressed: onExpand, style: _btn, child: const Text('Expand', style: TextStyle(fontSize: 11))),
        OutlinedButton(
          onPressed: onCollapse,
          style: _btn,
          child: const Text('Collapse', style: TextStyle(fontSize: 11)),
        ),
        OutlinedButton(onPressed: () => onZoom(-4), style: _btn, child: const Icon(Icons.remove, size: 16)),
        OutlinedButton(onPressed: () => onZoom(4), style: _btn, child: const Icon(Icons.add, size: 16)),
        SegmentedButton<String>(
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
          segments: const [
            ButtonSegment(value: 'day', label: Text('Day', style: TextStyle(fontSize: 10))),
            ButtonSegment(value: 'week', label: Text('Week', style: TextStyle(fontSize: 10))),
            ButtonSegment(value: 'month', label: Text('Month', style: TextStyle(fontSize: 10))),
          ],
          selected: {scale},
          onSelectionChanged: (s) => onScale(s.first),
        ),
      ],
    );
  }

  static final _btn = OutlinedButton.styleFrom(
    visualDensity: VisualDensity.compact,
    padding: const EdgeInsets.symmetric(horizontal: 8),
    minimumSize: const Size(0, 32),
  );
}

class _SidebarRow extends StatelessWidget {
  const _SidebarRow({
    required this.row,
    required this.expanded,
    required this.onToggle,
    this.onOpen,
  });

  final TimelineFlatRow row;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final task = row.node.raw;
    final matched = task['matched'] != false;
    final tone = taskRowStatusTone(task['status']?.toString());
    final prog = (task['current_progress'] is num) ? (task['current_progress'] as num).toDouble() : 0.0;
    final expected = task['expected_progress'];
    final delayed = delayedByLabel(task);
    final behind = delayed == null && isBehindPlan(task);

    return Container(
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFEEF2F7)))),
      padding: EdgeInsets.fromLTRB(6 + row.depth * 10.0, 6, 6, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (row.hasChildren)
                SizedBox(
                  width: 22,
                  height: 22,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    iconSize: 16,
                    onPressed: onToggle,
                    icon: Icon(expanded ? Icons.expand_more : Icons.chevron_right),
                  ),
                )
              else
                const SizedBox(width: 22),
              Expanded(
                child: GestureDetector(
                  onTap: onOpen,
                  child: Text(
                    row.node.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                      color: matched ? AppTheme.primary : const Color(0xFF64748B),
                    ),
                  ),
                ),
              ),
              Text('${prog.round()}%', style: const TextStyle(fontSize: 10, color: AppTheme.muted)),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              _StatusPill(status: task['status']?.toString()),
              if (delayed != null) ...[
                const SizedBox(width: 4),
                Text(delayed, style: const TextStyle(fontSize: 9, color: Color(0xFFDC2626))),
              ] else if (behind) ...[
                const SizedBox(width: 4),
                const Text('Behind plan', style: TextStyle(fontSize: 9, color: Color(0xFFF97316))),
              ],
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: (prog / 100).clamp(0.0, 1.0),
              minHeight: 4,
              backgroundColor: const Color(0xFFE2E8F0),
              color: toneColor(tone),
            ),
          ),
          if (expected is num && task['status']?.toString() != 'completed')
            Align(
              alignment: Alignment((expected / 50 - 1).clamp(-1.0, 1.0), 0),
              child: Container(width: 2, height: 4, color: const Color(0xFF64748B)),
            ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final String? status;

  @override
  Widget build(BuildContext context) {
    final tone = taskRowStatusTone(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: toneColor(tone).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: toneColor(tone), shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(
            timelineStatusLabel(status),
            style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: toneColor(tone)),
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  static const _items = [
    ('Actual', Color(0xFF059669)),
    ('Estimated', Color(0xFF38BDF8)),
    ('Critical path', Color(0xFFDC2626)),
    ('Baseline', Color(0xFFCBD5E1)),
    ('Late', Color(0xFFFECACA)),
    ('Completed', Color(0xFF22C55E)),
    ('In Progress', Color(0xFF3B82F6)),
    ('Not Started', Color(0xFF94A3B8)),
  ];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 6,
      children: [
        for (final item in _items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 12,
                height: 8,
                decoration: BoxDecoration(
                  color: item.$2,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 4),
              Text(item.$1, style: const TextStyle(fontSize: 10, color: AppTheme.muted)),
            ],
          ),
      ],
    );
  }
}