import 'dart:async';

import 'package:flutter_edge_ai/flutter_edge_ai.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../app/app_services.dart';
import '../../auth/models/user_model.dart';
import '../../org/org_session.dart';
import 'ai_compact.dart';
import 'ai_data_areas.dart';
import 'ai_intent.dart';

typedef _ToolRun = Future<Map<String, dynamic>> Function(Map<String, dynamic> args);

class _AiTool {
  const _AiTool(this.tool, this.run, {this.module, this.submodule});

  final Tool tool;
  final _ToolRun run;
  final String? module;
  final String? submodule;
}

/// Read-only tools the on-device model may call. Every tool goes through the
/// existing API services with the signed-in user's token, so the backend's
/// own permission checks still apply; areas for modules the user can't open
/// are not offered at all.
class AiToolbox {
  AiToolbox({
    required AppServices services,
    required this._org,
    required this._user,
  })  : _api = services,
        _areas = aiDataAreas(services);

  final AppServices _api;
  final OrgSession _org;
  final UserModel? _user;
  final List<AiDataArea> _areas;

  static const _timeout = Duration(seconds: 25);
  static const _pageSize = 100;
  static const _maxScanPages = 10;
  static const _noParams = {'type': 'object', 'properties': <String, dynamic>{}};

  bool _allowed(String? module, String? submodule) =>
      module == null || _org.canUseSubmodule(module, submodule!);

  late final List<AiDataArea> _openAreas = [
    for (final a in _areas)
      if (_allowed(a.module, a.submodule)) a,
  ];

  String get _areaGuide => [for (final a in _openAreas) '${a.key}: ${a.about}'].join('; ');

  late final List<_AiTool> _all = [
    _AiTool(
      const Tool(
        name: 'get_my_overview',
        description: 'Summary of the signed-in user: name, role, workspace and '
            'headline counts (pending work, approvals, overdue tasks, unread '
            'notifications). Use for "what is pending for me", "my summary".',
        parameters: _noParams,
      ),
      _overview,
    ),
    _AiTool(
      Tool(
        name: 'search_app_data',
        description: 'Search, count and group ANY data in the app. Returns the '
            'exact total, status counts where available, and sample records. '
            'Use group_by for "how many per role/status/site/project/vendor". '
            'Areas: $_areaGuide.',
        parameters: {
          'type': 'object',
          'properties': {
            'area': {
              'type': 'string',
              'enum': [for (final a in _openAreas) a.key],
            },
            'search': {'type': 'string', 'description': 'Name, number or text to match'},
            'status': {'type': 'string'},
            'project': {
              'type': 'string',
              'description': 'Project or site name to filter by',
            },
            'group_by': {
              'type': 'string',
              'description': 'Field to count by, e.g. status, role, site, project, vendor, category, priority',
            },
          },
          'required': ['area'],
        },
      ),
      _searchData,
    ),
    _AiTool(
      Tool(
        name: 'get_record_details',
        description: 'Full details of ONE record found by name or number '
            '(a user, project, vendor, item, PO, requisition, site, etc.).',
        parameters: {
          'type': 'object',
          'properties': {
            'area': {
              'type': 'string',
              'enum': [for (final a in _openAreas) a.key],
            },
            'name': {'type': 'string', 'description': 'Name, number or code of the record'},
          },
          'required': ['area', 'name'],
        },
      ),
      _recordDetails,
    ),
    _AiTool(
      const Tool(
        name: 'get_project_team',
        description: 'Everyone working on a project: project manager, lead, '
            'coordinator, task coordinators and assigned members (with task '
            'counts), plus users and site staff assigned to the project site. '
            'Use for "users/people/members/team in a project".',
        parameters: {
          'type': 'object',
          'properties': {
            'project_name': {'type': 'string'},
          },
          'required': ['project_name'],
        },
      ),
      _projectTeam,
      module: 'project_management',
      submodule: 'projects',
    ),
    _AiTool(
      const Tool(
        name: 'get_project_progress',
        description: 'Progress, task counts and dates for one project found by name.',
        parameters: {
          'type': 'object',
          'properties': {
            'project_name': {'type': 'string'},
          },
          'required': ['project_name'],
        },
      ),
      _projectProgress,
      module: 'project_management',
      submodule: 'projects',
    ),
    _AiTool(
      const Tool(
        name: 'list_tasks',
        description: 'Tasks with status counts. mine=true for tasks assigned '
            'to the user. status "overdue" returns tasks past their due date.',
        parameters: {
          'type': 'object',
          'properties': {
            'status': {
              'type': 'string',
              'enum': [
                'not_started',
                'in_progress',
                'pending_approval',
                'on_hold',
                'completed',
                'overdue',
              ],
            },
            'mine': {'type': 'boolean'},
            'search': {'type': 'string'},
          },
        },
      ),
      _tasks,
      module: 'project_management',
      submodule: 'tasks',
    ),
    _AiTool(
      const Tool(
        name: 'list_pending_approvals',
        description: 'Items waiting for the user\'s approval: task completions, '
            'daily progress reports (DPR), requisitions (RR) and rate '
            'comparatives (RC). area narrows it down.',
        parameters: {
          'type': 'object',
          'properties': {
            'area': {
              'type': 'string',
              'enum': ['all', 'tasks', 'dpr', 'requisitions', 'rate_comparatives'],
            },
          },
        },
      ),
      _approvals,
    ),
    _AiTool(
      const Tool(
        name: 'list_missing_daily_reports',
        description: 'Which projects have not submitted a daily progress report '
            '(DPR) for a date (YYYY-MM-DD, default today).',
        parameters: {
          'type': 'object',
          'properties': {
            'date': {'type': 'string'},
          },
        },
      ),
      _dpr,
      module: 'project_management',
      submodule: 'dpr',
    ),
  ];

