import '../../../core/network/api_helpers.dart';
import '../services/pms_services.dart';

/// Same copy as web `slipText` on PortfolioPage.
String portfolioSlipText(dynamic slipDays) {
  final days = slipDays is num
      ? slipDays.toInt()
      : int.tryParse('$slipDays');
  if (days == null) return '—';
  if (days > 0) return '$days day(s) late';
  if (days < 0) return '${days.abs()} day(s) ahead';
  return 'on plan';
}

/// Mirrors backend `slipDaysForProject`.
int portfolioSlipDaysFromProject(Map<String, dynamic> project) {
  if (project['status']?.toString() == 'completed') return 0;
  if (project.containsKey('slip_days')) {
    final v = project['slip_days'];
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 0;
  }
  final raw = project['timeline'] is Map
      ? project['timeline']['end_date']
      : project['planned_end'];
  if (raw == null || '$raw'.trim().isEmpty) return 0;
  final end = DateTime.tryParse('$raw');
  if (end == null) return 0;
  final today = DateTime.now();
  final start = DateTime(today.year, today.month, today.day);
  final endDay = DateTime(end.year, end.month, end.day);
  return endDay.difference(start).inDays;
}

List<Map<String, dynamic>> parsePortfolioSites(Map<String, dynamic>? data) {
  final raw = data?['sites'];
  if (raw is! List) return const [];
  return raw
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();
}

List<Map<String, dynamic>> parsePortfolioProjects(Map<String, dynamic>? data) {
  final raw = data?['projects'];
  if (raw is! List) return const [];
  return raw
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();
}

Map<String, dynamic> parsePortfolioTotals(Map<String, dynamic>? data) {
  final raw = data?['totals'];
  if (raw is Map) return Map<String, dynamic>.from(raw);
  return const {};
}

String portfolioSiteName(Map<String, dynamic> row) =>
    row['site_name']?.toString().trim().isNotEmpty == true
        ? row['site_name'].toString()
        : '—';

String portfolioProjectSiteName(Map<String, dynamic> project) {
  final site = project['site'];
  if (site is Map) {
    final name = site['site_name']?.toString();
    if (name != null && name.trim().isNotEmpty) return name;
  }
  return labelOf(site, fallback: '—');
}

/// Client-side portfolio when `/dashboard/portfolio` is unavailable.
Future<Map<String, dynamic>> buildPortfolioFallback(PmsServices pms) async {
  final allItems = <Map<String, dynamic>>[];
  var page = 1;
  while (true) {
    final res = await pms.projects.list({
      'page': page,
      'limit': 100,
      'sortBy': 'project_name',
      'sortOrder': 'asc',
    });
    allItems.addAll(res.items);
    final totalPages = (res.pagination?['totalPages'] as num?)?.toInt() ?? 1;
    if (page >= totalPages || res.items.isEmpty) break;
    page += 1;
  }

  final projectRows = <Map<String, dynamic>>[];
  final siteBuckets = <String, Map<String, dynamic>>{};

  for (final raw in allItems) {
    final p = Map<String, dynamic>.from(raw);
    final site = p['site'];
    final siteId = site is Map ? idOf(site) : idOf(site);
    final sid = siteId ?? 'none';
    final siteName = site is Map
        ? (site['site_name']?.toString() ?? '—')
        : labelOf(site, fallback: '—');

    final progress = p['progress'] is num
        ? (p['progress'] as num).toInt()
        : int.tryParse('${p['progress']}') ?? 0;
    final plannedEnd = p['timeline'] is Map
        ? p['timeline']['end_date']
        : null;
    final slipDays = portfolioSlipDaysFromProject(p);

    projectRows.add({
      '_id': idOf(p),
      'project_name': p['project_name'],
      'code': p['code'],
      'progress': progress,
      'site': site is Map ? site : p['site'],
      'planned_end': plannedEnd,
      'estimated_end': plannedEnd,
      'slip_days': slipDays,
      'delayed_tasks': 0,
      'open_snags': 0,
      'open_constraints': 0,
    });

    siteBuckets.putIfAbsent(
      sid,
      () => {
        '_id': sid == 'none' ? null : sid,
        'site_name': siteName,
        'projects': 0,
        'progressSum': 0,
        'delayed_tasks': 0,
        'open_snags': 0,
        'open_constraints': 0,
        'late_projects': 0,
        'dpr_today': 0,
        'labour_today': 0,
      },
    );
    final bucket = siteBuckets[sid]!;
    bucket['projects'] = (bucket['projects'] as int) + 1;
    bucket['progressSum'] = (bucket['progressSum'] as int) + progress;
    if (slipDays > 0) {
      bucket['late_projects'] = (bucket['late_projects'] as int) + 1;
    }
  }

  final sites = siteBuckets.values.map((s) {
    final count = s['projects'] as int;
    final sum = s['progressSum'] as int;
    return {
      '_id': s['_id'],
      'site_name': s['site_name'],
      'projects': count,
      'avg_progress': count > 0 ? (sum / count).round() : 0,
      'delayed_tasks': s['delayed_tasks'],
      'open_snags': s['open_snags'],
      'open_constraints': s['open_constraints'],
      'dpr_today': s['dpr_today'],
      'labour_today': s['labour_today'],
      'late_projects': s['late_projects'],
    };
  }).toList()
    ..sort((a, b) => portfolioSiteName(a).compareTo(portfolioSiteName(b)));

  return {
    'totals': {
      'sites': sites.length,
      'projects': projectRows.length,
      'delayed_tasks': 0,
      'open_snags': 0,
      'open_constraints': 0,
      'dpr_today': 0,
      'labour_today': 0,
    },
    'sites': sites,
    'projects': projectRows,
  };
}