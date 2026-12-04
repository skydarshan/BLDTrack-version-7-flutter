import '../../../core/network/api_helpers.dart';

const dprLabourCategoryLabels = {
  'skilled': 'Skilled',
  'semi_skilled': 'Semi-skilled',
  'unskilled': 'Unskilled',
};

String dprLabourCategoryLabel(String? category) =>
    dprLabourCategoryLabels[category] ?? dprLabourCategoryLabels['unskilled']!;

String dprLabourContractorLabel(Map<String, dynamic> row) {
  final fromMaster = row['contractor'] is Map
      ? labelOf(row['contractor'], fallback: '')
      : '';
  if (fromMaster.isNotEmpty) return fromMaster;
  final name = row['contractor_name']?.toString().trim() ?? '';
  return name.isEmpty ? '—' : name;
}

String dprLabourTaskLabel(Map<String, dynamic> row) {
  if (row['task'] is Map) {
    final title = (row['task'] as Map)['title']?.toString().trim() ?? '';
    if (title.isNotEmpty) return title;
  }
  return '—';
}

String dprLabourStructureLabel(Map<String, dynamic> row) {
  if (row['structure_node'] is! Map) return '—';
  final node = Map<String, dynamic>.from(row['structure_node'] as Map);
  final code = node['code']?.toString().trim() ?? '';
  final name = node['name']?.toString().trim() ?? '';
  final joined = [code, name].where((p) => p.isNotEmpty).join(' · ');
  return joined.isEmpty ? '—' : joined;
}

String dprLabourLineSummary(Map<String, dynamic> row) {
  final trade = row['trade']?.toString().trim();
  final parts = <String>[
    if (trade != null && trade.isNotEmpty) trade else 'Trade',
    dprLabourContractorLabel(row),
    '${row['headcount'] ?? '—'} · ${dprLabourCategoryLabel(row['category']?.toString())}',
  ];
  return parts.join(' · ');
}

int dprLabourHeadcountTotal(List<Map<String, dynamic>> rows) {
  return rows.fold<int>(0, (sum, r) {
    final n = r['headcount'];
    if (n is num) return sum + n.toInt();
    return sum + (int.tryParse('$n') ?? 0);
  });
}

bool dprLabourRowMissingHeadcount(Map<String, dynamic> row) {
  final trade = row['trade']?.toString().trim() ?? '';
  final contractorName = row['contractor_name']?.toString().trim() ?? '';
  final remarks = row['remarks']?.toString().trim() ?? '';
  final hasContractor = idOf(row['contractor'])?.isNotEmpty == true;
  final hasTask = idOf(row['task'])?.isNotEmpty == true;
  final hasNode = idOf(row['structure_node'])?.isNotEmpty == true;
  final hasContent = trade.isNotEmpty ||
      contractorName.isNotEmpty ||
      remarks.isNotEmpty ||
      hasContractor ||
      hasTask ||
      hasNode;
  if (!hasContent) return false;
  final headcount = row['headcount'];
  if (headcount == null) return true;
  if (headcount is num) return headcount <= 0;
  final parsed = int.tryParse(headcount.toString());
  return parsed == null || parsed <= 0;
}

String? dprLabourHeadcountError(List<Map<String, dynamic>> labour) {
  final n = labour.where(dprLabourRowMissingHeadcount).length;
  if (n == 0) return null;
  return n == 1
      ? 'Labour headcount is required (1 row)'
      : 'Labour headcount is required ($n rows)';
}

num? _parseHeadcount(dynamic value) {
  if (value == null || value.toString().trim().isEmpty) return null;
  if (value is num) return value;
  return num.tryParse(value.toString());
}

/// Match web `prepareDprFormForApi` labour rows.
List<Map<String, dynamic>> normalizeLabourForApi(List<Map<String, dynamic>> labour) {
  final out = <Map<String, dynamic>>[];
  for (final row in labour) {
    final headcount = _parseHeadcount(row['headcount']);
    if (headcount == null) continue;
    final contractor = idOf(row['contractor']);
    final item = <String, dynamic>{
      'trade': row['trade']?.toString().trim() ?? '',
      'category': row['category']?.toString() ?? 'unskilled',
      'headcount': headcount,
      'remarks': row['remarks']?.toString().trim() ?? '',
    };
    if (contractor != null && contractor.isNotEmpty) {
      item['contractor'] = contractor;
    } else {
      final name = row['contractor_name']?.toString().trim() ?? '';
      if (name.isNotEmpty) item['contractor_name'] = name;
    }
    final task = idOf(row['task']);
    if (task != null && task.isNotEmpty) item['task'] = task;
    final node = idOf(row['structure_node']);
    if (node != null && node.isNotEmpty) item['structure_node'] = node;
    out.add(item);
  }
  return out;
}