  List<_AiTool> get _available => [
        for (final t in _all)
          if (_allowed(t.module, t.submodule)) t,
      ];

  List<Tool> get tools => [for (final t in _available) t.tool];

  /// Runs a tool call from the model. Never throws: failures come back as
  /// `{error: ...}` so the model can tell the user what went wrong.
  Future<Map<String, dynamic>> run(FunctionCallResponse call) async {
    _AiTool? match;
    for (final t in _available) {
      if (t.tool.name == call.name) match = t;
    }
    if (match == null) {
      return {'error': 'No tool named "${call.name}" is available to this user.'};
    }
    return _guard(() => match!.run(call.args));
  }

  /// Looks up the data an [AiIntent] needs before the model runs. Each entry
  /// is (description of the lookup, result) for the model's context.
  Future<List<(String, Map<String, dynamic>)>> prefetch(AiIntent intent, String question) async {
    if (intent.area == AiIntent.personalPending) {
      return [
        ('get_my_overview()', await _guard(() => _overview({}))),
        (
          'list_pending_approvals(area: all)',
          await _guard(() => _approvals({'area': 'all'})),
        ),
      ];
    }
    if (intent.team) {
      if (!_allowed('project_management', 'projects')) return const [];
      List<Map<String, dynamic>> rows;
      try {
        rows = await _scan(_api.pms.projects.list, maxPages: 3);
      } catch (_) {
        rows = const [];
      }
      final q = question.toLowerCase();
      final named = [
        for (final p in rows)
          if (AiCompact.label(p['project_name']) case final name? when q.contains(name.toLowerCase())) name,
      ];
      final targets = named.isNotEmpty
          ? named.take(3).toList()
          : rows.length <= 4
              ? [for (final p in rows) ?AiCompact.label(p['project_name'])]
              : const <String>[];
      if (targets.isEmpty) {
        return [
          ('search_app_data(area: projects)', await _guard(() => _searchData({'area': 'projects'}))),
          ('search_app_data(area: users)', await _guard(() => _searchData({'area': 'users'}))),
        ];
      }
      return [
        for (final name in targets)
          ('get_project_team(project_name: $name)', await _guard(() => _projectTeam({'project_name': name}))),
      ];
    }
    if (_area(intent.area) == null) return const [];
    final args = {'area': intent.area, 'group_by': ?intent.groupBy};
    final label = 'search_app_data(${args.entries.map((e) => '${e.key}: ${e.value}').join(', ')})';
    return [(label, await _guard(() => _searchData(args)))];
  }

