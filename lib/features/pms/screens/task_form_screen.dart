import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/form_validation_helpers.dart';
import '../../../core/utils/form_validators.dart';
import '../../auth/providers/auth_provider.dart';
import '../../org/org_session.dart';
import '../../settings/services/settings_apis.dart';
import '../../settings/utils/permissions.dart';
import '../services/pms_services.dart';
import '../utils/pms_constants.dart';
import '../utils/site_access.dart';
import '../utils/structure_access.dart';
import '../utils/structure_errors.dart';
import '../utils/structure_nodes.dart';
import '../utils/site_user_scope.dart';
import '../utils/task_coordinator_options.dart';
import '../utils/task_date_bounds.dart';
import '../utils/task_structure_payload.dart';
import '../widgets/pickers.dart';
import '../widgets/pms_widgets.dart';
import '../widgets/task_form_sections.dart';

const _descMax = 5000;

class TaskPredecessorRow {
  TaskPredecessorRow({this.taskId = '', this.type = 'FS', this.lagDays = 0});

  String taskId;
  String type;
  int lagDays;

  Map<String, dynamic> toJson() => {
        'task_id': taskId,
        'type': type,
        'lag_days': lagDays,
      };
}

class TaskFormScreen extends StatefulWidget {
  const TaskFormScreen({
    super.key,
    this.taskId,
    this.initialProjectId,
    this.initialParentTaskId,
  });

  final String? taskId;
  final String? initialProjectId;
  /// When set, opens in “Add sub-task” mode (web `subtaskOf`).
  final String? initialParentTaskId;

  bool get isEdit => taskId != null && taskId!.isNotEmpty;

  @override
  State<TaskFormScreen> createState() => _TaskFormScreenState();
}

