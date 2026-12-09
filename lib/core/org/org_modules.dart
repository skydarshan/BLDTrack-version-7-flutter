/// Mirrors backend MODULE_CATALOG and React `orgModules.js`.
const moduleCatalog = {
  'procurement': ['requisition', 'rate_comparison', 'purchase_order', 'dmr'],
  'inventory': ['inventory', 'material_issue', 'inter_site_transfer', 'scrape_disposal'],
  'project_management': [
    'projects',
    'templates',
    'tasks',
    'task_progress',
    'dpr',
    'attendance',
    'structure',
    'progress_model',
    'quality',
    'documents',
    'drawings',
  ],
};

const workspaceOrder = ['procurement', 'inventory', 'project_management'];

const workspaceLabels = {
  'procurement': 'Procurement',
  'inventory': 'Inventory',
  'project_management': 'Project Management',
};

const submoduleLabels = {
  'requisition': 'Requisition',
  'rate_comparison': 'Rate comparison',
  'purchase_order': 'Purchase order',
  'dmr': 'DMR',
  'inventory': 'Inventory',
  'material_issue': 'Material issue',
  'inter_site_transfer': 'Intersite transfer',
  'scrape_disposal': 'Scrap disposal',
  'projects': 'Projects',
  'templates': 'Templates',
  'tasks': 'Tasks',
  'task_progress': 'Task progress',
  'dpr': 'Daily progress',
  'attendance': 'Site attendance',
  'structure': 'Project Structure',
  'progress_model': 'Progress Model',
  'quality': 'Quality',
  'documents': 'Documents',
  'drawings': 'Drawings',
};

/// Suggested helper text from the project-structure guide.
const submoduleHelp = {
  'structure':
      'Buildings, floors and units of a project, used for task locations and the 3D model',
  'progress_model': '3D view of the project coloured by task progress',
};

Map<String, List<String>> get moduleCatalogMap =>
    Map<String, List<String>>.from(moduleCatalog);

Map<String, String> get workspaceLabelsMap =>
    Map<String, String>.from(workspaceLabels);

Map<String, String> get submoduleLabelsMap =>
    Map<String, String>.from(submoduleLabels);

Map<String, String> get submoduleHelpMap => Map<String, String>.from(submoduleHelp);

Map<String, dynamic> buildDefaultModules() {
  final modules = <String, dynamic>{};
  moduleCatalog.forEach((key, subs) {
    modules[key] = {
      'enabled': false,
      'submodules': {for (final sub in subs) sub: false},
    };
  });
  return modules;
}

Map<String, dynamic> normalizeOrgModules(dynamic stored) {
  final source = stored is Map ? Map<String, dynamic>.from(stored) : <String, dynamic>{};
  final normalized = buildDefaultModules();
  for (final key in normalized.keys) {
    final storedModule =
        source[key] is Map ? Map<String, dynamic>.from(source[key] as Map) : <String, dynamic>{};
    if (storedModule['enabled'] is bool) {
      (normalized[key] as Map)['enabled'] = storedModule['enabled'] == true;
    }
    final storedSubs = storedModule['submodules'] is Map
        ? Map<String, dynamic>.from(storedModule['submodules'] as Map)
        : <String, dynamic>{};
    final subs = Map<String, dynamic>.from((normalized[key] as Map)['submodules'] as Map);
    for (final sub in subs.keys) {
      if (storedSubs[sub] is bool) {
        subs[sub] = storedSubs[sub] == true;
      } else if (sub == 'dpr' && storedModule['enabled'] == true) {
        // Orgs saved before the DPR submodule existed keep it on with Project Management.
        subs[sub] = true;
      }
    }
    (normalized[key] as Map)['submodules'] = subs;
  }
  return normalized;
}

/// Enable/disable a top-level module and cascade all of its submodules.
Map<String, dynamic> enableModuleFully(
  Map<String, dynamic>? modules,
  String moduleKey,
  bool enabled,
) {
  final next = normalizeOrgModules(modules);
  final subs = moduleCatalog[moduleKey] ?? const <String>[];
  next[moduleKey] = {
    'enabled': enabled,
    'submodules': {for (final sub in subs) sub: enabled},
  };
  return next;
}

/// Toggle one submodule; parent enabled = any submodule true.
Map<String, dynamic> setSubmoduleEnabled(
  Map<String, dynamic>? modules,
  String moduleKey,
  String subKey,
  bool enabled,
) {
  final next = normalizeOrgModules(modules);
  final mod = Map<String, dynamic>.from(next[moduleKey] as Map);
  final subs = Map<String, dynamic>.from(mod['submodules'] as Map);
  subs[subKey] = enabled;
  final anySub = subs.values.any((v) => v == true);
  mod['submodules'] = subs;
  mod['enabled'] = anySub || enabled;
  next[moduleKey] = mod;
  return next;
}