  Future<Map<String, dynamic>> _guard(Future<Map<String, dynamic>> Function() load) async {
    try {
      return await load().timeout(const Duration(seconds: 60));
    } on ApiException catch (e) {
      return {'error': _apiError(e)};
    } on TimeoutException {
      return {'error': 'The server took too long to respond.'};
    } catch (_) {
      return {'error': 'Could not load this data right now.'};
    }
  }

  // ---------------------------------------------------------------------------

  AiDataArea? _area(Object? key) {
    final wanted = _str(key)?.toLowerCase().replaceAll(' ', '_');
    if (wanted == null) return null;
    for (final a in _openAreas) {
      if (a.key == wanted) return a;
    }
    for (final a in _openAreas) {
      if (a.key.startsWith(wanted) || wanted.startsWith(a.key)) return a;
    }
    return null;
  }

  Map<String, dynamic> _unknownArea(Object? key) => {
        'error': 'Unknown area "${key ?? ''}".',
        'valid_areas': [for (final a in _openAreas) a.key],
      };

  Future<Map<String, dynamic>> _searchData(Map<String, dynamic> args) async {
    final area = _area(args['area']);
    if (area == null) return _unknownArea(args['area']);

    final filter = <String, dynamic>{
      'search': _str(args['search']),
      'status': _str(args['status']),
    };
    final out = <String, dynamic>{'area': area.key};

    final scopeName = _str(args['project']);
    if (scopeName != null) {
      final scope = await _resolveScope(scopeName);
      if (scope == null) return {'error': 'No project or site found named "$scopeName".'};
      if (area.projectParam != null && scope.projectId != null) {
        filter[area.projectParam!] = scope.projectId;
      } else if (area.siteParam != null && scope.siteId != null) {
        filter[area.siteParam!] = scope.siteId;
      } else {
        return {'error': '${area.key} cannot be filtered by project or site.'};
      }
      out['filtered_to'] = scope.label;
    }

    final groupBy = _str(args['group_by']);
    final first = await area
        .fetch({...filter, 'page': 1, 'limit': groupBy == null ? 8 : _pageSize})
        .timeout(_timeout);
    final total = AiCompact.total(first.pagination) ?? first.items.length;
    out['total'] = total;

    if (area.counts != null && groupBy == null) {
      try {
        final counts = AiCompact.counts(await area.counts!(filter).timeout(_timeout));
        if (counts.isNotEmpty) out['status_counts'] = counts;
      } catch (_) {}
    }

    if (groupBy != null) {
      final rows = [...first.items];
      var page = 1;
      while (rows.length < total && page < _maxScanPages) {
        page += 1;
        final next = await area
            .fetch({...filter, 'page': page, 'limit': _pageSize})
            .timeout(_timeout);
        if (next.items.isEmpty) break;
        rows.addAll(next.items);
      }
      out['grouped_by'] = groupBy;
      out['groups'] = _group(rows, groupBy);
      if (rows.length < total) out['note'] = 'Grouped the latest ${rows.length} of $total records.';
    }

    final sample = first.items.take(8).map(area.summarise).toList();
    if (sample.isNotEmpty) {
      out['records'] = sample;
      if (total > sample.length) out['showing'] = '${sample.length} of $total';
    }
    return out;
  }