class _TaskFormScreenState extends State<TaskFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();

  bool _loading = false;
  bool _saving = false;
  bool _projectsLoading = false;
  bool _parentsLoading = false;
  bool _noAccess = false;
  String? _accessMessage;
  int _descLen = 0;

  String _priority = 'medium';
  String _status = 'not_started';
  String? _loadedStartYmd;
  String? _loadedDueYmd;
  DateTime? _startDate;
  DateTime? _dueDate;

  String? _projectId;
  String _projectLabel = '';
  Map<String, dynamic>? _selectedProjectRaw;
  String? _parentId;
  String _parentLabel = '';
  String? _subtaskParentTitle;
  String? _coordinatorId;
  String _coordinatorLabel = '';
  List<String> _memberIds = [];
  String? _workTypeId;
  int _approvalSteps = 2;
  int _orgApprovalSteps = 0;

  List<TaskStructureLink> _structureLinks = const [];
  InheritedTaskStructure? _inheritedStructure;
  List<OptionItem> _projects = const [];
  List<Map<String, dynamic>> _userRows = const [];
  List<OptionItem> _coordinatorOptions = const [];
  List<OptionItem> _memberOptions = const [];
  Map<String, dynamic>? _organization;
  List<OptionItem> _parents = const [];
  List<OptionItem> _projectTasks = const [];
  List<OptionItem> _structureOptions = const [];
  List<OptionItem> _workTypes = const [];
  List<TaskPredecessorRow> _predecessors = const [];
  bool _structurePicker = false;
  bool _canReadActivities = false;
  final _fieldErrors = FieldErrors();

  bool get _isSubtaskCreate =>
      !widget.isEdit &&
      (_subtaskParentTitle != null ||
          (widget.initialParentTaskId != null &&
              widget.initialParentTaskId!.isNotEmpty));

  bool get _isSubtask =>
      _isSubtaskCreate ||
      (widget.isEdit && _parentId != null && _parentId!.isNotEmpty) ||
      (_parentId != null && _parentId!.isNotEmpty && _isSubtaskCreate);

  bool get _hideProject =>
      widget.initialProjectId != null && widget.initialProjectId!.isNotEmpty;

  String get _screenTitle {
    if (widget.isEdit) return 'Edit Task';
    if (_isSubtaskCreate) return 'Add sub-task';
    return 'Add Task';
  }

  String get _submitLabel {
    if (widget.isEdit) return 'Update task';
    if (_isSubtaskCreate) return 'Create sub-task';
    return 'Create task';
  }

  @override
  void initState() {
    super.initState();
    _projectId = widget.initialProjectId;
    _descCtrl.addListener(() {
      final len = _descCtrl.text.length;
      if (len != _descLen && mounted) setState(() => _descLen = len);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshProjects() async {
    setState(() => _projectsLoading = true);
    try {
      final projects = await context.read<PmsServices>().projects.list({
        'page': 1,
        'limit': 100,
        'sortBy': 'project_name',
        'sortOrder': 'asc',
      });
      if (!mounted) return;
      setState(() {
        _projects = projects.items
            .map(
              (p) => OptionItem(
                value: idOf(p) ?? '',
                label: p['project_name']?.toString() ?? labelOf(p),
                raw: p,
              ),
            )
            .where((o) => o.value.isNotEmpty)
            .toList();
        _projectsLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _projectsLoading = false);
    }
  }

  Future<InheritedTaskStructure?> _loadInherited(String? parentId) async {
    if (parentId == null || parentId.isEmpty) return null;
    final api = context.read<PmsServices>().tasks;
  var links = <TaskStructureLink>[];
    Map<String, dynamic>? workType;
    var cursor = parentId;
    for (var hop = 0; hop < 10 && cursor.isNotEmpty && (links.isEmpty || workType == null); hop++) {
      final task = await api.getById(cursor);
      if (links.isEmpty) {
        final own = parseTaskStructureLinks(task['structure_nodes']);
        if (own.isNotEmpty) links = own;
      }
      if (workType == null && task['work_type'] != null) {
        workType = task['work_type'] is Map
            ? Map<String, dynamic>.from(task['work_type'] as Map)
            : null;
      }
      cursor = idOf(task['parentTask'] ?? task['parent_task']) ?? '';
    }
    return InheritedTaskStructure(links: links, workType: workType);
  }

  Future<void> _loadProjectTasks(String projectId) async {
    try {
      final res = await context.read<PmsServices>().tasks.list({
        'page': 1,
        'limit': 100,
        'project': projectId,
        'sortBy': 'title',
        'sortOrder': 'asc',
      });
      _projectTasks = res.items
          .where((t) => idOf(t) != widget.taskId)
          .map(
            (t) => OptionItem(
              value: idOf(t) ?? '',
              label: t['title']?.toString() ?? labelOf(t),
            ),
          )
          .where((o) => o.value.isNotEmpty)
          .toList();
    } catch (_) {
      _projectTasks = const [];
    }
  }

  Future<void> _loadParents(String projectId) async {
    setState(() => _parentsLoading = true);
    try {
      final res = await context.read<PmsServices>().tasks.list({
        'page': 1,
        'limit': 100,
        'project': projectId,
        'sortBy': 'title',
        'sortOrder': 'asc',
      });
      _parents = res.items
          .where((t) => idOf(t) != widget.taskId)
          .map(
            (t) => OptionItem(
              value: idOf(t) ?? '',
              label: t['title']?.toString() ?? labelOf(t),
              raw: t,
            ),
          )
          .where((o) => o.value.isNotEmpty)
          .toList();
    } catch (_) {
      _parents = const [];
    }
    if (mounted) setState(() => _parentsLoading = false);
  }

  Future<void> _loadStructure(String projectId) async {
    if (!_structurePicker || projectId.isEmpty) return;
    try {
      final data = await context.read<PmsServices>().structure.tree(
            projectId,
            flat: true,
          );
      if (!mounted) return;
      setState(() {
        _structureOptions = structureNodeOptions(readStructureNodeList(data));
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      final error = readStructureError(e);
      _structureOptions = const [];
      if (error.isNoAccess) _structurePicker = false;
    } catch (_) {
      _structureOptions = const [];
    }
  }

  String? _defaultCoordinatorFromProject(Map<String, dynamic>? project) {
    if (project == null) return null;
    final siteId = resolveEntitySiteId(project);
    final scoped = filterUsersBySiteAccess(_userRows, siteId);
    final prefs = [
      idOf(project['default_coordinator']),
      idOf(project['project_manager']),
      idOf(project['project_lead']),
    ];
    for (final id in prefs) {
      if (id == null || id.isEmpty) continue;
      final picked = pickEligibleCoordinatorId(
        preferredId: id,
        users: scoped,
        organization: _organization,
      );
      if (picked != null) return picked;
    }
    return pickEligibleCoordinatorId(
      preferredId: null,
      users: scoped,
      organization: _organization,
    );
  }

  void _applyCoordinatorLabelFromOptions() {
    if (_coordinatorId == null || _coordinatorId!.isEmpty) {
      _coordinatorLabel = '';
      return;
    }
    final u = _coordinatorOptions.where((x) => x.value == _coordinatorId);
    _coordinatorLabel = u.isNotEmpty ? u.first.label : _coordinatorLabel;
  }

  String? get _taskSiteId => resolveEntitySiteId(_selectedProjectRaw);

  bool get _coordinatorRoleLocked =>
      taskOwnerRoleId(_organization) != null &&
      taskOwnerRoleId(_organization)!.isNotEmpty;

  bool get _datesChangedOnEdit {
    if (!widget.isEdit) return false;
    return taskToYmd(_iso(_startDate)) != (_loadedStartYmd ?? '') ||
        taskToYmd(_iso(_dueDate)) != (_loadedDueYmd ?? '');
  }

  void _syncPeopleOptions() {
    final siteId = _taskSiteId;
    final keepCoord = <String>[
      if (_coordinatorId != null && _coordinatorId!.isNotEmpty) _coordinatorId!,
    ];
    final keepMembers = [..._memberIds];
    final siteScopedCoord = filterUsersBySiteAccess(
      _userRows,
      siteId,
      keepIds: keepCoord,
    );
    final siteScopedMembers = filterUsersBySiteAccess(
      _userRows,
      siteId,
      keepIds: keepMembers,
    );
    var coordinators = filterCoordinatorUsers(siteScopedCoord, _organization);
    final coordId = _coordinatorId;
    if (coordId != null &&
        coordId.isNotEmpty &&
        coordinators.every((u) => idOf(u) != coordId)) {
      if (!widget.isEdit) {
        _coordinatorId = pickEligibleCoordinatorId(
          preferredId: null,
          users: siteScopedCoord,
          organization: _organization,
        );
        _coordinatorLabel = '';
      } else {
        _fieldErrors.set(
          'coordinator',
          coordinatorEligibilityError(
            coordinatorId: coordId,
            users: siteScopedCoord,
            organization: _organization,
          ),
        );
      }
    }
    _coordinatorOptions = mapToOptions(coordinators);
    _applyCoordinatorLabelFromOptions();
    _memberOptions = mapToOptions(siteScopedMembers);
  }

  Future<void> _applyParentForSubtask(Map<String, dynamic> parent) async {
    final projectId = idOf(parent['project']);
    _subtaskParentTitle = parent['title']?.toString() ?? 'Parent task';
    _parentId = idOf(parent);
    _parentLabel = _subtaskParentTitle ?? '';
    _projectId = projectId;
    final match = _projects.where((p) => p.value == projectId);
    if (match.isNotEmpty) {
      _projectLabel = match.first.label;
      _selectedProjectRaw = match.first.raw;
    }
    _coordinatorId = idOf(parent['coordinator']);
    _coordinatorLabel = labelOf(parent['coordinator'], fallback: '');
    final members = parent['assignedMembers'] ?? parent['assigned_members'];
    if (members is List) {
      _memberIds = members.map(idOf).whereType<String>().toList();
    }
    _startDate = DateTime.tryParse('${parent['start_date'] ?? ''}');
    _dueDate = DateTime.tryParse('${parent['due_date'] ?? ''}');
    final parentSteps = parent['completion'] is Map
        ? (parent['completion'] as Map)['required_steps']
        : null;
    if (_orgApprovalSteps == 2) {
      final steps = parentSteps is num ? parentSteps.toInt() : 2;
      _approvalSteps = steps == 1 ? 1 : 2;
    }
    if (projectId != null) {
      await _loadParents(projectId);
      await _loadProjectTasks(projectId);
      await _loadStructure(projectId);
      _inheritedStructure = await _loadInherited(_parentId);
    }
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _noAccess = false;
      _accessMessage = null;
    });
    try {
      final api = context.read<PmsServices>();
      final settings = context.read<SettingsApis>();
      final perms = Permissions(context.read<AuthProvider>().user);
      _structurePicker = showStructurePicker(context.read<OrgSession>(), perms);
      _canReadActivities = perms.can('activity', 'read');

      await _refreshProjects();
      _userRows = await api.masters.listUsers();

      try {
        final org = await settings.getOrganization();
        _organization = org;
        final pm = org?['project_management_config'];
        final taskApproval = pm is Map ? pm['task_approval'] : null;
        final enabled = taskApproval is Map && taskApproval['enabled'] == true;
        final steps = enabled && taskApproval['steps'] is num
            ? (taskApproval['steps'] as num).toInt()
            : 0;
        _orgApprovalSteps = steps.clamp(0, 2);
        if (_orgApprovalSteps == 2) _approvalSteps = 2;
      } catch (_) {}

      if (_canReadActivities) {
        try {
          final activities = await settings.activities.listAll({
            'sortBy': 'activity_name',
            'sortOrder': 'asc',
          });
          _workTypes = mapToOptions(
            activities,
            labelOfRow: (row) =>
                row['activity_name']?.toString() ?? labelOf(row),
          );
        } catch (_) {}
      }

      if (_projectId != null) {
        final match = _projects.where((p) => p.value == _projectId);
        if (match.isNotEmpty) {
          _projectLabel = match.first.label;
          _selectedProjectRaw = match.first.raw;
          if (!widget.isEdit && !_isSubtaskCreate) {
            _coordinatorId ??= _defaultCoordinatorFromProject(match.first.raw);
            if (_coordinatorId != null) {
              final u = _coordinatorOptions.where((x) => x.value == _coordinatorId);
              if (u.isNotEmpty) _coordinatorLabel = u.first.label;
            }
            _syncPeopleOptions();
          }
        }
        await _loadParents(_projectId!);
        await _loadProjectTasks(_projectId!);
        await _loadStructure(_projectId!);
      }

      final parentTaskId = widget.initialParentTaskId;
      if (!widget.isEdit && parentTaskId != null && parentTaskId.isNotEmpty) {
        final parent = await api.tasks.getById(parentTaskId);
        await _applyParentForSubtask(parent);
      }

      if (widget.isEdit) {
        final task = await api.tasks.getById(widget.taskId!);
        _titleCtrl.text = task['title']?.toString() ?? '';
        _descCtrl.text = task['description']?.toString() ?? '';
        _descLen = _descCtrl.text.length;
        _priority = task['priority']?.toString() ?? 'medium';
        final status = task['status']?.toString() ?? 'not_started';
        _status = ['completion_requested', 'completed'].contains(status)
            ? 'in_progress'
            : (PmsConstants.taskSettableStatuses.any((s) => s.$1 == status)
                ? status
                : 'not_started');
        _projectId = idOf(task['project']);
        _projectLabel = labelOf(task['project'], fallback: '');
        final proj = _projects.where((p) => p.value == _projectId);
        if (proj.isNotEmpty) _selectedProjectRaw = proj.first.raw;
        _parentId = idOf(task['parentTask'] ?? task['parent_task']);
        _parentLabel = labelOf(task['parentTask'] ?? task['parent_task'], fallback: '');
        _coordinatorId = idOf(task['coordinator']);
        _coordinatorLabel = labelOf(task['coordinator'], fallback: '');
        final members = task['assignedMembers'] ?? task['assigned_members'];
        if (members is List) {
          _memberIds = members.map(idOf).whereType<String>().toList();
        }
        _startDate = DateTime.tryParse('${task['start_date'] ?? ''}');
        _dueDate = DateTime.tryParse('${task['due_date'] ?? ''}');
        _loadedStartYmd = taskToYmd(task['start_date']);
        _loadedDueYmd = taskToYmd(task['due_date']);
        _structureLinks = parseTaskStructureLinks(task['structure_nodes']);
        _workTypeId = idOf(task['work_type']);
        final preds = task['predecessors'];
        if (preds is List) {
          _predecessors = [
            for (final p in preds)
              if (p is Map)
                TaskPredecessorRow(
                  taskId: idOf(p['task_id'] ?? p['task']) ?? '',
                  type: p['type']?.toString() ?? 'FS',
                  lagDays: p['lag_days'] is num
                      ? (p['lag_days'] as num).toInt()
                      : int.tryParse('${p['lag_days']}') ?? 0,
                ),
          ];
        }
        final completion = task['completion'];
        if (completion is Map) {
          final required = completion['required_steps'];
          if (required is num && (required == 1 || required == 2)) {
            _approvalSteps = required.toInt();
          }
        }
        if (_projectId != null) {
          await _loadParents(_projectId!);
          await _loadProjectTasks(_projectId!);
          await _loadStructure(_projectId!);
        }
        final parentForInherit = _parentId;
        if (parentForInherit != null && parentForInherit.isNotEmpty) {
          _inheritedStructure = await _loadInherited(parentForInherit);
        }
      } else if (_parentId != null && _parentId!.isNotEmpty) {
        _inheritedStructure = await _loadInherited(_parentId);
      }

      _syncPeopleOptions();
      if (!mounted) return;
      setState(() => _loading = false);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (presentSiteAccessDenied(context, e, onNoAccess: (message) {
        setState(() {
          _loading = false;
          _noAccess = true;
          _accessMessage = message;
        });
      })) {
        return;
      }
      setState(() => _loading = false);
      showPmsSnack(context, e.message, error: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      showPmsSnack(context, e.toString(), error: true);
    }
  }

  TaskDateBounds _dateBounds() {
    Map<String, dynamic>? parent;
    if (_isSubtaskCreate && _parentId != null) {
      parent = {
        'start_date': _startDate?.toIso8601String(),
        'due_date': _dueDate?.toIso8601String(),
      };
    } else if (_parentId != null && _parentId!.isNotEmpty) {
      final opt = _parents.where((p) => p.value == _parentId);
      parent = opt.isNotEmpty ? opt.first.raw : null;
    }
    return resolveTaskDateBounds(
      project: _selectedProjectRaw,
      parent: parent,
    );
  }

  Future<void> _pickDate({required bool start}) async {
    final bounds = _dateBounds();
    final initial = (start ? _startDate : _dueDate) ?? DateTime.now();
    final minParts = start ? bounds.min : (taskToYmd(_startDate).isNotEmpty ? taskToYmd(_startDate) : bounds.min);
    final maxParts = bounds.max;
    DateTime first = DateTime(2000);
    DateTime last = DateTime(2100);
    if (minParts.isNotEmpty) {
      final d = DateTime.tryParse(minParts);
      if (d != null) first = d;
    }
    if (maxParts.isNotEmpty) {
      final d = DateTime.tryParse(maxParts);
      if (d != null) last = d;
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(first) ? first : (initial.isAfter(last) ? last : initial),
      firstDate: first,
      lastDate: last,
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _startDate = picked;
        if (_dueDate != null && _dueDate!.isBefore(picked)) _dueDate = null;
      } else {
        _dueDate = picked;
      }
      _fieldErrors.set('startDate', null);
      _fieldErrors.set('dueDate', null);
    });
  }

  Future<void> _onProjectPicked(OptionItem picked) async {
    setState(() {
      _projectId = picked.value;
      _projectLabel = picked.label;
      _selectedProjectRaw = picked.raw;
      _parentId = null;
      _parentLabel = '';
      _structureLinks = const [];
      _workTypeId = null;
      _inheritedStructure = null;
      _coordinatorId = _defaultCoordinatorFromProject(picked.raw);
      _coordinatorLabel = '';
      _memberIds = [];
      _fieldErrors.set('project', null);
      _syncPeopleOptions();
      if (_coordinatorId != null) {
        final u = _coordinatorOptions.where((x) => x.value == _coordinatorId);
        if (u.isNotEmpty) _coordinatorLabel = u.first.label;
      }
    });
    await _loadParents(picked.value);
    await _loadProjectTasks(picked.value);
    await _loadStructure(picked.value);
    if (mounted) setState(() {});
  }

  Future<void> _onParentPicked(OptionItem? picked) async {
    final nextId = picked == null || picked.value.isEmpty ? null : picked.value;
    setState(() {
      _parentId = nextId;
      _parentLabel = picked?.label ?? '';
      _inheritedStructure = null;
    });
    if (nextId != null) {
      _inheritedStructure = await _loadInherited(nextId);
    }
    if (mounted) setState(() {});
  }

  Future<void> _quickPickStructure() async {
    final projectId = _projectId;
    if (projectId == null) return;
    final picked = await showDialog<List<Map<String, dynamic>>>(
      context: context,
      builder: (ctx) => _ResolveDialog(
        onSearch: (query) async {
          try {
            final data = await context.read<PmsServices>().structure.resolve(
                  projectId,
                  types: query['types'] as List<String>,
                  fromLevel: query['from_level'] as int?,
                  toLevel: query['to_level'] as int?,
                  category: query['category'] as String?,
                );
            return readStructureNodeList(data);
          } on ApiException catch (e) {
            return readStructureError(e);
          }
        },
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      final ids = _structureLinks.map((l) => l.nodeId).toSet();
      final next = [..._structureLinks];
      for (final node in picked) {
        final id = idOf(node);
        if (id == null || ids.contains(id)) continue;
        next.add(TaskStructureLink(nodeId: id));
        ids.add(id);
      }
      _structureLinks = next;
    });
  }

  bool _validateForm() {
    _fieldErrors.clear();
    if (!widget.isEdit) {
      if (!_hideProject) {
        _fieldErrors.set('project', requiredSelection(_projectId, 'Project'));
      }
    }
    final bounds = _dateBounds();
    validateTaskDatesAgainstBounds(
      startDate: _iso(_startDate),
      dueDate: _iso(_dueDate),
      bounds: bounds,
      setError: (field, msg) => _fieldErrors.set(field, msg),
    );
  final sub = _isSubtaskCreate || (_parentId != null && _parentId!.isNotEmpty);
    if (!sub) {
      _fieldErrors.set(
        'coordinator',
        requiredSelection(_coordinatorId, 'Coordinator') ??
            coordinatorEligibilityError(
              coordinatorId: _coordinatorId,
              users: filterUsersBySiteAccess(
                _userRows,
                _taskSiteId,
                keepIds: [
                  if (_coordinatorId != null && _coordinatorId!.isNotEmpty)
                    _coordinatorId!,
                ],
              ),
              organization: _organization,
            ),
      );
    }
    _fieldErrors.set(
      'members',
      requiredList(_memberIds, 'Assign at least one member'),
    );
    if (widget.isEdit) {
      final datesChanged = taskToYmd(_iso(_startDate)) != (_loadedStartYmd ?? '') ||
          taskToYmd(_iso(_dueDate)) != (_loadedDueYmd ?? '');
      if (datesChanged && _reasonCtrl.text.trim().isEmpty) {
        _fieldErrors.set('reason', 'Reason is required when dates change');
      }
    }
    setState(() {});
    return !_fieldErrors.hasErrors;
  }

  String? _iso(DateTime? d) => d?.toIso8601String().substring(0, 10);

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final formOk = _formKey.currentState?.validate() ?? false;
    final pickersOk = _validateForm();
    if (!formOk || !pickersOk) {
      showPmsSnack(
        context,
        _fieldErrors.summary.isNotEmpty
            ? _fieldErrors.summary
            : 'Please fix the highlighted fields before saving',
        error: true,
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final api = context.read<PmsServices>().tasks;
      final structurePayload = taskStructurePayload(
        links: _structureLinks,
        workTypeId: _workTypeId,
        inherited: _inheritedStructure,
        editing: widget.isEdit,
      );
      final preds = _predecessors
          .where((p) => p.taskId.isNotEmpty)
          .map((p) => p.toJson())
          .toList();

      if (widget.isEdit) {
        await api.update(widget.taskId!, {
          'title': _titleCtrl.text.trim(),
          'description': _descCtrl.text.trim(),
          'priority': _priority,
          'status': _status,
          'start_date': _iso(_startDate),
          'due_date': _iso(_dueDate),
          'predecessors': preds,
          'coordinator': _coordinatorId,
          'assignedMembers': _memberIds,
          ...structurePayload,
          if (_reasonCtrl.text.trim().isNotEmpty)
            'reason': _reasonCtrl.text.trim(),
        });
      } else {
        final body = <String, dynamic>{
          'title': _titleCtrl.text.trim(),
          'description': _descCtrl.text.trim(),
          'project': _projectId,
          'parentTask': _parentId,
          'priority': _priority,
          'status': 'not_started',
          'start_date': _iso(_startDate),
          'due_date': _iso(_dueDate),
          'predecessors': preds,
          'coordinator': _coordinatorId,
          'assignedMembers': _memberIds,
          ...structurePayload,
        };
        if (_orgApprovalSteps == 2) {
          body['approval_steps'] = _approvalSteps == 1 ? 1 : 2;
        }
        await api.create(body);
      }
      if (!mounted) return;
      setState(() => _saving = false);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      await showSavedConfirmation(
        context,
        widget.isEdit
            ? 'Task updated'
            : (_isSubtaskCreate ? 'Sub-task created' : 'Task created'),
      );
      if (mounted) context.pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (presentSiteAccessDenied(context, e, onNoAccess: (message) {
        setState(() {
          _noAccess = true;
          _accessMessage = message;
        });
      })) {
        return;
      }
      _fieldErrors.merge(apiFieldErrors(e));
      setState(() {});
      showPmsSnack(context, formatApiErrorSummary(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _hierarchyHint() {
    if (widget.isEdit) {
      return _parentId != null && _parentId!.isNotEmpty
          ? 'Sub-task under “$_parentLabel”. Parent cannot be changed after create.'
          : 'Root task (top-level). Use “Add sub-task” to nest children under it.';
    }
    if (_isSubtaskCreate) {
      return 'This task will be nested under the parent below.';
    }
    return 'Leave parent empty for a root task, or pick one to nest it.';
  }

  String _scheduleHint() {
    final hint = taskDateBoundsHint(_dateBounds());
    if (hint.isNotEmpty) {
      return 'When set, dates should stay within $hint. Leave blank to set later.';
    }
    return 'Optional. When both are set, due must be on or after start.';
  }

  String _structureLabelFor(String nodeId) {
    final match = _structureOptions.where((o) => o.value == nodeId);
    return match.isEmpty ? nodeId : match.first.label;
  }

  Map<String, dynamic>? _nodeRaw(String nodeId) {
    final match = _structureOptions.where((o) => o.value == nodeId);
    return match.isEmpty ? null : match.first.raw;
  }

  @override
  Widget build(BuildContext context) {
    final showApprovalOnCreate = !widget.isEdit && _orgApprovalSteps == 2;
    final inheritedTypeName = _inheritedStructure?.workType?['activity_name']?.toString() ??
        labelOf(_inheritedStructure?.workType, fallback: '');
    final inheritedLinkText = _inheritedStructure?.links
            .map((l) => _structureLabelFor(l.nodeId))
            .join(', ') ??
        '';

    return Scaffold(
      appBar: AppBar(title: Text(_screenTitle)),
      bottomNavigationBar: _loading || _noAccess
          ? null
          : TaskFormFooter(
              onCancel: () => context.pop(),
              submitLabel: _submitLabel,
              onSubmit: _submit,
              saving: _saving,
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _noAccess
              ? NoAccessNotice(
                  message: _accessMessage ??
                      'You are not assigned to this task\'s site',
                  onRetry: _bootstrap,
                )
              : Form(
                  key: _formKey,
                  child: ListView(
                    padding: AppTheme.formPadding,
                    children: [
                      if (_fieldErrors.hasErrors)
                        ValidationSummaryBanner(
                          messages: _fieldErrors.messages,
                        ),
                      TaskFormSection(
                        icon: Icons.edit_outlined,
                        label: 'Task details',
                        child: Column(
                          children: [
                            TextFormField(
                              controller: _titleCtrl,
                              decoration: InputDecoration(
                                labelText: 'Task name *',
                                errorText: _fieldErrors['title'],
                              ),
                              maxLength: 300,
                              validator: (v) =>
                                  FormValidators.requiredField(v, 'Task name'),
                              autofocus: true,
                            ),
                            const SizedBox(height: 8),
                            AppDropdownFormField<String>(
                              initialValue: _priority,
                              decoration:
                                  const InputDecoration(labelText: 'Priority'),
                              items: [
                                for (final p in PmsConstants.priorities)
                                  DropdownMenuItem(
                                    value: p.$1,
                                    child: Text(p.$2),
                                  ),
                              ],
                              onChanged: (v) =>
                                  setState(() => _priority = v ?? _priority),
                            ),
                            if (!widget.isEdit && !_hideProject) ...[
                              const SizedBox(height: 8),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: PickerField(
                                      label: 'Project',
                                      required: true,
                                      valueLabel: _projectLabel,
                                      errorText: _fieldErrors['project'],
                                      enabled: !_isSubtaskCreate,
                                      onTap: () async {
                                        if (_isSubtaskCreate) return;
                                              final picked =
                                                  await showOptionPicker(
                                                context,
                                                title: 'Select project',
                                                options: _projects,
                                                selected: _projectId,
                                                emptyMessage: _projectsLoading
                                                    ? 'Loading projects…'
                                                    : 'No projects available',
                                              );
                                              if (picked == null) return;
                                              await _onProjectPicked(picked);
                                            },
                                    ),
                                  ),
                                  if (!_isSubtaskCreate) ...[
                                    const SizedBox(width: 8),
                                    IconButton(
                                      onPressed: _projectsLoading
                                          ? null
                                          : _refreshProjects,
                                      tooltip: 'Refresh projects',
                                      icon: _projectsLoading
                                          ? const SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : const Icon(Icons.refresh),
                                    ),
                                  ],
                                ],
                              ),
                              if (!_projectsLoading &&
                                  _projects.isEmpty &&
                                  !widget.isEdit)
                                taskFormHintText(
                                  'No projects available. Create a project first, then refresh.',
                                ),
                            ],
                            if (widget.isEdit) ...[
                              const SizedBox(height: 8),
                              AppDropdownFormField<String>(
                                key: ValueKey('status-$_status'),
                                initialValue: _status,
                                decoration: const InputDecoration(
                                  labelText: 'Status',
                                ),
                                items: [
                                  for (final s in PmsConstants
                                      .taskSettableStatuses)
                                    DropdownMenuItem(
                                      value: s.$1,
                                      child: Text(s.$2),
                                    ),
                                ],
                                onChanged: (v) =>
                                    setState(() => _status = v ?? _status),
                              ),
                              taskFormHintText(
                                'Status also updates when progress is recorded.',
                              ),
                            ],
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Description',
                                    style: TextStyle(fontSize: 13),
                                  ),
                                ),
                                Text(
                                  '$_descLen/$_descMax',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: _descLen > _descMax * 0.9
                                        ? AppTheme.warning
                                        : AppTheme.muted,
                                  ),
                                ),
                              ],
                            ),
                            TextFormField(
                              controller: _descCtrl,
                              maxLines: 3,
                              maxLength: _descMax,
                              decoration: const InputDecoration(
                                hintText: 'Method, drawings / WBS notes…',
                                counterText: '',
                              ),
                            ),
                          ],
                        ),
                      ),
                      TaskFormHierarchyCard(
                        subtitle: _hierarchyHint(),
                        body: widget.isEdit
                            ? TaskFormHierarchyLocked(
                                isSubtask: _parentId != null &&
                                    _parentId!.isNotEmpty,
                                parentTitle: _parentLabel.isEmpty
                                    ? 'parent task'
                                    : _parentLabel,
                              )
                            : _isSubtaskCreate
                                ? InputDecorator(
                                    decoration: const InputDecoration(
                                      labelText: 'Parent task',
                                    ),
                                    child: Text(
                                      _subtaskParentTitle ?? _parentLabel,
                                    ),
                                  )
                                : PickerField(
                                    label: 'Parent task (optional)',
                                    valueLabel: _parentLabel.isEmpty
                                        ? 'Top-level task (no parent)'
                                        : _parentLabel,
                                    enabled: _projectId != null &&
                                        !_parentsLoading,
                                    onTap: () async {
                                      if (_projectId == null) return;
                                            final picked =
                                                await showOptionPicker(
                                              context,
                                              title: 'Parent task',
                                              options: [
                                                const OptionItem(
                                                  value: '',
                                                  label:
                                                      'Top-level task (no parent)',
                                                ),
                                                ..._parents,
                                              ],
                                              selected: _parentId ?? '',
                                            );
                                            if (picked == null) return;
                                            await _onParentPicked(
                                              picked.value.isEmpty
                                                  ? null
                                                  : picked,
                                            );
                                          },
                                  ),
                      ),
                      if (!_isSubtaskCreate &&
                          _projectId != null &&
                          _parentId == null &&
                          !_parentsLoading &&
                          _parents.isEmpty &&
                          !widget.isEdit)
                        taskFormHintText(
                          'No existing tasks in this project yet — this will be a root task.',
                        ),
                      if (_projectId != null &&
                          (_structurePicker || _canReadActivities))
                        TaskFormSection(
                          icon: Icons.location_on_outlined,
                          label: 'Location & work type',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_structurePicker) ...[
                                PickerField(
                                  label: 'Structure (optional)',
                                  valueLabel: _structureLinks.isEmpty
                                      ? (inheritedLinkText.isNotEmpty
                                          ? 'Same as parent'
                                          : '')
                                      : _structureLinks
                                          .map((l) => _structureLabelFor(l.nodeId))
                                          .join(', '),
                                  enabled: _projectId != null,
                                  onTap: () async {
                                    if (_projectId == null) return;
                                    final picked = await showMultiOptionPicker(
                                      context,
                                      title: 'Structure',
                                      options: _structureOptions,
                                      selected: _structureLinks
                                          .map((l) => l.nodeId)
                                          .toList(),
                                      emptyMessage:
                                          'No structure has been set up for this project yet.',
                                    );
                                    if (picked == null) return;
                                    setState(() {
                                      final keep = {
                                        for (final l in _structureLinks)
                                          l.nodeId: l.floorLevel,
                                      };
                                      _structureLinks = [
                                        for (final id in picked)
                                          TaskStructureLink(
                                            nodeId: id,
                                            floorLevel: keep[id],
                                          ),
                                      ];
                                    });
                                  },
                                ),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                    onPressed: _projectId == null
                                        ? null
                                        : _quickPickStructure,
                                    child: const Text('Quick pick'),
                                  ),
                                ),
                                for (final link in _structureLinks)
                                  _StructureLinkTile(
                                    label: _structureLabelFor(link.nodeId),
                                    node: _nodeRaw(link.nodeId),
                                    floorLevel: link.floorLevel,
                                    onLevelChanged: (v) {
                                      setState(() {
                                        _structureLinks = [
                                          for (final l in _structureLinks)
                                            l.nodeId == link.nodeId
                                                ? TaskStructureLink(
                                                    nodeId: l.nodeId,
                                                    floorLevel: v,
                                                  )
                                                : l,
                                        ];
                                      });
                                    },
                                    onRemove: () {
                                      setState(() {
                                        _structureLinks = _structureLinks
                                            .where((l) => l.nodeId != link.nodeId)
                                            .toList();
                                      });
                                    },
                                  ),
                                taskFormHintText(
                                  _structureLinks.isEmpty &&
                                          inheritedLinkText.isNotEmpty
                                      ? 'Inherits: $inheritedLinkText'
                                      : _structureOptions.isEmpty
                                          ? 'This project has no structure yet.'
                                          : 'Where the work happens. For a lift or staircase, add the level.',
                                ),
                                const SizedBox(height: 8),
                              ],
                              if (_canReadActivities) ...[
                                AppDropdownFormField<String>(
                                  initialValue: _workTypeId ?? '',
                                  decoration: const InputDecoration(
                                    labelText: 'Work type (optional)',
                                  ),
                                  items: [
                                    DropdownMenuItem(
                                      value: '',
                                      child: Text(
                                        inheritedTypeName.isNotEmpty
                                            ? 'Same as parent ($inheritedTypeName)'
                                            : 'None',
                                      ),
                                    ),
                                    for (final w in _workTypes)
                                      DropdownMenuItem(
                                        value: w.value,
                                        child: Text(w.label),
                                      ),
                                  ],
                                  onChanged: (v) => setState(() {
                                    _workTypeId =
                                        v == null || v.isEmpty ? null : v;
                                  }),
                                ),
                                if (inheritedTypeName.isNotEmpty &&
                                    (_workTypeId == null ||
                                        _workTypeId!.isEmpty))
                                  taskFormHintText(
                                    'Inherits: $inheritedTypeName',
                                  ),
                              ],
                            ],
                          ),
                        ),
                      TaskFormSection(
                        icon: Icons.calendar_today_outlined,
                        label: 'Schedule',
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: PickerField(
                                    label: 'Start date (optional)',
                                    valueLabel: _startDate == null
                                        ? ''
                                        : formatDate(
                                            _startDate!.toIso8601String(),
                                          ),
                                    errorText: _fieldErrors['startDate'],
                                    onTap: () => _pickDate(start: true),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: PickerField(
                                    label: 'Due date (optional)',
                                    valueLabel: _dueDate == null
                                        ? ''
                                        : formatDate(
                                            _dueDate!.toIso8601String(),
                                          ),
                                    errorText: _fieldErrors['dueDate'],
                                    onTap: () => _pickDate(start: false),
                                  ),
                                ),
                              ],
                            ),
                            taskFormHintText(_scheduleHint()),
                            const SizedBox(height: 12),
                            const Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Predecessors (optional — drives the critical path)',
                                style: TextStyle(fontSize: 13),
                              ),
                            ),
                            for (var i = 0; i < _predecessors.length; i++)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: _PredecessorEditor(
                                  row: _predecessors[i],
                                  tasks: _projectTasks,
                                  onChanged: () => setState(() {}),
                                  onRemove: () => setState(() {
                                    _predecessors = [
                                      for (var j = 0; j < _predecessors.length; j++)
                                        if (j != i) _predecessors[j],
                                    ];
                                  }),
                                ),
                              ),
                            TextButton.icon(
                              onPressed: _projectId == null
                                  ? null
                                  : () => setState(() {
                                        _predecessors = [
                                          ..._predecessors,
                                          TaskPredecessorRow(),
                                        ];
                                      }),
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('+ Add predecessor'),
                            ),
                            if (widget.isEdit) ...[
                              const SizedBox(height: 8),
                              TextFormField(
                                controller: _reasonCtrl,
                                decoration: InputDecoration(
                                  labelText: _datesChangedOnEdit
                                      ? 'Change reason *'
                                      : 'Change reason (optional)',
                                  helperText: _datesChangedOnEdit
                                      ? 'Required when start or due date changes'
                                      : null,
                                  errorText: _fieldErrors['reason'],
                                  hintText:
                                      'e.g. Monsoon delay — revised pour date',
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      TaskFormSection(
                        icon: Icons.people_outline,
                        label: 'People',
                        isLast: !showApprovalOnCreate,
                        child: Column(
                          children: [
                            PickerField(
                              label: _isSubtask
                                  ? 'Coordinator'
                                  : 'Coordinator *',
                              valueLabel: _isSubtask &&
                                      (_coordinatorLabel.isEmpty)
                                  ? 'Inherited from parent'
                                  : _coordinatorLabel,
                              errorText: _fieldErrors['coordinator'],
                              enabled: !_isSubtaskCreate &&
                                  !(widget.isEdit &&
                                      _parentId != null &&
                                      _parentId!.isNotEmpty) &&
                                  _projectId != null,
                              onTap: () async {
                                if (_isSubtaskCreate ||
                                    (widget.isEdit &&
                                        _parentId != null &&
                                        _parentId!.isNotEmpty) ||
                                    _projectId == null) {
                                  return;
                                }
                                      final picked = await showOptionPicker(
                                        context,
                                        title: 'Coordinator',
                                        options: _coordinatorOptions,
                                        selected: _coordinatorId,
                                        emptyMessage:
                                            _projectId == null
                                                ? 'Select a project first'
                                                : 'No eligible coordinators for this site',
                                      );
                                      if (picked == null) return;
                                      setState(() {
                                        _coordinatorId = picked.value;
                                        _coordinatorLabel = picked.label;
                                        _fieldErrors.set('coordinator', null);
                                      });
                                    },
                            ),
                            taskFormHintText(
                              _isSubtaskCreate ||
                                      (widget.isEdit &&
                                          _parentId != null &&
                                          _parentId!.isNotEmpty)
                                  ? 'Sub-tasks inherit coordinator from the parent.'
                                  : _coordinatorRoleLocked
                                      ? 'Only users with the Ready for completion role who have access to this site.'
                                      : 'Required — only users assigned to the project’s site.',
                            ),
                            const SizedBox(height: 8),
                            PickerField(
                              label: 'Assigned members *',
                              valueLabel: _memberIds.isEmpty
                                  ? (_projectId == null
                                      ? 'Select a project first'
                                      : 'Select site crew / members…')
                                  : '${_memberIds.length} selected',
                              errorText: _fieldErrors['members'],
                              enabled: _projectId != null,
                              onTap: () async {
                                if (_projectId == null) return;
                                      final picked =
                                          await showMultiOptionPicker(
                                        context,
                                        title: 'Assigned members',
                                        options: _memberOptions,
                                        selected: _memberIds,
                                        emptyMessage:
                                            'No users assigned to this site',
                                      );
                                      if (picked == null) return;
                                      setState(() {
                                        _memberIds = picked;
                                        _fieldErrors.set('members', null);
                                      });
                                    },
                            ),
                            taskFormHintText(
                              'At least one site member is required for daily progress updates.',
                            ),
                          ],
                        ),
                      ),
                      if (showApprovalOnCreate)
                        TaskFormSection(
                          icon: Icons.check_circle_outline,
                          label: 'Completion approval',
                          isLast: true,
                          child: AppDropdownFormField<int>(
                            initialValue: _approvalSteps.clamp(1, 2),
                            decoration: const InputDecoration(
                              labelText: 'Approval steps',
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 1,
                                child: Text(
                                  'One approval — Coordinator marks complete',
                                ),
                              ),
                              DropdownMenuItem(
                                value: 2,
                                child: Text(
                                  'Two approvals — Ready check, then Final approval',
                                ),
                              ),
                            ],
                            onChanged: (v) {
                              if (v == null) return;
                              setState(() => _approvalSteps = v);
                            },
                          ),
                        ),
                      const SizedBox(height: 80),
                    ],
                  ),
                ),
    );
  }
}