bool orgHasModule(Map<String, dynamic>? organization, String moduleKey, [String? submoduleKey]) {
  final modules = normalizeOrgModules(organization?['modules']);
  final mod = modules[moduleKey];
  if (mod is! Map || mod['enabled'] != true) return false;
  if (submoduleKey == null) return true;
  final subs = mod['submodules'];
  return subs is Map && subs[submoduleKey] == true;
}

const workspacePermissionModules = {
  'procurement': [
    'requisitionrequest',
    'ratecomparative',
    'requisitionorder',
    'dmrpurchaseorder',
    'dmrentry',
    'company',
    'vendor',
    'item',
    'uom',
    'gst',
    'brand',
    'category',
    'subcategory',
    'miscellaneousconfig',
    'location',
    'activity',
    'subactivity',
  ],
  'inventory': [
    'material-issue',
    'intersite-inventory',
    'scrape-disposal',
    'item',
    'uom',
    'gst',
    'brand',
    'category',
    'subcategory',
    'miscellaneousconfig',
  ],
  'project_management': [
    'project',
    'projecttemplate',
    'task',
    'taskprogress',
    'dpr',
    'contractor',
    'projectstructure',
    'projectmodel',
    'labourtrade',
    'labourattendance',
    'qualitychecklist',
    'snag',
    'document',
    'drawing',
    'projectconstraint',
  ],
};

Map<String, List<String>> get workspacePermissionModulesMap =>
    workspacePermissionModules.map((k, v) => MapEntry(k, List<String>.from(v)));

bool permissionListCanAnyModule(
  List<Map<String, dynamic>> modulePermissions,
  String module,
) {
  for (final mp in modulePermissions) {
    if (mp['module']?.toString() != module) continue;
    final perms = mp['permissions'];
    if (perms is! Map) return false;
    return perms.values.any((v) => v == true);
  }
  return false;
}

/// Workspaces the user may use (org enabled ∩ role has any product permission).
List<String> getUserWorkspaces(
  Map<String, dynamic>? organization,
  List<Map<String, dynamic>> modulePermissions, {
  bool isSuperAdmin = false,
}) {
  final orgEnabled = getEnabledWorkspaces(organization);
  if (isSuperAdmin) return orgEnabled;
  return orgEnabled.where((workspace) {
    final keys = workspacePermissionModules[workspace] ?? const <String>[];
    return keys.any((m) => permissionListCanAnyModule(modulePermissions, m));
  }).toList();
}

String resolveActiveWorkspaceForUser(
  Map<String, dynamic>? organization,
  String? preferred,
  List<Map<String, dynamic>> modulePermissions, {
  bool isSuperAdmin = false,
}) {
  final enabled = getUserWorkspaces(
    organization,
    modulePermissions,
    isSuperAdmin: isSuperAdmin,
  );
  if (enabled.isEmpty) return 'procurement';
  if (preferred != null && enabled.contains(preferred)) return preferred;
  return enabled.first;
}

/// Merge saved org modules: keep untouched products the editor cannot change.
Map<String, dynamic> mergeOrgModulesForSave({
  required Map<String, dynamic> edited,
  required Map<String, dynamic> existing,
  required Set<String> editableModuleKeys,
  bool allowAll = false,
}) {
  final next = normalizeOrgModules(edited);
  final prev = normalizeOrgModules(existing);
  if (allowAll) return next;
  for (final key in moduleCatalog.keys) {
    if (!editableModuleKeys.contains(key)) {
      next[key] = prev[key];
    }
  }
  return next;
}

bool pathRequiresWorkspace(String path) {
  if (path == '/home' ||
      path.startsWith('/procurement') ||
      path.startsWith('/dmr')) {
    return true;
  }
  if (path.startsWith('/inventory')) return true;
  if (path.startsWith('/pms') &&
      !path.startsWith('/pms/settings') &&
      path != '/pms/settings') {
    return true;
  }
  return false;
}

String? workspaceForPath(String path) {
  if (path == '/home' || path.startsWith('/procurement') || path.startsWith('/dmr')) {
    return 'procurement';
  }
  if (path.startsWith('/inventory')) return 'inventory';
  if (path.startsWith('/pms') && !path.startsWith('/pms/settings')) {
    return 'project_management';
  }
  return null;
}

List<String> getEnabledWorkspaces(Map<String, dynamic>? organization) {
  final modules = normalizeOrgModules(organization?['modules']);
  return workspaceOrder.where((key) {
    final mod = modules[key];
    return mod is Map && mod['enabled'] == true;
  }).toList();
}