  Future<Map<String, dynamic>> _recordDetails(Map<String, dynamic> args) async {
    final area = _area(args['area']);
    if (area == null) return _unknownArea(args['area']);
    final name = _str(args['name']);
    if (name == null) return {'error': 'Which ${area.key} record? Give a name or number.'};
    final found = await area.fetch({'search': name, 'page': 1, 'limit': 5}).timeout(_timeout);
    if (found.items.isEmpty) return {'error': 'No ${area.key} record found matching "$name".'};
    final best = _bestMatch(found.items, name);
    return {
      'area': area.key,
      'record': AiCompact.detail(best),
      if (found.items.length > 1)
        'other_matches': [
          for (final r in found.items)
            if (!identical(r, best)) area.summarise(r),
        ].take(4).toList(),
    };
  }

  Future<Map<String, dynamic>> _projectTeam(Map<String, dynamic> args) async {
    final name = _str(args['project_name']);
    if (name == null) return {'error': 'Which project? Give a project name.'};
    final found = await _api.pms.projects.list({'page': 1, 'limit': 5, 'search': name});
    if (found.items.isEmpty) return {'error': 'No project found matching "$name".'};
    final project = _bestMatch(found.items, name);
    final projectId = idOf(project['_id'] ?? project['id']);
    final siteId = idOf(project['site']);

    final people = <String, Map<String, dynamic>>{};
    void addPerson(Object? who, String role) {
      final label = AiCompact.label(who is Map ? (who['name'] ?? who['email']) : who);
      if (label == null) return;
      final entry = people.putIfAbsent(label.toLowerCase(), () => {'name': label, 'roles': <String>{}});
      (entry['roles'] as Set<String>).add(role);
    }

    addPerson(project['project_manager'], 'project manager');
    addPerson(project['project_lead'], 'project lead');
    addPerson(project['default_coordinator'], 'default coordinator');

    final taskCounts = <String, int>{};
    var tasksScanned = 0;
    if (projectId != null) {
      final tasks = await _scan((p) => _api.pms.tasks.list({...p, 'project': projectId}));
      tasksScanned = tasks.length;
      for (final t in tasks) {
        final coordinator = t['coordinator'];
        addPerson(coordinator, 'task coordinator');
        final members = t['assignedMembers'];
        final involved = <String>{};
        if (coordinator is Map) involved.add('${coordinator['name'] ?? ''}');
        if (members is List) {
          for (final m in members) {
            addPerson(m, 'task member');
            if (m is Map) involved.add('${m['name'] ?? ''}');
          }
        }
        for (final who in involved) {
          if (who.isEmpty) continue;
          taskCounts[who.toLowerCase()] = (taskCounts[who.toLowerCase()] ?? 0) + 1;
        }
      }
    }

    final siteUsers = <Map<String, dynamic>>[];
    final siteStaff = <Map<String, dynamic>>[];
    String? siteNote;
    if (siteId != null) {
      try {
        for (final u in await _scan(_api.settings.users.list, maxPages: 5)) {
          if (!_linksSite(u['sites'], siteId)) continue;
          siteUsers.add({'name': u['name'], 'role': AiCompact.label(u['role'])}..removeWhere((_, v) => v == null));
        }
      } on ApiException {
        siteNote = 'No permission to read the user list.';
      }
      try {
        for (final st in await _scan(_api.settings.siteStaff.list, maxPages: 5)) {
          if (!_linksSite(st['sites'], siteId)) continue;
          siteStaff.add({'name': st['name'], 'role': AiCompact.label(st['role'])}..removeWhere((_, v) => v == null));
        }
      } on ApiException {
        siteNote ??= 'No permission to read site staff.';
      }
    }

    final team = [
      for (final p in people.values)
        {
          'name': p['name'],
          'roles': (p['roles'] as Set<String>).join(', '),
          'tasks': ?taskCounts[(p['name'] as String).toLowerCase()],
        },
    ];
    final unique = <String>{
      ...people.keys,
      for (final u in siteUsers) '${u['name']}'.toLowerCase(),
      for (final st in siteStaff) '${st['name']}'.toLowerCase(),
    };
    return {
      'project': AiCompact.label(project['project_name']) ?? name,
      'site': siteNameOf(project),
      'total_unique_people': unique.length,
      'project_team_count': team.length,
      'project_team': team,
      'tasks_checked': tasksScanned,
      'site_users_count': siteUsers.length,
      if (siteUsers.isNotEmpty) 'site_users': siteUsers.take(25).toList(),
      'site_staff_count': siteStaff.length,
      if (siteStaff.isNotEmpty) 'site_staff': siteStaff.take(25).toList(),
      'note': ?siteNote,
    };
  }