class _StructureLinkTile extends StatelessWidget {
  const _StructureLinkTile({
    required this.label,
    required this.node,
    required this.floorLevel,
    required this.onLevelChanged,
    required this.onRemove,
  });

  final String label;
  final Map<String, dynamic>? node;
  final int? floorLevel;
  final ValueChanged<int?> onLevelChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final isCore = node?['type']?.toString() == 'core';
    return Card(
      margin: const EdgeInsets.only(top: 6),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
            if (isCore) ...[
              const Text('at level', style: TextStyle(fontSize: 12)),
              const SizedBox(width: 6),
              SizedBox(
                width: 64,
                child: TextFormField(
                  initialValue: floorLevel?.toString() ?? '',
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(isDense: true),
                  onChanged: (v) {
                    final n = int.tryParse(v.trim());
                    onLevelChanged(v.trim().isEmpty ? null : n);
                  },
                ),
              ),
            ],
            IconButton(
              icon: const Icon(Icons.close, size: 18),
              onPressed: onRemove,
            ),
          ],
        ),
      ),
    );
  }
}

class _PredecessorEditor extends StatelessWidget {
  const _PredecessorEditor({
    required this.row,
    required this.tasks,
    required this.onChanged,
    required this.onRemove,
  });

  final TaskPredecessorRow row;
  final List<OptionItem> tasks;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  static const _types = [
    ('FS', 'Finish → Start'),
    ('SS', 'Start → Start'),
    ('FF', 'Finish → Finish'),
    ('SF', 'Start → Finish'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        PickerField(
          label: 'Task',
          valueLabel: tasks
                  .where((t) => t.value == row.taskId)
                  .map((t) => t.label)
                  .firstOrNull ??
              '',
          onTap: () async {
            final picked = await showOptionPicker(
              context,
              title: 'Pick task',
              options: tasks,
              selected: row.taskId,
            );
            if (picked == null) return;
            row.taskId = picked.value;
            onChanged();
          },
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: AppDropdownFormField<String>(
                initialValue: row.type,
                decoration: const InputDecoration(labelText: 'Type'),
                items: [
                  for (final t in _types)
                    DropdownMenuItem(value: t.$1, child: Text(t.$2)),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  row.type = v;
                  onChanged();
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextFormField(
                initialValue: '${row.lagDays}',
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Lag days'),
                onChanged: (v) {
                  row.lagDays = int.tryParse(v) ?? 0;
                  onChanged();
                },
              ),
            ),
            IconButton(
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline, color: AppTheme.danger),
            ),
          ],
        ),
      ],
    );
  }
}