String resolveActiveWorkspace(Map<String, dynamic>? organization, String? preferred) {
  final enabled = getEnabledWorkspaces(organization);
  if (enabled.isEmpty) return 'procurement';
  if (preferred != null && enabled.contains(preferred)) return preferred;
  return enabled.first;
}

String workspaceHomePath(String workspace) {
  switch (workspace) {
    case 'project_management':
      return '/pms';
    case 'inventory':
      return '/inventory';
    default:
      return '/home';
  }
}

/// Parity with web `WORKSPACE_HUB_PATH` (`/dashboard`).
const workspaceHubPath = '/workspace';

const _workspaceHubMeta = {
  'procurement': 'Requisitions, rate comparison, purchase orders, and DMR.',
  'inventory': 'Stock, material issue, intersite transfer, and scrap.',
  'project_management':
      'Projects, tasks, templates, progress tracking, and daily reports.',
};

bool isWorkspaceHubPath(String path) {
  final normalized = path.replaceAll(RegExp(r'/+$'), '');
  return normalized == workspaceHubPath;
}

/// Where login / register should land — mirrors web `workspaceLandingPath`.
String workspaceLandingPath(
  Map<String, dynamic>? organization, {
  List<String>? accessibleKeys,
  String? preferredWorkspace,
}) {
  return postAuthLandingPath(
    organization: organization,
    preferredWorkspace: preferredWorkspace,
    accessibleWorkspaces: accessibleKeys,
  );
}

/// After auth: common hub when 2+ modules; else that module’s dashboard home.
String postAuthLandingPath({
  required Map<String, dynamic>? organization,
  String? preferredWorkspace,
  List<String>? accessibleWorkspaces,
}) {
  final enabled = getEnabledWorkspaces(organization);
  if (enabled.isEmpty) return workspaceHomePath('procurement');

  final allowed = accessibleWorkspaces != null
      ? enabled.where((k) => accessibleWorkspaces.contains(k)).toList()
      : List<String>.from(enabled);
  if (allowed.isEmpty) return workspaceHomePath('procurement');
  if (allowed.length == 1) return workspaceHomePath(allowed.first);
  return workspaceHubPath;
}

/// Submodule labels for hub module cards (web `getEnabledSubmodules`).
List<String> enabledSubmoduleLabels(
  Map<String, dynamic>? organization,
  String moduleKey,
) {
  final catalog = moduleCatalog[moduleKey] ?? const <String>[];
  final modules = normalizeOrgModules(organization?['modules']);
  final mod = modules[moduleKey];
  final subs = mod is Map ? mod['submodules'] : null;
  final subMap = subs is Map ? Map<String, dynamic>.from(subs) : <String, dynamic>{};
  final anyOn = subMap.values.any((v) => v == true);
  final keys = !anyOn
      ? catalog
      : catalog.where((k) => subMap[k] == true).toList();
  return keys.map((k) => submoduleLabels[k] ?? k).toList();
}

/// Hub cards for org-enabled products the user may access.
List<Map<String, String>> workspaceHubCards(
  Map<String, dynamic>? organization, {
  List<String>? accessibleKeys,
}) {
  final enabled = getEnabledWorkspaces(organization);
  final keys = accessibleKeys != null
      ? accessibleKeys.where((k) => enabled.contains(k)).toList()
      : List<String>.from(enabled);
  return [
    for (final key in keys)
      {
        'key': key,
        'label': workspaceLabels[key] ?? key,
        'description': _workspaceHubMeta[key] ?? '',
        'homePath': workspaceHomePath(key),
      },
  ];
}

Map<String, dynamic> buildApprovalPayload(int steps, String? step1, String? step2) {
  final n = steps.clamp(0, 2);
  final s1 = (step1 ?? '').trim();
  final s2 = (step2 ?? '').trim();
  return {
    'enabled': n > 0,
    'steps': n,
    'approvers': {
      'step1': n >= 1 && s1.isNotEmpty ? s1 : null,
      'step2': n == 2 && s2.isNotEmpty ? s2 : null,
    },
  };
}

Map<String, dynamic> emptyApprovalPayload() => {
      'enabled': false,
      'steps': 0,
      'approvers': {'step1': null, 'step2': null},
    };

/// Submodule keys the API actually returned as booleans.
///
/// A missing key means this server's catalog does not store that switch.
Set<String> serverSubmoduleKeys(dynamic stored, String moduleKey) {
  if (stored is! Map) return const {};
  final mod = stored[moduleKey];
  if (mod is! Map) return const {};
  final subs = mod['submodules'];
  if (subs is! Map) return const {};
  final keys = <String>{};
  subs.forEach((key, value) {
    if (value is bool) keys.add(key.toString());
  });
  return keys;
}