  Future<Map<String, dynamic>> _overview(Map<String, dynamic> _) async {
    final user = _user;
    final result = <String, dynamic>{
      'name': user?.name,
      'role': user?.displayRole,
      'workspace': _org.workspace,
      'available_workspaces': _org.accessibleWorkspaces,
      'today': _today(),
    };

    Future<void> safely(String key, Future<Object?> Function() load) async {
      try {
        final value = await load().timeout(_timeout);
        if (value != null) result[key] = value;
      } catch (_) {}
    }

    await Future.wait([
      if (_org.canAccessWorkspace('project_management'))
        safely('project_management', () async {
          final raw = await _api.pms.dashboard.pmsOverview();
          return {
            'my_work': AiCompact.counts(_map(raw['my_work'])),
            'projects': AiCompact.counts(_map(raw['projects'])),
            'tasks': AiCompact.counts(_map(raw['tasks'])),
          };
        }),
      if (_org.canAccessWorkspace('procurement'))
        safely('procurement', () async {
          final rr = await _api.rr.approverInboxCounts();
          final rc = await _api.rc.approverInboxCounts();
          return {
            'requisitions_awaiting_me': AiCompact.counts(rr),
            'rate_comparatives_awaiting_me': AiCompact.counts(rc),
          };
        }),
      safely('unread_notifications', () => _api.notifications.unreadCount()),
    ]);
    return result;
  }

  Future<Map<String, dynamic>> _projectProgress(Map<String, dynamic> args) async {
    final name = _str(args['project_name']);
    if (name == null) return {'error': 'Which project? Give a project name.'};
    final found = await _api.pms.projects.list({'page': 1, 'limit': 5, 'search': name});
    if (found.items.isEmpty) {
      return {'error': 'No project found matching "$name".'};
    }
    final project = _bestMatch(found.items, name);
    final id = idOf(project['_id'] ?? project['id']) ?? '';
    Map<String, dynamic> detail = const {};
    if (id.isNotEmpty) {
      try {
        detail = await _api.pms.dashboard.pmsProject(id);
      } catch (_) {}
    }
    return {
      'project': AiCompact.record(project),
      if (detail.isNotEmpty) 'dashboard': _summariseNested(detail),
      if (found.items.length > 1)
        'other_matches': [
          for (final p in found.items)
            if (!identical(p, project)) p['project_name'] ?? p['name'],
        ],
    };
  }

  Future<Map<String, dynamic>> _tasks(Map<String, dynamic> args) async {
    final mine = args['mine'] == true || args['mine'] == 'true';
    final status = _str(args['status']);
    final overdue = status == 'overdue';
    final apiStatus = switch (status) {
      'pending_approval' => mine ? 'pending_approval' : 'completion_requested',
      'overdue' => null,
      _ => status,
    };
    final params = <String, dynamic>{
      'page': 1,
      'limit': overdue ? _pageSize : 8,
      'status': apiStatus,
      'search': _str(args['search']),
      'sortBy': 'due_date',
      'sortOrder': 'asc',
    };
    final results = await Future.wait([
      mine ? _api.pms.tasks.myTasks(params) : _api.pms.tasks.list(params),
      _api.pms.tasks.statusCounts().catchError((_) => <String, dynamic>{}),
    ]);
    final list = results[0] as PaginatedResult;
    var items = list.items;
    if (overdue) {
      final today = DateTime.now();
      items = items.where((t) {
        final due = DateTime.tryParse('${t['due_date'] ?? t['end_date'] ?? ''}');
        final s = '${t['status'] ?? ''}';
        return due != null && due.isBefore(today) && s != 'completed' && s != 'cancelled';
      }).toList();
    }
    return {
      'scope': mine ? 'assigned to me' : 'all tasks I can see',
      'status_counts': AiCompact.counts(results[1] as Map<String, dynamic>),
      if (!overdue) 'total_matching': AiCompact.total(list.pagination) ?? items.length,
      if (overdue) 'overdue_count': items.length,
      'tasks': AiCompact.records(items),
    };
  }

