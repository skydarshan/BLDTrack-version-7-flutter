/// Small models often emit tables whose separator row has the wrong number
/// of columns, or start a table without a blank line; either makes the
/// markdown renderer show raw pipes. This normalises every table to its
/// header's column count.
String repairMarkdownTables(String text) {
  if (!text.contains('|')) return text;
  final lines = text.split('\n');
  final out = <String>[];
  int? columns;

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (columns != null) {
      if (line.trim().isNotEmpty && line.contains('|')) {
        out.add(_row(_fit(_cells(line), columns)));
        continue;
      }
      columns = null;
    }
    final next = i + 1 < lines.length ? lines[i + 1] : null;
    if (line.contains('|') && next != null && _separator.hasMatch(next)) {
      final header = _cells(line);
      columns = header.length;
      if (out.isNotEmpty && out.last.trim().isNotEmpty) out.add('');
      out
        ..add(_row(header))
        ..add(_row(List.filled(columns, '---')));
      i++;
      continue;
    }
    out.add(line);
  }
  return out.join('\n');
}

final _separator = RegExp(r'^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?\s*$');

List<String> _cells(String line) {
  var t = line.trim();
  if (t.startsWith('|')) t = t.substring(1);
  if (t.endsWith('|')) t = t.substring(0, t.length - 1);
  return t.split('|').map((c) => c.trim()).toList();
}

List<String> _fit(List<String> cells, int columns) {
  if (cells.length == columns) return cells;
  if (cells.length < columns) return [...cells, ...List.filled(columns - cells.length, '')];
  final extra = cells.sublist(columns - 1).where((c) => c.isNotEmpty).join(' ');
  return [...cells.take(columns - 1), extra];
}

String _row(List<String> cells) => '| ${cells.join(' | ')} |';