/// Submodule keys the current API catalog stores (see backend MODULE_CATALOG).
/// Older org documents may omit these keys on GET; they are still writable on save.
const serverBackedSubmodules = <String>{
  'structure',
  'progress_model',
  'quality',
  'documents',
  'drawings',
};

/// Submodule keys in the client catalog that this server did not return.
Set<String> unsupportedSubmoduleKeys(dynamic stored) {
  final unsupported = <String>{};
  final source = stored is Map ? stored : const {};
  for (final entry in moduleCatalog.entries) {
    final known = serverSubmoduleKeys(source, entry.key);
    if (known.isEmpty) continue;
    for (final sub in entry.value) {
      if (serverBackedSubmodules.contains(sub)) continue;
      if (!known.contains(sub)) unsupported.add(sub);
    }
  }
  return unsupported;
}

/// Drop submodule flags the connected API does not store, so a save is not rejected.
Map<String, dynamic> modulesPayloadForServer({
  required Map<String, dynamic> edited,
  required dynamic rawStored,
}) {
  final next = normalizeOrgModules(edited);
  final drop = unsupportedSubmoduleKeys(rawStored);
  for (final moduleKey in next.keys.toList()) {
    final mod = Map<String, dynamic>.from(next[moduleKey] as Map);
    final subs = Map<String, dynamic>.from(mod['submodules'] as Map);
    subs.removeWhere((key, _) => drop.contains(key) && !serverBackedSubmodules.contains(key));
    mod['submodules'] = subs;
    next[moduleKey] = mod;
  }
  _mergeServerBackedPmSubmodulesIntoPayload(next, edited);
  return next;
}

/// Always send explicit PM entitlement flags the API catalog stores, even when
/// older org documents omitted them on GET (backend merge only applies sent keys).
void _mergeServerBackedPmSubmodulesIntoPayload(
  Map<String, dynamic> payload,
  Map<String, dynamic> edited,
) {
  final editedPm = normalizeOrgModules(edited)['project_management'];
  if (editedPm is! Map) return;
  final editedSubs = editedPm['submodules'];
  if (editedSubs is! Map) return;

  final pm = Map<String, dynamic>.from(payload['project_management'] as Map? ?? {});
  final subs = Map<String, dynamic>.from(pm['submodules'] as Map? ?? {});
  for (final key in serverBackedSubmodules) {
    final value = editedSubs[key];
    if (value is bool) subs[key] = value;
  }
  pm['submodules'] = subs;
  payload['project_management'] = pm;
}

bool anyModuleEnabled(Map<String, dynamic>? modules) {
  final normalized = normalizeOrgModules(modules);
  return normalized.values.any((m) => m is Map && m['enabled'] == true);
}

/// How the API interprets a submodule flag on an org `modules` payload (see backend `normalizeModules`).
///
/// A missing key while the parent product is on is treated as enabled. The local
/// [normalizeOrgModules] view keeps those off for editing; this helper is for
/// comparing save responses only.
bool orgSubmoduleEnabledInApiPayload(
  dynamic modules,
  String moduleKey,
  String subKey,
) {
  final source = modules is Map ? Map<String, dynamic>.from(modules) : <String, dynamic>{};
  final mod = source[moduleKey];
  if (mod is! Map || mod['enabled'] != true) return false;
  final subs = mod['submodules'];
  if (subs is! Map) return true;
  final raw = subs[subKey];
  if (raw is bool) return raw;
  return true;
}

const _droppedPmsSubmoduleLabels = {
  'structure': 'Project Structure',
  'progress_model': 'Progress Model',
  'quality': 'Quality',
  'documents': 'Documents',
  'drawings': 'Drawings',
};

/// Whether [subKey] is explicitly enabled in the org editor view (missing = off).
bool orgSubmoduleEnabledInEditorView(
  dynamic modules,
  String moduleKey,
  String subKey,
) {
  final normalized = normalizeOrgModules(modules);
  final mod = normalized[moduleKey];
  if (mod is! Map || mod['enabled'] != true) return false;
  final subs = mod['submodules'];
  if (subs is! Map) return false;
  return subs[subKey] == true;
}

/// PM submodules the user turned on in the payload but the API response still has off.
List<String> droppedPmsEntitlementSubmodules(Map<String, dynamic> sent, dynamic returned) {
  bool onSent(String key) => orgSubmoduleEnabledInEditorView(sent, 'project_management', key);

  final dropped = <String>[];
  for (final entry in _droppedPmsSubmoduleLabels.entries) {
    final wanted = onSent(entry.key);
    final got = orgSubmoduleEnabledInEditorView(returned, 'project_management', entry.key);
    if (wanted != got) {
      dropped.add(entry.value);
    }
  }
  return dropped;
}
