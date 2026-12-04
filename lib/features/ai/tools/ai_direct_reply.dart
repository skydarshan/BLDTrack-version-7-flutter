import 'ai_compact.dart';
import 'ai_intent.dart';

/// Builds chat replies in Dart so common data questions do not wait on the
/// on-device model (which can take minutes on mid-range phones).
abstract final class AiDirectReply {
  static String? fromPrefetch(
    AiIntent intent,
    List<(String, Map<String, dynamic>)> lookups,
  ) {
    if (intent.area != AiIntent.personalPending) return null;
    Map<String, dynamic>? overview;
    Map<String, dynamic>? approvals;
    for (final (label, data) in lookups) {
      if (label.startsWith('get_my_overview')) overview = data;
      if (label.startsWith('list_pending_approvals')) approvals = data;
    }
    if (overview == null && approvals == null) return null;
    return _personalPending(overview ?? const {}, approvals ?? const {});
  }

  static String _personalPending(
    Map<String, dynamic> overview,
    Map<String, dynamic> approvals,
  ) {
    final buf = StringBuffer();
    final name = overview['name']?.toString().trim();
    final today = overview['today']?.toString();
    if (name != null && name.isNotEmpty) {
      buf.writeln(
        'Hi **$name** — here is what needs your attention'
        '${today == null ? '' : ' ($today)'}:',
      );
    } else {
      buf.writeln('Here is what needs your attention:');
    }
    buf.writeln();

    var waiting = 0;

    void countsLine(String label, Map<String, dynamic>? counts) {
      if (counts == null || counts.isEmpty) return;
      final total = _sumCounts(counts);
      if (total <= 0) return;
      waiting += total;
      buf.writeln('- **$label:** $total waiting');
    }

    final pms = overview['project_management'];
    if (pms is Map) {
      final myWork = AiCompact.counts(_map(pms['my_work']));
      final tasks = AiCompact.counts(_map(pms['tasks']));
      countsLine('PMS work items', myWork);
      if (_sumCounts(tasks) > 0) {
        countsLine('Tasks (summary)', tasks);
      }
    }

    final proc = overview['procurement'];
    if (proc is Map) {
      countsLine('Requisitions (RR)', AiCompact.counts(_map(proc['requisitions_awaiting_me'])));
      countsLine('Rate comparatives (RC)', AiCompact.counts(_map(proc['rate_comparatives_awaiting_me'])));
    }

    final unread = overview['unread_notifications'];
    if (unread is num && unread > 0) {
      buf.writeln('- **Unread notifications:** ${unread.toInt()}');
    }

    final sections = <(String, String)>[
      ('Task completions', 'task_completions'),
      ('Daily progress reports (DPR)', 'daily_reports'),
      ('Requisitions (RR)', 'requisitions'),
      ('Rate comparatives (RC)', 'rate_comparatives'),
    ];

    for (final (title, key) in sections) {
      final block = approvals[key];
      if (block is! Map) continue;
      final map = Map<String, dynamic>.from(block);
      if (map['error'] != null) {
        buf.writeln('\n**$title** — could not load (${map['error']}).');
        continue;
      }
      final count = _sectionCount(map);
      if (count <= 0) continue;
      waiting += count;
      buf.writeln('\n**$title** ($count)');
      final items = map['items'];
      if (items is List) {
        for (final raw in items.take(6)) {
          if (raw is! Map) continue;
          final line = _describeItem(Map<String, dynamic>.from(raw));
          if (line != null) buf.writeln('- $line');
        }
        if (count > 6) buf.writeln('- _…and ${count - 6} more_');
      }
    }

    if (approvals['info'] != null && waiting == 0) {
      buf.writeln('${approvals['info']}');
    } else if (waiting == 0) {
      buf.writeln('Nothing is waiting for your approval right now.');
    }

    buf.writeln('\nUse **Approvals** in the app to review and act on items.');
    return buf.toString().trim();
  }

  static Map<String, dynamic>? _map(Object? raw) =>
      raw is Map ? Map<String, dynamic>.from(raw) : null;

  static int _sumCounts(Map<String, dynamic> counts) {
    var total = 0;
    for (final v in counts.values) {
      if (v is num) total += v.toInt();
    }
    return total;
  }

  static int _sectionCount(Map<String, dynamic> block) {
    final count = block['count'];
    if (count is num) return count.toInt();
    final items = block['items'];
    if (items is List) return items.length;
    final counts = block['counts'];
    if (counts is Map) return _sumCounts(Map<String, dynamic>.from(counts));
    return 0;
  }

  static String? _describeItem(Map<String, dynamic> row) {
    final title = AiCompact.label(row['task_name'] ??
        row['title'] ??
        row['name'] ??
        row['project_name'] ??
        row['rr_number'] ??
        row['rc_number'] ??
        row['po_number'] ??
        row['report_number']);
    final status = AiCompact.label(row['status']);
    final project = AiCompact.label(row['project'] ?? row['project_name'] ?? row['site']);
    final parts = <String>[
      if (title != null) title,
      if (status != null) '($status)',
      if (project != null) '· $project',
    ];
    return parts.isEmpty ? null : parts.join(' ');
  }
}