import '../../../core/network/api_helpers.dart';
import '../../../core/utils/csv_parse.dart';
import 'labour_attendance_utils.dart';
import 'labour_trade_master_import.dart' show ImportRowIssue;

const labourAttendanceImportHeaders = [
  'contractor_code',
  'contractor_name',
  'trade',
  'category',
  'headcount',
  'project_name',
  'remarks',
];

const _aliases = {
  'contractor_code': ['contractor_code', 'contractor code', 'code'],
  'contractor_name': ['contractor_name', 'contractor name', 'contractor', 'vendor', 'vendor name'],
  'trade': ['trade', 'labour trade', 'work type', 'worktype'],
  'category': ['category', 'skill', 'skill band', 'skill_band', 'labour category'],
  'headcount': ['headcount', 'count', 'qty', 'quantity', 'nos', 'no', 'number'],
  'project_name': ['project_name', 'project name', 'project'],
  'project_code': ['project_code', 'project code'],
  'remarks': ['remarks', 'remark', 'notes', 'note'],
};

String normalizeLabourCategoryImport(String raw) {
  final s = raw.trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
  if (s.isEmpty) return 'unskilled';
  if (s == 'semi' || s == 'semi_skilled' || s == 'semiskilled') return 'semi_skilled';
  if (s == 'skilled') return 'skilled';
  if (s == 'unskilled') return 'unskilled';
  if (s == 'supervisor') return 'supervisor';
  if (['skilled', 'semi_skilled', 'unskilled', 'supervisor'].contains(s)) return s;
  return '';
}

Map<String, dynamic>? _matchContractor(
  List<Map<String, dynamic>> contractors,
  String code,
  String name,
) {
  final codeLc = code.trim().toLowerCase();
  final nameLc = name.trim().toLowerCase();
  if (codeLc.isNotEmpty) {
    for (final c in contractors) {
      if ((c['code']?.toString() ?? '').trim().toLowerCase() == codeLc) return c;
    }
  }
  if (nameLc.isNotEmpty) {
    for (final c in contractors) {
      if (labelOf(c).trim().toLowerCase() == nameLc) return c;
    }
  }
  return null;
}

Map<String, dynamic>? _matchProject(
  List<Map<String, dynamic>> projects,
  String name,
  String code,
) {
  final nameLc = name.trim().toLowerCase();
  final codeLc = code.trim().toLowerCase();
  if (codeLc.isNotEmpty) {
    for (final p in projects) {
      final pc = (p['code'] ?? p['project_code'] ?? '').toString().trim().toLowerCase();
      if (pc == codeLc) return p;
    }
  }
  if (nameLc.isNotEmpty) {
    for (final p in projects) {
      final pn = (p['project_name'] ?? p['name'] ?? '').toString().trim().toLowerCase();
      if (pn == nameLc) return p;
    }
  }
  return null;
}

Map<String, int> _buildAttendanceHeaderIndex(List<String> headers) {
  final index = <String, int>{};
  for (var i = 0; i < headers.length; i++) {
    final h = headers[i].trim().toLowerCase().replaceAll(RegExp(r'\s+'), '_');
    var key = h;
    for (final entry in _aliases.entries) {
      if (entry.value.any((a) => a.replaceAll(' ', '_') == h || a == headers[i].trim().toLowerCase())) {
        key = entry.key;
        break;
      }
    }
    index.putIfAbsent(key, () => i);
  }
  return index;
}

String _cell(CsvRecord record, Map<String, int> index, String field) {
  final i = index[field];
  if (i == null || i >= record.values.length) return '';
  return record.values[i].trim();
}

({
  List<Map<String, dynamic>> lines,
  List<ImportRowIssue> issues,
}) mapAttendanceImportRecords(
  String text, {
  List<Map<String, dynamic>> contractors = const [],
  List<Map<String, dynamic>> projects = const [],
}) {
  final parsed = parseCsvRecords(text);
  final index = _buildAttendanceHeaderIndex(parsed.headers);
  final issues = <ImportRowIssue>[];
  final lines = <Map<String, dynamic>>[];

  for (final record in parsed.records) {
    final contractorCode = _cell(record, index, 'contractor_code');
    final contractorName = _cell(record, index, 'contractor_name');
    final trade = _cell(record, index, 'trade');
    final categoryRaw = _cell(record, index, 'category');
    final headcountRaw = _cell(record, index, 'headcount');
    final projectName = _cell(record, index, 'project_name');
    final projectCode = _cell(record, index, 'project_code');
    final remarks = _cell(record, index, 'remarks');

    if (contractorCode.isEmpty &&
        contractorName.isEmpty &&
        trade.isEmpty &&
        headcountRaw.isEmpty) {
      continue;
    }

    final headcount = num.tryParse(headcountRaw);
    final category = normalizeLabourCategoryImport(categoryRaw);
    final matchedContractor = _matchContractor(contractors, contractorCode, contractorName);
    final matchedProject = _matchProject(projects, projectName, projectCode);

    final rowIssues = <String>[];
    if (headcount == null || headcount < 0) rowIssues.add('Headcount must be a number ≥ 0');
    if (categoryRaw.isNotEmpty && category.isEmpty) {
      rowIssues.add('Unknown category "$categoryRaw"');
    }
    final hasIdentity = matchedContractor != null || contractorName.isNotEmpty || trade.isNotEmpty;
    if (!hasIdentity) rowIssues.add('Need contractor (code/name) or trade');
    if (contractorCode.isNotEmpty && matchedContractor == null && contractorName.isEmpty) {
      rowIssues.add('No contractor found for code "$contractorCode"');
    }
    if (projectName.isNotEmpty && matchedProject == null) {
      rowIssues.add('No project matched "$projectName" on this site');
    }

    if (rowIssues.isNotEmpty) {
      for (final message in rowIssues) {
        issues.add(ImportRowIssue(rowNumber: record.rowNumber, message: message));
      }
      continue;
    }

    final line = <String, dynamic>{
      'project': idOf(matchedProject) ?? '',
      'project_label': matchedProject != null ? labelOf(matchedProject) : '',
      'contractor': idOf(matchedContractor) ?? '',
      'contractor_name': matchedContractor != null
          ? labelOf(matchedContractor)
          : contractorName,
      'trade': trade,
      'category': category.isEmpty ? 'unskilled' : category,
      'headcount': '${headcount ?? ''}',
      'task': '',
      'structure_node': '',
      'remarks': remarks,
    };
    if ((line['contractor'] as String).isEmpty &&
        (line['contractor_name'] as String).isEmpty &&
        (line['trade'] as String).isEmpty) {
      issues.add(ImportRowIssue(rowNumber: record.rowNumber, message: 'Line could not be built'));
      continue;
    }
    lines.add(line);
  }
  return (lines: lines, issues: issues);
}

String? validateImportLinesForApi(List<Map<String, dynamic>> lines) {
  final payload = sheetLinesToPayload(lines);
  if (payload.isEmpty) return 'No valid lines to import';
  return null;
}