class _ResolveDialog extends StatefulWidget {
  const _ResolveDialog({required this.onSearch});

  final Future<Object?> Function(Map<String, dynamic> query) onSearch;

  @override
  State<_ResolveDialog> createState() => _ResolveDialogState();
}

class _ResolveDialogState extends State<_ResolveDialog> {
  final _types = TextEditingController(text: 'unit');
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _category = TextEditingController();
  String? _error;
  bool _busy = false;
  Map<String, List<Map<String, dynamic>>> _groups = const {};
  final _selected = <String>{};

  @override
  void dispose() {
    _types.dispose();
    _from.dispose();
    _to.dispose();
    _category.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final types = _types.text
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    if (types.isEmpty) {
      setState(() => _error = 'Type is required');
      return;
    }
    int? level(String text) {
      final trimmed = text.trim();
      if (trimmed.isEmpty) return null;
      return int.tryParse(trimmed);
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await widget.onSearch({
      'types': types,
      'from_level': level(_from.text),
      'to_level': level(_to.text),
      'category': _category.text.trim(),
    });
    if (!mounted) return;
    if (result is StructureApiError) {
      if (result.isNoAccess || result.isNotFound) {
        Navigator.pop(context);
        return;
      }
      setState(() {
        _busy = false;
        _error = result.message;
        _groups = const {};
      });
      return;
    }
    final nodes = result is List
        ? result
            .whereType<Map>()
            .map((node) => Map<String, dynamic>.from(node))
            .toList()
        : <Map<String, dynamic>>[];
    setState(() {
      _busy = false;
      _groups = groupStructureNodesByParent(nodes);
      _selected
        ..clear()
        ..addAll(nodes.map((node) => idOf(node)).whereType<String>());
    });
  }

  String _groupLabel(List<Map<String, dynamic>> nodes) {
    final label = nodes.isEmpty ? '' : nodes.first['label']?.toString() ?? '';
    final parts =
        label.split(' › ').where((part) => part.trim().isNotEmpty).toList();
    if (parts.length <= 1) return 'Top level';
    return parts.sublist(0, parts.length - 1).join(' › ');
  }

  @override
  Widget build(BuildContext context) {
    final nodes = [for (final group in _groups.values) ...group];
    return AlertDialog(
      title: const Text('Quick pick'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null) Text(_error!),
              TextField(
                controller: _types,
                decoration: const InputDecoration(
                  labelText: 'Types *',
                  hintText: 'floor,unit',
                ),
              ),
              TextField(
                controller: _from,
                keyboardType: const TextInputType.numberWithOptions(signed: true),
                decoration: const InputDecoration(labelText: 'From level'),
              ),
              TextField(
                controller: _to,
                keyboardType: const TextInputType.numberWithOptions(signed: true),
                decoration: const InputDecoration(labelText: 'To level'),
              ),
              TextField(
                controller: _category,
                decoration: const InputDecoration(labelText: 'Category'),
              ),
              const SizedBox(height: 8),
              if (_groups.isEmpty && !_busy) const Text('No matches yet.'),
              for (final entry in _groups.entries) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(_groupLabel(entry.value)),
                ),
                for (final node in entry.value)
                  CheckboxListTile(
                    value: _selected.contains(idOf(node)),
                    onChanged: (checked) {
                      final id = idOf(node);
                      if (id == null) return;
                      setState(() {
                        if (checked == true) {
                          _selected.add(id);
                        } else {
                          _selected.remove(id);
                        }
                      });
                    },
                    title: Text(
                      node['label']?.toString() ??
                          node['name']?.toString() ??
                          'Node',
                    ),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _busy ? null : _search,
          child: Text(_busy ? 'Searching…' : 'Search'),
        ),
        FilledButton(
          onPressed: nodes.isEmpty
              ? null
              : () => Navigator.pop(
                    context,
                    nodes
                        .where((node) => _selected.contains(idOf(node)))
                        .toList(),
                  ),
          child: const Text('Add'),
        ),
      ],
    );
  }
}