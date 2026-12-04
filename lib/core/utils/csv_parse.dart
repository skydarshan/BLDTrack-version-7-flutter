List<String> parseCsvLine(String line) {
  final out = <String>[];
  var cur = '';
  var inQuotes = false;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (ch == '"') {
      if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
        cur += '"';
        i += 1;
      } else {
        inQuotes = !inQuotes;
      }
    } else if (ch == ',' && !inQuotes) {
      out.add(cur.trim());
      cur = '';
    } else {
      cur += ch;
    }
  }
  out.add(cur.trim());
  return out;
}

class CsvRecord {
  const CsvRecord({required this.rowNumber, required this.values});

  final int rowNumber;
  final List<String> values;
}

({List<String> headers, List<CsvRecord> records}) parseCsvRecords(String text) {
  final lines = text.split(RegExp(r'\r?\n')).where((l) => l.trim().isNotEmpty).toList();
  if (lines.isEmpty) return (headers: <String>[], records: <CsvRecord>[]);
  final headers = parseCsvLine(lines.first).map((h) => h.trim().toLowerCase()).toList();
  final records = <CsvRecord>[];
  for (var i = 1; i < lines.length; i++) {
    records.add(CsvRecord(rowNumber: i + 1, values: parseCsvLine(lines[i])));
  }
  return (headers: headers, records: records);
}

String _normalizeHeader(String h) => h.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '_');

Map<String, int> buildHeaderIndex(
  List<String> headers,
  Map<String, List<String>> aliasesByKey,
) {
  final index = <String, int>{};
  for (var i = 0; i < headers.length; i++) {
    final raw = _normalizeHeader(headers[i]);
    var key = raw;
    for (final entry in aliasesByKey.entries) {
      final canonical = entry.key;
      final aliases = entry.value;
      if (aliases.any((a) => _normalizeHeader(a) == raw)) {
        key = canonical;
        break;
      }
    }
    index.putIfAbsent(key, () => i);
  }
  return index;
}

String cellAt(CsvRecord record, Map<String, int> index, String field) {
  final i = index[field];
  if (i == null || i < 0 || i >= record.values.length) return '';
  return record.values[i].trim();
}