import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/utils/client_id.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/providers/auth_provider.dart';
import '../../settings/services/settings_apis.dart';
import '../../settings/utils/permissions.dart';
import '../services/pms_services.dart';
import '../utils/site_user_scope.dart';
import '../utils/task_coordinator_options.dart';
import '../utils/constraints.dart';
import 'project_constraints_screen.dart';
import '../utils/site_access.dart';
import '../utils/pms_constants.dart';
import '../utils/pms_media_upload.dart';
import '../widgets/media_widgets.dart';
import '../widgets/pickers.dart';
import '../widgets/pms_widgets.dart';
import '../utils/comment_mentions.dart';
import '../widgets/comment_body_text.dart';
import '../widgets/comment_mention_field.dart';

String _approvalStepsOf(Map<String, dynamic>? task) {
  final completion = task?['completion'];
  if (completion is Map && completion['required_steps'] != null) {
    return completion['required_steps'].toString();
  }
  return '—';
}

class TaskDetailScreen extends StatefulWidget {
  const TaskDetailScreen({super.key, required this.taskId});

  final String taskId;

  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  bool _loading = true;
  bool _noAccess = false;
  String? _error;
  Map<String, dynamic>? _task;
  List<Map<String, dynamic>> _progress = [];
  List<Map<String, dynamic>> _comments = [];
  final _commentCtrl = TextEditingController();
  bool _mediaBusy = false;
  String? _mediaError;
  List<PendingFile> _pendingMedia = [];
  List<Map<String, dynamic>> _userRows = const [];
  Map<String, dynamic>? _organization;
  bool _commentsLocked = false;
  String? _progressClientId;
  Map<String, dynamic>? _linked;
  int _constraintReload = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _noAccess = false;
    });
    try {
      final api = context.read<PmsServices>();
      final results = await Future.wait([
        api.tasks.getById(widget.taskId),
        api.tasks.getProgress(widget.taskId),
        api.masters.listUsers().catchError((_) => <Map<String, dynamic>>[]),
        api.tasks.listComments(widget.taskId).catchError((_) => <Map<String, dynamic>>[]),
        api.links.fetch('task', widget.taskId).catchError((_) => <String, dynamic>{}),
        context.read<SettingsApis>().getOrganization().catchError((_) => null),
      ]);
      if (!mounted) return;
      final task = results[0] as Map<String, dynamic>;
      final progress = results[1] as dynamic;
      final commentsLocked = await _projectIsArchived(api, task);
      if (!mounted) return;
      setState(() {
        _task = task;
        _progress = progress.items as List<Map<String, dynamic>>;
        _userRows = results[2] as List<Map<String, dynamic>>;
        _organization = results[5] as Map<String, dynamic>?;
        _comments = results[3] as List<Map<String, dynamic>>;
        _linked = results[4] as Map<String, dynamic>;
        _commentsLocked = commentsLocked;
        _constraintReload += 1;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _noAccess = isSiteAccessDenied(e);
        _error = e.message;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  bool _canRaiseConstraint(Map<String, dynamic>? task) {
    final perms = Permissions(context.read<AuthProvider>().user);
    return canRaiseTaskConstraint(
      task,
      userId: context.read<AuthProvider>().user?.id,
      canCreate: perms.can('projectconstraint', 'create'),
      isSuperAdmin: perms.isSuperAdmin,
    );
  }

  void _fail(ApiException e) {
    if (!mounted) return;
    if (presentSiteAccessDenied(context, e, onNoAccess: (message) {
      setState(() {
        _noAccess = true;
        _error = message;
      });
    })) {
      return;
    }
    showPmsSnack(context, e.message, error: true);
  }

  bool _archivedRow(dynamic project) {
    if (project is! Map) return false;
    if (project['status']?.toString() == 'archived') return true;
    final archivedAt = project['archivedAt']?.toString().trim() ?? '';
    return archivedAt.isNotEmpty && archivedAt != 'null';
  }

  Future<bool> _projectIsArchived(PmsServices api, Map<String, dynamic> task) async {
    final project = task['project'];
    if (_archivedRow(project)) return true;
    final id = idOf(project);
    if (id == null) return false;
    try {
      final full = await api.projects.getById(id);
      return _archivedRow(full);
    } catch (_) {
      return false;
    }
  }

  List<MentionUser> _mentionCandidates() {
    final perms = Permissions(context.read<AuthProvider>().user);
    final siteId = resolveEntitySiteId(_task);
    final scoped = filterUsersBySiteAccess(_userRows, siteId);
    final base = perms.isSuperAdmin ? _userRows : scoped;
    final maps = collectMentionCandidateMaps(
      base,
      _task?['coordinator'],
      _task?['assignedMembers'] ?? _task?['assigned_members'],
      _comments.map((c) => c['created_by']),
      _comments.expand((c) => c['mentions'] is List ? c['mentions'] as List : const []),
    );
    return mapsToMentionUsers(maps);
  }

  Future<void> _sendComment() async {
    if (_commentsLocked) {
      showPmsSnack(context, 'Cannot comment on a task in an archived project', error: true);
      return;
    }
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;
    final payload = prepareCommentPayload(text, _mentionCandidates());
    try {
      await context.read<PmsServices>().tasks.addComment(
        widget.taskId,
        payload,
      );
      if (!mounted) return;
      _commentCtrl.clear();
      await _load();
    } on ApiException catch (e) {
      _fail(e);
    }
  }

  Future<void> _logProgress() async {
    final valueCtrl = TextEditingController();
    final remarksCtrl = TextEditingController();
    var files = <PendingFile>[];
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModal) {
            return Padding(
              padding: AppTheme.sheetPadding(ctx),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Log progress',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: valueCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Progress added % *',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: remarksCtrl,
                    decoration: const InputDecoration(labelText: 'Remarks'),
                    maxLines: 2,
                  ),
                  const SizedBox(height: 12),
                  MediaPickerBar(
                    files: files,
                    onChanged: (v) => setModal(() => files = v),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Submit'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    if (ok != true || !mounted) return;
    final added = num.tryParse(valueCtrl.text.trim());
    if (added == null || added <= 0) {
      showPmsSnack(context, 'Enter progress greater than 0', error: true);
      return;
    }
    try {
      final uploadIds = await uploadPendingAsDirect(
        context: context,
        files: files,
        purpose: 'task_media',
        links: {'task': widget.taskId},
      );
      await context.read<PmsServices>().tasks.submitProgress(
            widget.taskId,
            {
              'progress_added': added,
              'client_id': _progressClientId ??= newClientId(),
              if (uploadIds.isNotEmpty) 'upload_ids': uploadIds,
              if (remarksCtrl.text.trim().isNotEmpty)
                'remarks': remarksCtrl.text.trim(),
            },
            files: uploadIds.isEmpty ? files.map((f) => f.toEntry()).toList() : const [],
          );
      if (!mounted) return;
      showPmsSnack(context, 'Progress logged');
      await _load();
    } on ApiException catch (e) {
      _fail(e);
    }
  }

  Future<void> _markComplete() async {
    final remarksCtrl = TextEditingController();
    var files = <PendingFile>[];
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModal) {
            return Padding(
              padding: AppTheme.sheetPadding(ctx),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Mark complete',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: remarksCtrl,
                    decoration: const InputDecoration(labelText: 'Remarks'),
                    maxLines: 3,
                  ),
                  const SizedBox(height: 12),
                  MediaPickerBar(
                    files: files,
                    onChanged: (v) => setModal(() => files = v),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Submit'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<PmsServices>().tasks.markComplete(
            widget.taskId,
            data: {
              if (remarksCtrl.text.trim().isNotEmpty)
                'remarks': remarksCtrl.text.trim(),
            },
            files: files.map((f) => f.toEntry()).toList(),
          );
      if (!mounted) return;
      showPmsSnack(context, 'Completion submitted');
      await _load();
    } on ApiException catch (e) {
      _fail(e);
    }
  }

  Future<void> _editAssignment() async {
    final task = _task;
    if (task == null) return;
    var coordinatorId = idOf(task['coordinator']);
    var coordinatorLabel = labelOf(task['coordinator'], fallback: '');
    var memberIds =
        ((task['assignedMembers'] ?? task['assigned_members']) is List)
            ? ((task['assignedMembers'] ?? task['assigned_members']) as List)
                .map(idOf)
                .whereType<String>()
                .toList()
            : <String>[];
    var memberLabels =
        ((task['assignedMembers'] ?? task['assigned_members']) is List)
            ? ((task['assignedMembers'] ?? task['assigned_members']) as List)
                .map((m) => labelOf(m))
                .toList()
            : <String>[];
    var memberError = '';
    final reasonCtrl = TextEditingController();
    final siteId = resolveEntitySiteId(task);
    List<OptionItem> coordinatorOptions() {
      final keep = <String>[
        if (coordinatorId != null && coordinatorId!.isNotEmpty) coordinatorId!,
      ];
      final scoped = filterUsersBySiteAccess(
        _userRows,
        siteId,
        keepIds: keep,
      );
      final coordinators = filterCoordinatorUsers(scoped, _organization);
      return mapToOptions(coordinators);
    }

    List<OptionItem> memberOptions() {
      return mapToOptions(
        filterUsersBySiteAccess(
          _userRows,
          siteId,
          keepIds: memberIds,
        ),
      );
    }

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModal) {
            return Padding(
              padding: AppTheme.sheetPadding(ctx),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Update assignment',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    PickerField(
                      label: 'Coordinator',
                      valueLabel: coordinatorLabel,
                      onTap: () async {
                        final picked = await showOptionPicker(
                          context,
                          title: 'Coordinator',
                          options: coordinatorOptions(),
                          selected: coordinatorId,
                          emptyMessage:
                              'No eligible coordinators for this site',
                        );
                        if (picked == null) return;
                        setModal(() {
                          coordinatorId = picked.value;
                          coordinatorLabel = picked.label;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    PickerField(
                      label: 'Add member',
                      valueLabel: memberIds.isEmpty ? '' : '${memberIds.length} selected',
                      onTap: () async {
                        final picked = await showOptionPicker(
                          context,
                          title: 'Member',
                          options: memberOptions(),
                          emptyMessage: 'No users assigned to this site',
                        );
                        if (picked == null) return;
                        if (memberIds.contains(picked.value)) return;
                        setModal(() {
                          memberIds = [...memberIds, picked.value];
                          memberLabels = [...memberLabels, picked.label];
                          memberError = '';
                        });
                      },
                    ),
                    if (memberIds.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (var i = 0; i < memberIds.length; i++)
                            InputChip(
                              label: Text(
                                i < memberLabels.length && memberLabels[i].trim().isNotEmpty
                                    ? memberLabels[i]
                                    : 'Member',
                              ),
                              onDeleted: () {
                                if (memberIds.length <= 1) {
                                  setModal(() => memberError = 'Assign at least one member');
                                  return;
                                }
                                setModal(() {
                                  memberIds = [...memberIds]..removeAt(i);
                                  if (i < memberLabels.length) {
                                    memberLabels = [...memberLabels]..removeAt(i);
                                  }
                                  memberError = '';
                                });
                              },
                            ),
                        ],
                      ),
                    ],
                    if (memberError.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(memberError, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: reasonCtrl,
                      decoration: const InputDecoration(labelText: 'Reason'),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () {
                        if (memberIds.isEmpty) {
                          setModal(() => memberError = 'Assign at least one member');
                          return;
                        }
                        Navigator.pop(ctx, true);
                      },
                      child: const Text('Save'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<PmsServices>().tasks.updateAssignment(
        widget.taskId,
        {
          'coordinator': coordinatorId,
          'assignedMembers': memberIds,
          if (reasonCtrl.text.trim().isNotEmpty)
            'reason': reasonCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      showPmsSnack(context, 'Assignment updated');
      await _load();
    } on ApiException catch (e) {
      _fail(e);
    }
  }

  Future<void> _changeStatus() async {
    final current = _task?['status']?.toString();
    final picked = await showOptionPicker(
      context,
      title: 'Set status',
      options: [
        for (final s in PmsConstants.taskSettableStatuses)
          OptionItem(value: s.$1, label: s.$2),
        if (current != 'completed')
          const OptionItem(value: 'completed', label: 'Complete'),
      ],
      selected: current,
    );
    if (picked == null || !mounted) return;
    if (picked.value == 'completed') {
      final progress = _asNum(_task?['current_progress'] ?? 0);
      if (progress < 100) {
        showPmsSnack(context, 'Task is not at 100% yet', error: true);
        return;
      }
      await _markComplete();
      return;
    }
    try {
      await context
          .read<PmsServices>()
          .tasks
          .update(widget.taskId, {'status': picked.value});
      if (!mounted) return;
      showPmsSnack(context, 'Status updated');
      await _load();
    } on ApiException catch (e) {
      _fail(e);
    }
  }

  Future<void> _uploadMedia() async {
    if (_pendingMedia.isEmpty) {
      showPmsSnack(context, 'Select files first', error: true);
      return;
    }
    setState(() {
      _mediaBusy = true;
      _mediaError = null;
    });
    try {
      final uploadIds = await uploadPendingAsDirect(
        context: context,
        files: _pendingMedia,
        purpose: 'task_media',
        links: {'task': widget.taskId},
      );
      await context.read<PmsServices>().tasks.addMedia(
            widget.taskId,
            payload: uploadIds.isNotEmpty ? {'upload_ids': uploadIds} : null,
            files: uploadIds.isEmpty ? _pendingMedia.map((f) => f.toEntry()).toList() : const [],
          );
      if (!mounted) return;
      showPmsSnack(context, 'Media uploaded');
      setState(() => _pendingMedia = []);
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (presentSiteAccessDenied(context, e, onNoAccess: (message) {
        setState(() {
          _noAccess = true;
          _error = message;
        });
      })) {
        return;
      }
      setState(() => _mediaError = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _mediaError = 'Upload failed. Check the connection and tap Retry.');
      }
    } finally {
      if (mounted) setState(() => _mediaBusy = false);
    }
  }

  Future<void> _removeMedia(String type, String url) async {
    setState(() => _mediaBusy = true);
    try {
      await context.read<PmsServices>().tasks.removeMedia(
            widget.taskId,
            {'type': type, 'url': url},
          );
      if (!mounted) return;
      showPmsSnack(context, 'Media removed');
      await _load();
    } on ApiException catch (e) {
      _fail(e);
    } finally {
      if (mounted) setState(() => _mediaBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final task = _task;
    final progress = _asNum(task?['current_progress'] ?? 0);
    final at100 = progress >= 100;
    final canComplete = at100 &&
        task?['status']?.toString() != 'completed' &&
        task?['completion']?['status']?.toString() != 'pending';

    final completion = task?['completion'] is Map
        ? Map<String, dynamic>.from(task!['completion'] as Map)
        : <String, dynamic>{};
    final isStep1Revise = completion['status']?.toString() == 'revise' &&
        ((completion['current_level'] as num?)?.toInt() ?? 0) < 1;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          task?['title']?.toString() ?? 'Task',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Add sub-task',
            onPressed: () async {
              final projectId = idOf(task?['project']);
              final q = <String, String>{
                'parent': widget.taskId,
                if (projectId != null && projectId.isNotEmpty)
                  'project': projectId,
              };
              final uri = Uri(
                path: '/pms/tasks/new',
                queryParameters: q,
              );
              final created = await context.push<bool>(uri.toString());
              if (created == true && mounted) _load();
            },
            icon: const Icon(Icons.account_tree_outlined),
          ),
          IconButton(
            tooltip: 'Edit',
            onPressed: () async {
              final updated =
                  await context.push<bool>('/pms/tasks/${widget.taskId}/edit');
              if (updated == true && mounted) _load();
            },
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _noAccess
              ? NoAccessNotice(
                  message: _error ?? 'You are not assigned to this task\'s site',
                  onRetry: _load,
                )
              : _error != null
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: ErrorBanner(message: _error!, onRetry: _load),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: AppTheme.formPadding,
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  StatusChip(status: task?['status']?.toString()),
                                  const SizedBox(width: 8),
                                  PriorityChip(
                                    priority: task?['priority']?.toString(),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '$progress%',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 18,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(task?['description']?.toString() ?? ''),
                              const SizedBox(height: 12),
                              if (task?['expected_progress'] is num)
                                Text(
                                  'Plan progress today: ${task!['expected_progress']}%',
                                  style: const TextStyle(color: AppTheme.muted),
                                ),
                              if (task?['delayed_by_days'] is num && (task!['delayed_by_days'] as num) > 0)
                                Text(
                                  'Delayed by ${task['delayed_by_days']} days',
                                  style: const TextStyle(color: AppTheme.danger, fontWeight: FontWeight.w600),
                                ),
                              if (task?['actual_start'] != null || task?['actual_end'] != null)
                                Text(
                                  'Actual: ${formatDate(task?['actual_start'])} → ${formatDate(task?['actual_end'])}',
                                  style: const TextStyle(color: AppTheme.muted),
                                ),
                              const SizedBox(height: 8),
                              Text(
                                'Project: ${labelOf(task?['project'])}',
                                style: const TextStyle(color: AppTheme.muted),
                              ),
                              Text(
                                'Start: ${formatDate(task?['start_date'])} · Due: ${formatDate(task?['due_date'])}',
                                style: const TextStyle(color: AppTheme.muted),
                              ),
                              Text(
                                'Coordinator: ${labelOf(task?['coordinator'])}',
                                style: const TextStyle(color: AppTheme.muted),
                              ),
                              Text(
                                'Location: ${labelOf(task?['location'])}',
                                style: const TextStyle(color: AppTheme.muted),
                              ),
                              Text(
                                'Contractor: ${labelOf(task?['contractor'])}',
                                style: const TextStyle(color: AppTheme.muted),
                              ),
                              Text(
                                'Sequence: ${task?['sequence'] ?? '—'} · Duration: ${task?['duration_days'] ?? '—'} days',
                                style: const TextStyle(color: AppTheme.muted),
                              ),
                              Text(
                                'Approval steps: ${_approvalStepsOf(task)}',
                                style: const TextStyle(color: AppTheme.muted),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (completion['status']?.toString() == 'revise') ...[
                        const SizedBox(height: 12),
                        Card(
                          color: Colors.orange.shade50,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Sent back for revision',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                if (completion['remarks'] != null &&
                                    completion['remarks'].toString().trim().isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(completion['remarks'].toString()),
                                  ),
                                if (completion['revised_at'] != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      'Revised ${formatDateTime(completion['revised_at'])}',
                                      style: const TextStyle(
                                        color: AppTheme.muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonal(
                            onPressed: _logProgress,
                            child: const Text('Log progress'),
                          ),
                          if (canComplete)
                            FilledButton(
                              onPressed: _markComplete,
                              child: const Text('Mark complete'),
                            ),
                          if (isStep1Revise)
                            FilledButton(
                              onPressed: () async {
                                try {
                                  await context.read<PmsServices>().tasks.resubmitCompletion(
                                        widget.taskId,
                                        data: const {},
                                      );
                                  if (!mounted) return;
                                  showPmsSnack(context, 'Resubmitted for approval');
                                  await _load();
                                } on ApiException catch (e) {
                                  _fail(e);
                                }
                              },
                              child: const Text('Resubmit'),
                            ),
                          OutlinedButton(
                            onPressed: _editAssignment,
                            child: const Text('Assignment'),
                          ),
                          OutlinedButton(
                            onPressed: _changeStatus,
                            child: const Text('Edit status'),
                          ),
                          if (_canRaiseConstraint(task))
                            OutlinedButton.icon(
                              onPressed: () async {
                                final raised = await showRaiseConstraintSheet(context, task!);
                                if (raised && mounted) {
                                  setState(() => _constraintReload += 1);
                                }
                              },
                              icon: const Icon(Icons.report_gmailerrorred_outlined, size: 18),
                              label: const Text('Raise constraint'),
                            ),
                        ],
                      ),
                      if (_linked != null && _linked!.isNotEmpty) ...[
                        const Text(
                          'Linked records',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                        ),
                        const SizedBox(height: 8),
                        for (final entry in _linked!.entries)
                          if (entry.value is List && (entry.value as List).isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Text(
                                '${entry.key}: ${(entry.value as List).length} linked',
                                style: const TextStyle(color: AppTheme.muted),
                              ),
                            ),
                        const SizedBox(height: 12),
                      ],
                      const Text(
                        'Progress history',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (_progress.isEmpty)
                        const Text(
                          'No progress entries yet',
                          style: TextStyle(color: AppTheme.muted),
                        )
                      else
                        ..._progress.map(
                          (row) => Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              title: Text(
                                '+${row['progress_added'] ?? row['progress'] ?? 0}%',
                              ),
                              subtitle: Text(
                                [
                                  labelOf(row['created_by'] ?? row['user']),
                                  formatDateTime(
                                    row['createdAt'] ?? row['created_at'],
                                  ),
                                  if (row['remarks'] != null)
                                    row['remarks'].toString(),
                                ].where((s) => s.isNotEmpty && s != '—').join(' · '),
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                      const Text(
                        'Comments',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (_comments.isEmpty)
                        const Text('No comments yet', style: TextStyle(color: AppTheme.muted))
                      else
                        ..._comments.map(
                          (row) {
                            final body = row['body']?.toString() ??
                                row['comment']?.toString() ??
                                row['text']?.toString() ??
                                '';
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: body.isEmpty
                                  ? const Text('—')
                                  : CommentBodyText(
                                      body: body,
                                      users: _mentionCandidates(),
                                    ),
                              subtitle: Text(
                                '${labelOf(row['created_by'] ?? row['user'])} · ${formatDateTime(row['createdAt'])}',
                              ),
                            );
                          },
                        ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: CommentMentionField(
                              controller: _commentCtrl,
                              users: _mentionCandidates(),
                              enabled: !_commentsLocked,
                              hintText: _commentsLocked
                                  ? 'Project is archived'
                                  : 'Write a comment… Use @ to mention someone',
                            ),
                          ),
                          IconButton(
                            onPressed: _commentsLocked ? null : _sendComment,
                            icon: const Icon(Icons.send),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Media',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (_mediaError != null)
                        ErrorBanner(
                          message: _mediaError!,
                          onRetry: _mediaBusy ? null : _uploadMedia,
                        ),
                      MediaPickerBar(
                        files: _pendingMedia,
                        onChanged: (v) => setState(() => _pendingMedia = v),
                      ),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: _mediaBusy ? null : _uploadMedia,
                        child: const Text('Upload media'),
                      ),
                      MediaListPanel(
                        entity: task ?? const {},
                        onRemove: _removeMedia,
                        busy: _mediaBusy,
                      ),
                      if (idOf(task?['project']) != null) ...[
                        const SizedBox(height: 20),
                        ProjectConstraintsPanel(
                          projectId: idOf(task?['project'])!,
                          taskId: widget.taskId,
                          embedded: true,
                          reloadToken: _constraintReload,
                        ),
                      ],
                    ],
                  ),
                ),
    );
  }
}

num _asNum(dynamic value) {
  if (value is num) return value;
  return num.tryParse('$value') ?? 0;
}
