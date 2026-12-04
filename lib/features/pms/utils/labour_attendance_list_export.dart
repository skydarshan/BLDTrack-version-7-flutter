import 'package:share_plus/share_plus.dart';

import '../utils/dpr_format.dart';
import 'labour_attendance_utils.dart';

String _csvEscape(Object? value) {
  final s = '${value ?? ''}';
  if (RegExp(r'[",\n\r]').hasMatch(s)) return '"${s.replaceAll('"', '""')}"';
  return s;
}

int sheetListHeadcount(Map<String, dynamic> row) {
  final lines = row['lines'];
  if (lines is List) {
    var total = 0;
    for (final line in lines) {
      if (line is! Map) continue;
      final n = num.tryParse('${line['headcount'] ?? ''}');
      if (n != null && n >= 0) total += n.round();
    }
    return total;
  }
  final direct = row['headcount_total'] ?? row['total_headcount'];
  if (direct is num) return direct.round();
  return int.tryParse('$direct') ?? 0;
}

int sheetListLineCount(Map<String, dynamic> row) {
  final lines = row['lines'];
  if (lines is List) return lines.length;
  if (row['line_count'] != null) return int.tryParse('${row['line_count']}') ?? 0;
  return 0;
}

String buildAttendanceListCsv(List<Map<String, dynamic>> rows) {
  const header = ['date', 'site_code', 'site_name', 'status', 'line_count', 'total_headcount'];
  final lines = <String>[header.join(',')];
  for (final row in rows) {
    final site = row['site'];
    final siteCode = site is Map ? site['code']?.toString() ?? '' : '';
    final siteName = site is Map ? (site['site_name'] ?? site['name'] ?? '').toString() : '';
    final status = attendanceStatusLabel(row['status']?.toString());
    lines.add([
      _csvEscape(formatDprDate(row['attendance_date'])),
      _csvEscape(siteCode),
      _csvEscape(siteName),
      _csvEscape(status),
      _csvEscape(sheetListLineCount(row)),
      _csvEscape(sheetListHeadcount(row)),
    ].join(','));
  }
  return lines.join('\n');
}

Future<void> shareAttendanceListCsv(List<Map<String, dynamic>> rows, {String filename = 'labour-attendance-export.csv'}) async {
  final csv = buildAttendanceListCsv(rows);
  await Share.share(csv, subject: filename);
}