  Future<Map<String, dynamic>> _approvals(Map<String, dynamic> args) async {
    final area = _str(args['area']) ?? 'all';
    bool want(String a) => area == 'all' || area == a;
    final out = <String, dynamic>{};

    Future<void> section(String key, bool allowed, Future<Object> Function() load) async {
      if (!allowed) return;
      try {
        out[key] = await load().timeout(_timeout);
      } on ApiException catch (e) {
        out[key] = {'error': _apiError(e)};
      } catch (_) {}
    }

    await Future.wait([
      section('task_completions', want('tasks') && _org.canUseSubmodule('project_management', 'task_progress'), () async {
        final rows = await _api.pms.tasks.pendingApprovals({'page': 1, 'limit': 8});
        return {'count': rows.length, 'items': AiCompact.records(rows, limit: 6)};
      }),
      section('daily_reports', want('dpr') && _org.canUseSubmodule('project_management', 'dpr'), () async {
        final res = await _api.pms.dpr.pendingApprovals({'page': 1, 'limit': 8});
        return {
          'count': AiCompact.total(res.pagination) ?? res.items.length,
          'items': AiCompact.records(res.items, limit: 6),
        };
      }),
      section('requisitions', want('requisitions') && _org.canUseSubmodule('procurement', 'requisition'), () async {
        final counts = await _api.rr.approverInboxCounts();
        final res = await _api.rr.pendingFirst({'limit': 6});
        return {
          'counts': AiCompact.counts(counts),
          'items': AiCompact.records(res.items, limit: 6),
        };
      }),
      section('rate_comparatives', want('rate_comparatives') && _org.canUseSubmodule('procurement', 'rate_comparison'), () async {
        final counts = await _api.rc.approverInboxCounts();
        final res = await _api.rc.pendingFirst({'limit': 6});
        return {
          'counts': AiCompact.counts(counts),
          'items': AiCompact.records(res.items, limit: 6),
        };
      }),
    ]);
    if (out.isEmpty) {
      return {'info': 'You have no approval areas for "$area" in your access.'};
    }
    return out;
  }

  Future<Map<String, dynamic>> _dpr(Map<String, dynamic> args) async {
    final date = _str(args['date']) ?? _today();
    final missing = await _api.pms.dpr.missing(date: date);
    return {'date': date, 'missing_reports': _summariseNested(missing)};
  }

  // ---------------------------------------------------------------------------

  /// Reads up to [maxPages] pages of a list so counts cover more than page 1.
  Future<List<Map<String, dynamic>>> _scan(
    AiFetch fetch, {
    int maxPages = _maxScanPages,
  }) async {
    final rows = <Map<String, dynamic>>[];
    for (var page = 1; page <= maxPages; page++) {
      final res = await fetch({'page': page, 'limit': _pageSize}).timeout(_timeout);
      rows.addAll(res.items);
      final total = AiCompact.total(res.pagination);
      if (res.items.length < _pageSize || (total != null && rows.length >= total)) break;
    }
    return rows;
  }

  Future<({String? projectId, String? siteId, String label})?> _resolveScope(String name) async {
    if (_org.canUseSubmodule('project_management', 'projects')) {
      try {
        final found = await _api.pms.projects.list({'page': 1, 'limit': 5, 'search': name});
        if (found.items.isNotEmpty) {
          final p = _bestMatch(found.items, name);
          return (
            projectId: idOf(p['_id'] ?? p['id']),
            siteId: idOf(p['site']),
            label: 'project ${AiCompact.label(p['project_name']) ?? name}',
          );
        }
      } catch (_) {}
    }
    final sites = await _api.settings.sites.list({'page': 1, 'limit': 5, 'search': name});
    if (sites.items.isEmpty) return null;
    final s = _bestMatch(sites.items, name);
    return (
      projectId: null,
      siteId: idOf(s['_id'] ?? s['id']),
      label: 'site ${AiCompact.label(s['site_name']) ?? name}',
    );
  }

