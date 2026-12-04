import '../../../core/network/api_helpers.dart';

/// Constraint types — same labels as the web register.
const constraintTypeLabels = <String, String>{
  'material': 'Material',
  'drawing': 'Drawing',
  'design': 'Design',
  'approval': 'Approval',
  'labour': 'Labour',
  'equipment': 'Equipment',
  'access': 'Site access',
  'weather': 'Weather',
  'payment': 'Payment',
  'statutory': 'Statutory',
  'other': 'Other',
};

const constraintStatusLabels = <String, String>{
  'open': 'Open',
  'in_progress': 'In progress',
  'resolved': 'Resolved',
  'closed': 'Closed',
};

/// Status tabs → list filters. Counts come from the API whatever the filter.
const constraintTabs = <ConstraintTab>[
  ConstraintTab(
    key: 'active',
    label: 'Active',
    status: 'open,in_progress',
    countKeys: ['open', 'in_progress'],
  ),
  ConstraintTab(key: 'overdue', label: 'Overdue', overdue: true, countKeys: ['overdue']),
  ConstraintTab(
    key: 'resolved',
    label: 'Resolved',
    status: 'resolved,closed',
    countKeys: ['resolved', 'closed'],
  ),
  ConstraintTab(
    key: 'all',
    label: 'All',
    countKeys: ['open', 'in_progress', 'resolved', 'closed'],
  ),
];

class ConstraintTab {
  const ConstraintTab({
    required this.key,
    required this.label,
    required this.countKeys,
    this.status,
    this.overdue = false,
  });

  final String key;
  final String label;
  final String? status;
  final bool overdue;
  final List<String> countKeys;

  int count(Map<String, int> counts) {
    var total = 0;
    for (final key in countKeys) {
      total += counts[key] ?? 0;
    }
    return total;
  }
}

/// Due presets, applied to the loaded rows (the API only filters overdue).
const constraintDueFilters = <({String key, String label})>[
  (key: '', label: 'Any due date'),
  (key: 'week', label: 'Due in the next 7 days'),
  (key: 'later', label: 'Due after 7 days'),
  (key: 'none', label: 'No due date'),
];

const constraintDueFilterLimit = 100;

const constraintPageSizes = [10, 20, 50, 100];

bool matchesDueFilter(Map<String, dynamic>? row, String key, [DateTime? now]) {
  if (key.isEmpty) return true;
  final raw = row?['due_date'];
  final missing = raw == null || raw.toString().trim().isEmpty;
  if (key == 'none') return missing;
  if (missing) return false;
  final parsed = DateTime.tryParse(raw.toString());
  if (parsed == null) return false;
  final clock = now ?? DateTime.now();
  final today = DateTime(clock.year, clock.month, clock.day);
  final local = parsed.toLocal();
  final due = DateTime(local.year, local.month, local.day);
  final days = due.difference(today).inDays;
  if (key == 'week') return days >= 0 && days <= 7;
  if (key == 'later') return days > 7;
  return true;
}

/// Status counts for one task's constraints (the API's `counts` are project-wide).
Map<String, int> countConstraints(List<Map<String, dynamic>> rows) {
  final out = <String, int>{
    'open': 0,
    'in_progress': 0,
    'resolved': 0,
    'closed': 0,
    'overdue': 0,
  };
  for (final row in rows) {
    final status = row['status']?.toString();
    if (status != null && out.containsKey(status)) {
      out[status] = out[status]! + 1;
    }
    if (row['is_overdue'] == true) out['overdue'] = out['overdue']! + 1;
  }
  return out;
}

String constraintNodeText(dynamic node) {
  if (node is! Map) return '';
  final label = node['label']?.toString().trim() ?? '';
  if (label.isNotEmpty) return label;
  return [node['code'], node['name']]
      .map((part) => part?.toString().trim() ?? '')
      .where((part) => part.isNotEmpty)
      .join(' · ');
}

String constraintPersonLabel(dynamic person, {String fallback = 'Unassigned'}) {
  if (person is! Map) return fallback;
  final name = person['name']?.toString().trim() ?? '';
  if (name.isNotEmpty) return name;
  final email = person['email']?.toString().trim() ?? '';
  if (email.isNotEmpty) return email;
  return fallback;
}

/// `yyyy-MM-dd` for a date field, using the local calendar day.
String constraintInputDate(dynamic value) {
  if (value == null) return '';
  final parsed = DateTime.tryParse(value.toString());
  if (parsed == null) return '';
  final local = parsed.toLocal();
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  return '${local.year}-$month-$day';
}

/// Create omits empty fields. Edit sends clears, and remarks only when they change.
Map<String, dynamic> constraintSaveBody({
  required Map<String, dynamic> form,
  Map<String, dynamic>? editing,
}) {
  final isEdit = idOf(editing) != null;
  final description = (form['description'] ?? '').toString().trim();
  final type = (form['type'] ?? '').toString().trim().isEmpty
      ? 'other'
      : form['type'].toString();
  final status = (form['status'] ?? '').toString().trim().isEmpty
      ? 'open'
      : form['status'].toString();
  final title = (form['title'] ?? '').toString().trim();
  final due = (form['due_date'] ?? '').toString().trim();
  final owner = (form['owner'] ?? '').toString().trim();
  final task = (form['task'] ?? '').toString().trim();
  final node = (form['structure_node'] ?? '').toString().trim();
  final remarks = (form['resolution_remarks'] ?? '').toString().trim();
  final resolution = editing?['resolution'];
  final previousRemarks = resolution is Map ? (resolution['remarks'] ?? '').toString() : '';

  final body = <String, dynamic>{
    'description': description,
    'type': type,
    'status': status,
    'title': title,
    'due_date': due.isEmpty ? null : due,
    'owner': owner.isEmpty ? null : owner,
    'task': task.isEmpty ? null : task,
    'structure_node': node.isEmpty ? null : node,
  };
  if (isEdit ? remarks != previousRemarks : remarks.isNotEmpty) {
    body['resolution_remarks'] = remarks;
  }
  if (!isEdit) {
    body.removeWhere((_, value) => value == null || value == '');
    body['description'] = description;
    body['type'] = type;
  }
  return body;
}

/// Raise constraint on a task: people on the task, or projectconstraint:create.
bool canRaiseTaskConstraint(
  Map<String, dynamic>? task, {
  required String? userId,
  required bool canCreate,
  bool isSuperAdmin = false,
}) {
  if (task == null) return false;
  if (task['status']?.toString() == 'cancelled') return false;
  if (idOf(task['project']) == null) return false;
  if (canCreate || isSuperAdmin) return true;
  final uid = userId?.trim() ?? '';
  if (uid.isEmpty) return false;
  return _assigneeIds(task).contains(uid);
}

Set<String> _assigneeIds(Map<String, dynamic> task) {
  final ids = <String>{
    idOf(task['coordinator']) ?? '',
    idOf(task['created_by']) ?? '',
  };
  final members = task['assignedMembers'] ?? task['assigned_members'];
  if (members is List) {
    for (final member in members) {
      final id = idOf(member);
      if (id != null) ids.add(id);
    }
  }
  final project = task['project'];
  if (project is Map) {
    for (final key in ['default_coordinator', 'project_manager', 'project_lead', 'created_by']) {
      final id = idOf(project[key]);
      if (id != null) ids.add(id);
    }
  }
  ids.remove('');
  return ids;
}
