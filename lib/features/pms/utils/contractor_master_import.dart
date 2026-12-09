import '../../../core/network/api_helpers.dart';
import '../../../core/utils/csv_parse.dart';
import 'labour_trade_master_import.dart' show ImportRowIssue;

const contractorImportHeaders = [
  'name',
  'contact_person',
  'phone',
  'email',
  'nature_of_work',
  'type',
  'location',
  'site_names',
];

const _natureValues = {'With Material', 'Without Material', 'Labour Supplier'};
const _typeValues = {'Contractor', 'Sub-Contractor'};

const _aliases = {
  'name': ['name', 'contractor_name', 'contractor'],
  'contact_person': ['contact_person', 'contact', 'contact name', 'incharge'],
  'phone': ['phone', 'mobile', 'contact_number'],
  'email': ['email', 'e-mail'],
  'nature_of_work': ['nature_of_work', 'nature', 'nature of work'],
  'type': ['type', 'contractor_type'],
  'location': ['location', 'city'],
  'site_names': ['site_names', 'sites', 'site', 'assigned_sites'],
};

String normalizeContractorNature(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return 'Labour Supplier';
  if (_natureValues.contains(s)) return s;
  final lc = s.toLowerCase();
  if (lc.contains('labour')) return 'Labour Supplier';
  if (lc.contains('without')) return 'Without Material';
  if (lc.contains('with')) return 'With Material';
  return '';
}

String normalizeContractorType(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return 'Sub-Contractor';
  if (_typeValues.contains(s)) return s;
  if (s.toLowerCase().contains('sub')) return 'Sub-Contractor';
  return 'Contractor';
}

List<String> splitSiteTokens(String raw) {
  if (raw.trim().isEmpty) return const [];
  return raw.split(RegExp(r'[|;]')).map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
}

({List<String> ids, List<String> missing}) resolveSiteIds(
  List<String> tokens,
  List<Map<String, dynamic>> sites,
) {
  final ids = <String>[];
  final missing = <String>[];
  for (final token in tokens) {
    final lc = token.toLowerCase();
    Map<String, dynamic>? hit;
    for (final s in sites) {
      final name = labelOf(s).toLowerCase();
      final code = (s['code']?.toString() ?? '').trim().toLowerCase();
      final id = idOf(s) ?? '';
      if (name == lc || code == lc || id == token) {
        hit = s;
        break;
      }
    }
    final id = idOf(hit);
    if (id != null && id.isNotEmpty) {
      ids.add(id);
    } else {
      missing.add(token);
    }
  }
  return (ids: ids, missing: missing);
}

class ContractorImportRow {
  const ContractorImportRow({required this.rowNumber, required this.payload});

  final int rowNumber;
  final Map<String, dynamic> payload;
}

({
  List<ContractorImportRow> rows,
  List<ImportRowIssue> issues,
}) mapContractorImportRecords(
  String text, {
  List<Map<String, dynamic>> sites = const [],
}) {
  final parsed = parseCsvRecords(text);
  final index = buildHeaderIndex(parsed.headers, _aliases);
  final issues = <ImportRowIssue>[];
  final rows = <ContractorImportRow>[];

  for (final record in parsed.records) {
    final name = cellAt(record, index, 'name');
    final phone = cellAt(record, index, 'phone');
    if (name.isEmpty && phone.isEmpty) continue;

    final rowIssues = <String>[];
    if (name.isEmpty) rowIssues.add('Contractor name is required');
    final phoneDigits = phone.replaceAll(RegExp(r'\D'), '');
    if (phoneDigits.length != 10) {
      rowIssues.add('Phone is required (exactly 10 digits)');
    }
    final natureRaw = cellAt(record, index, 'nature_of_work');
    final nature = normalizeContractorNature(natureRaw);
    if (natureRaw.isNotEmpty && nature.isEmpty) {
      rowIssues.add('Unknown nature_of_work "$natureRaw"');
    }
    final type = normalizeContractorType(cellAt(record, index, 'type'));
    final siteTokens = splitSiteTokens(cellAt(record, index, 'site_names'));
    final resolved = resolveSiteIds(siteTokens, sites);
    if (resolved.missing.isNotEmpty) {
      rowIssues.add('Unknown site(s): ${resolved.missing.join(', ')}');
    }

    if (rowIssues.isNotEmpty) {
      for (final message in rowIssues) {
        issues.add(ImportRowIssue(rowNumber: record.rowNumber, message: message));
      }
      continue;
    }

    final contact = cellAt(record, index, 'contact_person');
    rows.add(
      ContractorImportRow(
        rowNumber: record.rowNumber,
        payload: {
          'name': name,
          'contact_person': contact.isEmpty ? 'Site In-charge' : contact,
          'phone': phone,
          'email': cellAt(record, index, 'email'),
          'nature_of_work': nature.isEmpty ? 'Labour Supplier' : nature,
          'type': type,
          'location': cellAt(record, index, 'location'),
          'sites': resolved.ids,
        },
      ),
    );
  }
  return (rows: rows, issues: issues);
}