  /// Prefers an exact name match over the backend's first fuzzy hit.
  static Map<String, dynamic> _bestMatch(List<Map<String, dynamic>> rows, String name) {
    final wanted = name.trim().toLowerCase();
    for (final row in rows) {
      for (final key in const ['name', 'project_name', 'site_name', 'vendor_name', 'item_name', 'po_number', 'code', 'email', 'title']) {
        if ('${row[key] ?? ''}'.trim().toLowerCase() == wanted) return row;
      }
    }
    return rows.first;
  }

  static bool _linksSite(Object? sites, String siteId) {
    if (sites is List) return sites.any((s) => idOf(s) == siteId);
    return idOf(sites) == siteId;
  }

  static const _groupAliases = {
    'project': ['project', 'project_id', 'project_name'],
    'site': ['site', 'site_id', 'sites', 'site_name'],
    'role': ['role', 'role_id', 'roles'],
    'category': ['category', 'category_id', 'categories'],
    'coordinator': ['coordinator'],
    'member': ['assignedMembers'],
    'assignee': ['assignedMembers'],
  };

  static List<Map<String, dynamic>> _group(List<Map<String, dynamic>> rows, String field) {
    final f = field.trim().toLowerCase();
    final keys = _groupAliases[f] ?? [field, '${field}_id', '${field}s', '${field}_name'];
    final counts = <String, int>{};
    for (final row in rows) {
      List<String> values;
      if (f == 'vendor' || f == 'vendors') {
        final v = vendorNamesOf(row);
        values = v.isEmpty ? const [] : [v];
      } else {
        Object? raw;
        for (final k in keys) {
          if (row[k] != null) {
            raw = row[k];
            break;
          }
        }
        values = raw is List ? AiCompact.labels(raw) : [?AiCompact.label(raw)];
        if (values.isEmpty && f == 'site') {
          final site = siteNameOf(row);
          if (site.isNotEmpty) values = [site];
        }
      }
      if (values.isEmpty) values = const ['(none)'];
      for (final v in values) {
        counts[v] = (counts[v] ?? 0) + 1;
      }
    }
    final sorted = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return [
      for (final e in sorted.take(25)) {'value': e.key, 'count': e.value},
    ];
  }

  static String _apiError(ApiException e) {
    final code = e.statusCode;
    if (code == 401 || code == 403) return 'You do not have permission to view this data.';
    return e.message;
  }

  static String? _str(Object? value) {
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty || text == 'null' || text == 'all') return null;
    return text;
  }

  static Map<String, dynamic>? _map(Object? value) =>
      value is Map ? Map<String, dynamic>.from(value) : null;

  static String _today() {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${now.year}-${two(now.month)}-${two(now.day)}';
  }

  /// Keeps numbers and short scalars at the top level and summarises
  /// nested maps/lists, for dashboard-style payloads of unknown shape.
  static Map<String, dynamic> _summariseNested(Map<String, dynamic> raw) {
    final out = <String, dynamic>{};
    raw.forEach((key, value) {
      if (value is Map) {
        final counts = AiCompact.counts(Map<String, dynamic>.from(value));
        if (counts.isNotEmpty) {
          out[key] = counts;
        } else {
          out[key] = AiCompact.record(Map<String, dynamic>.from(value));
        }
      } else if (value is List) {
        out[key] = AiCompact.records(asMapList(value), limit: 6);
      } else {
        final compact = AiCompact.record({key: value});
        if (compact.isNotEmpty) out.addAll(compact);
      }
    });
    return out;
  }
}
