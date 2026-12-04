import '../../../core/utils/csv_parse.dart';

const labourTradeImportHeaders = ['name', 'code', 'sort_order'];

const _aliases = {
  'name': ['name', 'trade', 'trade_name', 'labour trade'],
  'code': ['code', 'trade_code'],
  'sort_order': ['sort_order', 'sort', 'order'],
};

class ImportRowIssue {
  const ImportRowIssue({required this.rowNumber, required this.message});

  final int rowNumber;
  final String message;
}

class LabourTradeImportRow {
  const LabourTradeImportRow({required this.rowNumber, required this.payload});

  final int rowNumber;
  final Map<String, dynamic> payload;
}

({
  List<LabourTradeImportRow> rows,
  List<ImportRowIssue> issues,
}) mapLabourTradeImportRecords(String text) {
  final parsed = parseCsvRecords(text);
  final index = buildHeaderIndex(parsed.headers, _aliases);
  final issues = <ImportRowIssue>[];
  final rows = <LabourTradeImportRow>[];

  for (final record in parsed.records) {
    final name = cellAt(record, index, 'name');
    final code = cellAt(record, index, 'code');
    final sortRaw = cellAt(record, index, 'sort_order');
    if (name.isEmpty && code.isEmpty) continue;
    if (name.isEmpty) {
      issues.add(ImportRowIssue(rowNumber: record.rowNumber, message: 'Trade name is required'));
      continue;
    }
    int? sortOrder;
    if (sortRaw.isNotEmpty) {
      final n = int.tryParse(sortRaw);
      if (n == null || n < 0) {
        issues.add(ImportRowIssue(rowNumber: record.rowNumber, message: 'sort_order must be a number ≥ 0'));
        continue;
      }
      sortOrder = n;
    }
    final payload = <String, dynamic>{'name': name};
    if (code.isNotEmpty) payload['code'] = code;
    if (sortOrder != null) payload['sort_order'] = sortOrder;
    rows.add(LabourTradeImportRow(rowNumber: record.rowNumber, payload: payload));
  }
  return (rows: rows, issues: issues);
}