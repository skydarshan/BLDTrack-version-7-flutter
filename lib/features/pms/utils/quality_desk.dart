// Quality desk helpers — mirrors AvidusProduct-Frontend qualityDesk.js / QualityPage.

const defaultQualityFloors = ['F1', 'F2', 'F3', 'F4', 'F5', 'F6', 'F7', 'F8'];
const defaultQualityUnits = ['01', '02', '03', '04'];

const snagSeverities = ['High', 'Medium', 'Low'];

/// Mirrors web `SNAG_STATUS_FILTERS` on `QualityPage.jsx`.
const snagStatusFilters = <({String value, String label})>[
  (value: 'all', label: 'All statuses'),
  (value: 'open', label: 'Open'),
  (value: 'fixed', label: 'Fixed (awaiting approval)'),
  (value: 'approved', label: 'Approved'),
  (value: 'closed', label: 'Closed'),
];

class QualityUnitTone {
  const QualityUnitTone({required this.color, required this.bg, required this.label});

  final int color;
  final int bg;
  final String label;
}

const qualityUnitTone = <String, QualityUnitTone>{
  'complete': QualityUnitTone(color: 0xFF15803D, bg: 0xFFF0FDF4, label: 'Complete'),
  'review': QualityUnitTone(color: 0xFF1D4ED8, bg: 0xFFEFF6FF, label: 'In review'),
  'snag': QualityUnitTone(color: 0xFFB91C1C, bg: 0xFFFEF2F2, label: 'Snag'),
  'delay': QualityUnitTone(color: 0xFFB45309, bg: 0xFFFFFBEB, label: 'Delay'),
  'not': QualityUnitTone(color: 0xFF475569, bg: 0xFFF8F9FA, label: 'Not inspected'),
};

class SeverityTone {
  const SeverityTone({required this.color, required this.bg, required this.dot});

  final int color;
  final int bg;
  final int dot;
}

SeverityTone severityTone(String? severity) {
  if (severity == 'High') {
    return const SeverityTone(color: 0xFFB91C1C, bg: 0xFFFEF2F2, dot: 0xFFDC3545);
  }
  if (severity == 'Medium') {
    return const SeverityTone(color: 0xFFC2410C, bg: 0xFFFFF7ED, dot: 0xFFFD7E14);
  }
  return const SeverityTone(color: 0xFF495057, bg: 0xFFF1F3F5, dot: 0xFF94A3B8);
}

String formatQualityDue(dynamic value) {
  if (value == null || value.toString().isEmpty) return '—';
  final raw = value.toString();
  final d = DateTime.tryParse(raw);
  if (d == null) return raw;
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${months[d.month - 1]} ${d.year}';
}

String unitFromOpenId(String? unitOpen, String floor) {
  if (unitOpen == null || unitOpen.isEmpty) return defaultQualityUnits.first;
  if (unitOpen.contains('-')) {
    final rest = unitOpen.substring(floor.length + 1);
    return rest.isNotEmpty ? rest : defaultQualityUnits.first;
  }
  return unitOpen;
}

double? qualityPinCoord(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

String qualityPinPositionLabel(Map<String, dynamic> pin) {
  final inner = pin['pin'];
  final coords = inner is Map<String, dynamic> ? inner : pin;
  final x = qualityPinCoord(coords['x']);
  final y = qualityPinCoord(coords['y']);
  if (x == null) return 'Pinned';
  final yPct = ((y ?? 0) * 100).round();
  return 'Pinned · ${(x * 100).round()}%, $yPct%';
}

String photoUrlFromEntry(dynamic entry) {
  if (entry == null) return '';
  if (entry is String) return entry;
  if (entry is Map) {
    return (entry['url'] ?? '').toString();
  }
  return '';
}

class QualityFinding {
  const QualityFinding({
    required this.finding,
    required this.why,
    required this.confidence,
    required this.ids,
  });

  final String finding;
  final String why;
  final String confidence;
  final List<String> ids;
}

QualityFinding computeQualityFinding(List<Map<String, dynamic>> snags) {
  final open = snags.where((s) => s['status']?.toString() == 'open').toList();
  final wp = open.where((s) {
    final trade = s['trade']?.toString() ?? '';
    final title = s['title']?.toString() ?? '';
    return RegExp(r'waterproof', caseSensitive: false).hasMatch(trade) ||
        RegExp(r'waterproof', caseSensitive: false).hasMatch(title);
  }).toList();

  String idOf(Map<String, dynamic> s) =>
      (s['_id'] ?? s['id'] ?? '').toString();

  if (wp.isEmpty) {
    return QualityFinding(
      finding: open.isEmpty
          ? 'No open snags on this project.'
          : '${open.length} open snag${open.length == 1 ? '' : 's'} on this project.',
      why: open.isEmpty
          ? 'Create a snag or fail a checklist item to raise one.'
          : 'None of the open items are tagged waterproofing.',
      confidence: open.isEmpty ? 'High' : 'Check',
      ids: open.map(idOf).where((e) => e.isNotEmpty).toList(),
    );
  }
  final floorsHit = <String>{
    for (final s in wp)
      if ((s['floor']?.toString() ?? '').isNotEmpty) s['floor']!.toString(),
  }.toList();
  return QualityFinding(
    finding:
        '${wp.length} of the open snags are waterproofing${floorsHit.isNotEmpty ? ', on ${floorsHit.join(' and ')}' : ''}.',
    why: 'Other open items: ${open.length - wp.length < 0 ? 0 : open.length - wp.length}.',
    confidence: 'High',
    ids: wp.map(idOf).where((e) => e.isNotEmpty).toList(),
  );
}