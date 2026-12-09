import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/motion.dart';
import '../../auth/providers/auth_provider.dart';
import '../../org/org_session.dart';
import '../../settings/utils/permissions.dart';
import '../services/pms_services.dart';
import '../widgets/media_widgets.dart';
import '../utils/site_access.dart';
import '../utils/project_detail_tabs.dart';
import '../utils/structure_access.dart';
import '../utils/comment_mentions.dart';
import '../utils/site_user_scope.dart';
import '../widgets/comment_mention_field.dart';
import 'project_constraints_screen.dart';
import '../widgets/pms_widgets.dart';
import '../widgets/project_activity_panel.dart';
import 'progress_model_screen.dart';
import 'structure_tab.dart';
import 'tasks_list_screen.dart';
import '../widgets/project_timeline_with_forecast.dart';
import '../utils/project_task_navigation.dart';
import '../widgets/project_overview_tab.dart';
import '../widgets/project_kanban_panel.dart';
import '../utils/project_activity_access.dart';
import '../widgets/project_comments_section.dart';
import '../utils/place_filter.dart';

class ProjectDetailScreen extends StatefulWidget {
  const ProjectDetailScreen({
    super.key,
    required this.projectId,
    this.initialTab = '',
    this.openConstraintId = '',
  });

  final String projectId;
  final String initialTab;
  final String openConstraintId;

  @override
  State<ProjectDetailScreen> createState() => _ProjectDetailScreenState();
}

class _ProjectDetailScreenState extends State<ProjectDetailScreen>
    with TickerProviderStateMixin {
  TabController? _tabs;
  bool _loading = true;
  bool _noAccess = false;
  String? _error;
  Map<String, dynamic>? _overview;
  Map<String, dynamic>? _project;
  Map<String, dynamic>? _timeline;
  Map<String, dynamic>? _scheduleForecast;
  bool _forecastLoading = false;
  String? _forecastBusy;
  Map<String, dynamic>? _board;
  TaskPlaceFilter _placeFilter = TaskPlaceFilter.empty;
  Map<String, dynamic>? _criticalPath;
  Map<String, dynamic>? _baselineVariance;
  String? _ganttTabError;
  bool _ganttTabBusy = false;
  bool _mediaBusy = false;
  String? _mediaError;
  List<PendingFile> _pendingMedia = [];
  List<Map<String, dynamic>> _comments = [];
  List<Map<String, dynamic>> _mentionUserRows = const [];
  String? _commentsError;
  bool _commentBusy = false;
  List<Map<String, dynamic>> _historyRows = [];
  bool _historyLoading = false;
  String? _historyError;
  final _commentCtrl = TextEditingController();
  Map<String, dynamic>? _importPreview;
  bool _importing = false;
  final _jsonCtrl = TextEditingController();
  int _taskPaneRevision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadCore());
  }

  void _handleTab() {
    final tabs = _tabs;
    if (tabs == null || tabs.indexIsChanging) return;
    setState(() {});
    _onTab(tabs.index);
  }

  bool _canAddTask() {
    final org = context.read<OrgSession>();
    final perms = Permissions(context.read<AuthProvider>().user);
    final archived = _project?['status']?.toString() == 'archived';
    return projectTasksTabEnabled(org, perms) &&
        (perms.can('task', 'create') || perms.isSuperAdmin) &&
        !archived;
  }

  bool _showAddTaskFab() {
    if (!_canAddTask()) return false;
    final kinds = _currentTabs();
    final index = _tabs?.index ?? 0;
    if (index < 0 || index >= kinds.length) return false;
    final kind = kinds[index];
    return kind == ProjectDetailTab.taskList || kind == ProjectDetailTab.kanban;
  }

  Future<void> _openAddTask() async {
    final created = await openNewProjectTask(context, widget.projectId);
    if (created != true || !mounted) return;
    setState(() => _taskPaneRevision++);
    await _loadCore();
  }

  void _openTaskListTab() {
    final i = indexOfProjectDetailTab(_currentTabs(), ProjectDetailTab.taskList);
    if (i == null || _tabs == null) return;
    _tabs!.animateTo(i);
  }

  bool _showStructure() {
    final org = context.read<OrgSession>();
    final perms = Permissions(context.read<AuthProvider>().user);
    return showStructureEditor(org, perms);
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

  List<ProjectDetailTab> _currentTabs() {
    final archived = _project?['status']?.toString() == 'archived';
    return visibleProjectDetailTabs(
      org: context.read<OrgSession>(),
      perms: Permissions(context.read<AuthProvider>().user),
      archived: archived,
    );
  }

  void _syncTabs() {
    final length = _currentTabs().length;
    final current = _tabs;
    if (current != null && current.length == length) return;
    final index = current == null ? 0 : current.index.clamp(0, length - 1);
    current?.removeListener(_handleTab);
    current?.dispose();
    final next = TabController(length: length, vsync: this, initialIndex: index);
    next.addListener(_handleTab);
    _tabs = next;
    _openInitialTab(next);
  }

  bool _openedInitialTab = false;

  void _openInitialTab(TabController controller) {
    if (_openedInitialTab || widget.initialTab != 'constraints') return;
    final index = indexOfProjectDetailTab(
      _currentTabs(),
      ProjectDetailTab.constraints,
    );
    if (index == null || index >= controller.length) return;
    _openedInitialTab = true;
    if (controller.index == index) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _tabs != controller || index >= controller.length) return;
      controller.index = index;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTabs();
  }

  @override
  void dispose() {
    _tabs?.removeListener(_handleTab);
    _tabs?.dispose();
    _commentCtrl.dispose();
    _jsonCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCore() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<PmsServices>();
      final results = await Future.wait([
        api.dashboard.pmsProject(widget.projectId),
        api.projects.getById(widget.projectId),
        api.masters.listUsers().catchError((_) => <Map<String, dynamic>>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _overview = results[0] as Map<String, dynamic>;
        _project = results[1] as Map<String, dynamic>;
        _mentionUserRows = results[2] as List<Map<String, dynamic>>;
        _loading = false;
        _noAccess = false;
        _error = null;
      });
      await _onTab(_tabs!.index);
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

  Future<void> _onTab(int index) async {
    final kinds = _currentTabs();
    if (index < 0 || index >= kinds.length) return;
    final kind = kinds[index];
    final api = context.read<PmsServices>();
    try {
      if (kind == ProjectDetailTab.overview) {
        await _loadComments();
      } else if (kind == ProjectDetailTab.gantt) {
        await _loadGanttTab(api);
      } else if (kind == ProjectDetailTab.kanban) {
        await _loadKanbanTab(api);
      }
    } on ApiException catch (e) {
      _fail(e);
    }
  }

  Future<void> _reloadTab(ProjectDetailTab kind) async {
    final index = indexOfProjectDetailTab(_currentTabs(), kind);
    if (index != null) await _onTab(index);
  }

  Future<void> _loadGanttTab(PmsServices api) async {
    setState(() {
      _ganttTabBusy = true;
      _ganttTabError = null;
    });
    try {
      final query = placeFilterQuery(_placeFilter);
      final timeline = await api.projects.getTaskTimeline(
        widget.projectId,
        placeFilter: query.isEmpty ? null : query,
      );
      Map<String, dynamic>? critical;
      Map<String, dynamic>? variance;
      try {
        critical = await api.projects.getCriticalPath(widget.projectId);
      } on ApiException {
        critical = null;
      }
      try {
        variance = await api.projects.baselineVariance(widget.projectId);
      } on ApiException {
        variance = null;
      }
      if (!mounted) return;
      setState(() {
        _timeline = timeline;
        _criticalPath = critical;
        _baselineVariance = variance;
        _ganttTabBusy = false;
      });
      await _loadScheduleForecast();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _ganttTabBusy = false;
        _ganttTabError = e.message;
      });
    }
  }

  Future<void> _loadKanbanTab(PmsServices api) async {
    final board = await api.tasks.board(projectId: widget.projectId);
    if (mounted) setState(() => _board = board);
  }

  Future<void> _onPlaceFilterChanged(TaskPlaceFilter next) async {
    setState(() => _placeFilter = next);
    final kinds = _currentTabs();
    final index = _tabs?.index ?? 0;
    if (index < 0 || index >= kinds.length) return;
    final kind = kinds[index];
    if (kind != ProjectDetailTab.gantt) return;
    final api = context.read<PmsServices>();
    try {
      await _loadGanttTab(api);
    } on ApiException catch (e) {
      _fail(e);
    }
  }

  Future<void> _takeBaseline() async {
    try {
      await context.read<PmsServices>().projects.takeBaseline(widget.projectId);
      if (!mounted) return;
      showPmsSnack(context, 'Schedule baseline taken');
      final variance =
          await context.read<PmsServices>().projects.baselineVariance(widget.projectId);
      if (mounted) setState(() => _baselineVariance = variance);
    } on ApiException catch (e) {
      _fail(e);
    }
  }

  Future<void> _loadScheduleForecast() async {
    setState(() => _forecastLoading = true);
    try {
      final data =
          await context.read<PmsServices>().projects.getScheduleForecast(widget.projectId);
      if (!mounted) return;
      setState(() {
        _scheduleForecast = data;
        _forecastLoading = false;
      });
    } on ApiException {
      if (!mounted) return;
      setState(() => _forecastLoading = false);
    } catch (_) {
      if (mounted) setState(() => _forecastLoading = false);
    }
  }

  Future<void> _refreshScheduleEstimates() async {
    setState(() => _forecastBusy = 'refresh');
    try {
      final data = await context
          .read<PmsServices>()
          .projects
          .refreshScheduleEstimates(widget.projectId);
      if (!mounted) return;
      setState(() {
        _scheduleForecast = data;
        _forecastBusy = null;
      });
      final timeline = await context.read<PmsServices>().projects.getTaskTimeline(
            widget.projectId,
            placeFilter: placeFilterQuery(_placeFilter),
          );
      if (mounted) setState(() => _timeline = timeline);
      if (mounted) showPmsSnack(context, 'Schedule estimates refreshed');
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _forecastBusy = null);
        _fail(e);
      }
    }
  }

  Future<void> _acceptScheduleEstimates(List<String> taskIds, void Function() clear) async {
    if (taskIds.isEmpty) return;
    setState(() => _forecastBusy = 'accept');
    try {
      final data = await context.read<PmsServices>().projects.acceptScheduleEstimates(
            widget.projectId,
            {'task_ids': taskIds},
          );
      if (!mounted) return;
      setState(() {
        _scheduleForecast = data;
        _forecastBusy = null;
      });
      clear();
      final timeline = await context.read<PmsServices>().projects.getTaskTimeline(
            widget.projectId,
            placeFilter: placeFilterQuery(_placeFilter),
          );
      if (mounted) setState(() => _timeline = timeline);
      if (mounted) showPmsSnack(context, 'Accepted ${taskIds.length} estimate(s) into plan');
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _forecastBusy = null);
        _fail(e);
      }
    }
  }

  Future<void> _loadComments() async {
    try {
      final rows = await context.read<PmsServices>().projects.listComments(widget.projectId);
      if (!mounted) return;
      setState(() {
        _comments = rows;
        _commentsError = null;
      });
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
      setState(() => _commentsError = e.message);
    }
  }

  Future<void> _loadHistory() async {
    setState(() {
      _historyLoading = true;
      _historyError = null;
    });
    try {
      final rows = await context
          .read<PmsServices>()
          .projects
          .getAudit(widget.projectId, limit: 100);
      if (!mounted) return;
      setState(() {
        _historyRows = rows;
        _historyLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _historyLoading = false;
        _historyError = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _historyLoading = false;
        _historyError = e.toString();
      });
    }
  }

  void _onActivitySubTab(int index) {
    if (index == 2 && !_historyLoading && _historyRows.isEmpty && _historyError == null) {
      _loadHistory();
    }
  }

  bool _ownsComment(Map<String, dynamic> row) {
    final me = context.read<AuthProvider>().user?.id;
    if (me == null || me.isEmpty) return false;
    return idOf(row['created_by']) == me;
  }

  bool _canManageComment(Map<String, dynamic> row) {
    if (Permissions(context.read<AuthProvider>().user).isSuperAdmin) {
      return true;
    }
    return _ownsComment(row);
  }

  ProjectActivityAccess _activityAccess() {
    return ProjectActivityAccess.evaluate(
      _project,
      context.read<AuthProvider>().user,
    );
  }

  List<MentionUser> _mentionCandidates() {
    final perms = Permissions(context.read<AuthProvider>().user);
    final siteId = resolveEntitySiteId(_project);
    List<Map<String, dynamic>> base;
    if (perms.isSuperAdmin) {
      base = _mentionUserRows;
    } else if (siteId != null && siteId.isNotEmpty) {
      base = filterUsersBySiteAccess(_mentionUserRows, siteId);
    } else {
      final assignees = collectProjectAssigneeIds(_project).toSet();
      base = _mentionUserRows
          .where((u) {
            final id = idOf(u);
            return id != null && assignees.contains(id);
          })
          .toList();
    }
    final site = _project?['site'];
    final maps = collectMentionCandidateMaps(
      base,
      _project?['project_manager'],
      _project?['project_lead'],
      _project?['default_coordinator'],
      _project?['created_by'],
      site is Map ? site['project_manager'] : null,
      site is Map ? site['project_director'] : null,
      _comments.map((c) => c['created_by']),
      _comments.expand((c) => c['mentions'] is List ? c['mentions'] as List : const []),
    );
    return mapsToMentionUsers(maps);
  }

  String _authInitial() {
    final user = context.read<AuthProvider>().user;
    final name = user?.name.trim() ?? '';
    if (name.isNotEmpty) return name[0].toUpperCase();
    final email = user?.email.trim() ?? '';
    if (email.isNotEmpty) return email[0].toUpperCase();
    return '?';
  }

  Future<void> _sendComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) {
      showPmsSnack(context, 'Enter a comment', error: true);
      return;
    }
    final payload = prepareCommentPayload(text, _mentionCandidates());
    setState(() => _commentBusy = true);
    try {
      await context.read<PmsServices>().projects.addComment(widget.projectId, payload);
      if (!mounted) return;
      _commentCtrl.clear();
      await _loadComments();
    } on ApiException catch (e) {
      _fail(e);
    } finally {
      if (mounted) setState(() => _commentBusy = false);
    }
  }

  Future<void> _editComment(Map<String, dynamic> row) async {
    final id = idOf(row);
    if (id == null) return;
    final mentionUsers = _mentionCandidates();
    final ctrl = TextEditingController(
      text: decodeMentionPlainText(row['body']?.toString() ?? ''),
    );
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit comment'),
        content: SingleChildScrollView(
          child: CommentMentionField(
            controller: ctrl,
            users: mentionUsers,
            autofocus: true,
            minLines: 2,
            maxLines: 6,
            hintText: 'Comment — use @ to mention',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    ctrl.dispose();
    if (saved == null || !mounted) return;
    final hasPhotos = row['photos'] is List && (row['photos'] as List).isNotEmpty;
    if (saved.isEmpty && !hasPhotos) {
      showPmsSnack(context, 'Comment text is required', error: true);
      return;
    }
    setState(() => _commentBusy = true);
    try {
      final payload = prepareCommentPayload(saved, mentionUsers);
      await context.read<PmsServices>().projects.updateComment(widget.projectId, id, payload);
      if (!mounted) return;
      await _loadComments();
    } on ApiException catch (e) {
      _fail(e);
    } finally {
      if (mounted) setState(() => _commentBusy = false);
    }
  }

  Future<void> _deleteComment(Map<String, dynamic> row) async {
    final id = idOf(row);
    if (id == null) return;
    final ok = await confirmAction(
      context,
      title: 'Delete comment?',
      message: 'This comment will be removed.',
      confirmLabel: 'Delete',
    );
    if (!ok || !mounted) return;
    setState(() => _commentBusy = true);
    try {
      await context.read<PmsServices>().projects.deleteComment(widget.projectId, id);
      if (!mounted) return;
      await _loadComments();
    } on ApiException catch (e) {
      _fail(e);
    } finally {
      if (mounted) setState(() => _commentBusy = false);
    }
  }

  Future<void> _uploadMedia() async {
    if (_pendingMedia.isEmpty) {
      showPmsSnack(context, 'Select files to upload', error: true);
      return;
    }
    setState(() {
      _mediaBusy = true;
      _mediaError = null;
    });
    try {
      await context.read<PmsServices>().projects.update(
            widget.projectId,
            {'reason': 'Media upload'},
            files: _pendingMedia.map((f) => f.toEntry()).toList(),
          );
      if (!mounted) return;
      showPmsSnack(context, 'Media uploaded');
      setState(() => _pendingMedia = []);
      final project =
          await context.read<PmsServices>().projects.getById(widget.projectId);
      if (mounted) setState(() => _project = project);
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
      await context.read<PmsServices>().projects.removeMedia(
            widget.projectId,
            {'type': type, 'url': url},
          );
      if (!mounted) return;
      showPmsSnack(context, 'Media removed');
      final project =
          await context.read<PmsServices>().projects.getById(widget.projectId);
      if (mounted) setState(() => _project = project);
    } on ApiException catch (e) {
      _fail(e);
    } finally {
      if (mounted) setState(() => _mediaBusy = false);
    }
  }

  Future<File> _writeTempBytes(List<int> bytes, String filename) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$filename');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<void> _exportTasks() async {
    try {
      final bytes =
          await context.read<PmsServices>().projects.exportTasks(widget.projectId);
      final file = await _writeTempBytes(bytes, 'project_tasks_export.xlsx');
      if (!mounted) return;
      await Share.shareXFiles([XFile(file.path)], text: 'Project tasks export');
    } on ApiException catch (e) {
      _fail(e);
    }
  }

  Future<void> _downloadImportTemplate() async {
    try {
      final bytes = await context
          .read<PmsServices>()
          .projects
          .downloadImportTemplate(widget.projectId);
      final file = await _writeTempBytes(bytes, 'task_import_template.xlsx');
      if (!mounted) return;
      await Share.shareXFiles([XFile(file.path)], text: 'Task import template');
    } on ApiException catch (e) {
      _fail(e);
    }
  }

  Future<void> _pickImportFile({required bool dryRun}) async {
    final files = await pickPmsFiles(allowMultiple: false);
    if (files.isEmpty || !mounted) return;
    setState(() => _importing = true);
    try {
      final entry = MultipartFileEntry(
        bytes: files.first.bytes,
        filename: files.first.filename,
        contentType: files.first.contentType,
      );
      final preview = await context.read<PmsServices>().projects.importFile(
            widget.projectId,
            entry,
            dryRun: dryRun,
          );
      if (!mounted) return;
      setState(() => _importPreview = preview);
      showPmsSnack(
        context,
        dryRun ? 'Preview ready — review then commit' : 'Import applied',
      );
    } on ApiException catch (e) {
      _fail(e);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _jsonImportPreview() async {
    try {
      final decoded = jsonDecode(_jsonCtrl.text);
      final payload = decoded is Map<String, dynamic>
          ? decoded
          : decoded is List
              ? {'rows': decoded}
              : <String, dynamic>{};
      setState(() => _importing = true);
      final preview = await context.read<PmsServices>().projects.importJson(
            widget.projectId,
            payload,
            dryRun: true,
          );
      if (!mounted) return;
      setState(() => _importPreview = preview);
      showPmsSnack(context, 'JSON preview ready');
    } on FormatException {
      showPmsSnack(context, 'Invalid JSON', error: true);
    } on ApiException catch (e) {
      _fail(e);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _commitImport() async {
    final tree = _importPreview?['tree'];
    if (tree == null) {
      showPmsSnack(context, 'No preview tree to commit', error: true);
      return;
    }
    setState(() => _importing = true);
    try {
      await context.read<PmsServices>().projects.commitImport(
            widget.projectId,
            {'tree': tree, 'dryRun': false},
          );
      if (!mounted) return;
      showPmsSnack(context, 'Tasks imported');
      setState(() => _importPreview = null);
      final taskIdx = indexOfProjectDetailTab(_currentTabs(), ProjectDetailTab.taskList);
      if (taskIdx != null) {
        _tabs?.index = taskIdx;
        await _onTab(taskIdx);
      }
    } on ApiException catch (e) {
      _fail(e);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _saveAsTemplate() async {
    final nameCtrl = TextEditingController(
      text: '${_project?['project_name'] ?? 'Project'} template',
    );
    final descCtrl = TextEditingController();
    String? nameError;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Save as template'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  labelText: 'Template name *',
                  errorText: nameError,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                decoration: const InputDecoration(labelText: 'Description'),
                maxLines: 2,
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().length < 2) {
                  setLocal(() => nameError = 'Template name is required');
                  showPmsSnack(context, 'Template name is required', error: true);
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
    if (ok != true || !mounted) return;
    final name = nameCtrl.text.trim();
    try {
      await context.read<PmsServices>().projects.saveAsTemplate(
        widget.projectId,
        {
          'name': name,
          if (descCtrl.text.trim().isNotEmpty) 'description': descCtrl.text.trim(),
          'scope': 'organization',
        },
      );
      if (!mounted) return;
      await showSavedConfirmation(context, 'Template created from project');
    } on ApiException catch (e) {
      _fail(e);
    }
  }

  Future<void> _showAudit() async {
    try {
      final rows = await context
          .read<PmsServices>()
          .projects
          .getAudit(widget.projectId);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.7,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Audit log',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
                Expanded(
                  child: rows.isEmpty
                      ? const EmptyState(message: 'No audit entries')
                      : ListView.separated(
                          itemCount: rows.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final row = rows[i];
                            return ListTile(
                              title: Text(
                                row['action']?.toString() ??
                                    row['event']?.toString() ??
                                    'Change',
                              ),
                              subtitle: Text(
                                [
                                  labelOf(row['actor'] ?? row['user']),
                                  formatDateTime(
                                    row['createdAt'] ?? row['timestamp'],
                                  ),
                                  if (row['reason'] != null) row['reason'].toString(),
                                ].where((s) => s.isNotEmpty && s != '—').join(' · '),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      );
    } on ApiException catch (e) {
      _fail(e);
    }
  }

  Future<void> _changeBoardTaskStatus(
    Map<String, dynamic> task,
    String status,
  ) async {
    final id = idOf(task);
    if (id == null) return;
    try {
      await context.read<PmsServices>().tasks.update(id, {'status': status});
      if (!mounted) return;
      showPmsSnack(context, 'Status updated');
      await _reloadTab(ProjectDetailTab.kanban);
    } on ApiException catch (e) {
      _fail(e);
    }
  }

  Future<void> _archive({required bool archive}) async {
    final name = _project?['project_name']?.toString() ?? 'this project';
    final ok = await confirmAction(
      context,
      title: archive ? 'Archive project?' : 'Unarchive project?',
      message: name,
      confirmLabel: archive ? 'Archive' : 'Unarchive',
    );
    if (!ok || !mounted) return;
    try {
      final api = context.read<PmsServices>().projects;
      if (archive) {
        await api.archive(widget.projectId);
      } else {
        await api.unarchive(widget.projectId);
      }
      if (!mounted) return;
      showPmsSnack(context, archive ? 'Project archived' : 'Project restored');
      await _loadCore();
    } on ApiException catch (e) {
      _fail(e);
    }
  }

  Future<void> _deleteProject() async {
    final name = _project?['project_name']?.toString() ?? 'this project';
    final ok = await confirmAction(
      context,
      title: 'Delete project?',
      message: '$name cannot be undone.',
      confirmLabel: 'Delete',
    );
    if (!ok || !mounted) return;
    try {
      await context.read<PmsServices>().projects.delete(widget.projectId);
      if (!mounted) return;
      showPmsSnack(context, 'Project deleted');
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/pms/projects');
      }
    } on ApiException catch (e) {
      _fail(e);
    }
  }

  Widget _buildTabPane(
    ProjectDetailTab kind, {
    required Map<String, dynamic>? project,
    required bool showStructure,
    required bool canCreateStructure,
    required int? progressIndex,
    required int? structureIndex,
  }) {
    final archived = project?['status']?.toString() == 'archived';
    switch (kind) {
      case ProjectDetailTab.overview:
        return ProjectOverviewTab(
          projectId: widget.projectId,
          project: project,
          overview: _overview,
          onOpenTaskList: projectTasksTabEnabled(
                context.read<OrgSession>(),
                Permissions(context.read<AuthProvider>().user),
              )
              ? _openTaskListTab
              : null,
          activity: ProjectActivityPanel(
            commentsCount: _comments.length,
            onSubTabChanged: _onActivitySubTab,
            commentsChild: Builder(
              builder: (ctx) {
                final access = _activityAccess();
                return ProjectCommentsSection(
                  comments: _comments,
                  mentionUsers: _mentionCandidates(),
                  controller: _commentCtrl,
                  busy: _commentBusy,
                  canComment: access.canContribute && !archived,
                  restrictedMessage: archived
                      ? projectActivityRestrictedMessage(
                          ProjectActivityBlockReason.archived,
                        )
                      : projectActivityRestrictedMessage(access.reason),
                  authInitial: _authInitial(),
                  error: _commentsError,
                  onRetry: _loadComments,
                  owns: _canManageComment,
                  onSend: _sendComment,
                  onEdit: _editComment,
                  onDelete: _deleteComment,
                );
              },
            ),
            galleryChild: _MediaTab(
              project: project ?? const {},
              pending: _pendingMedia,
              busy: _mediaBusy,
              error: _mediaError,
              onPendingChanged: (v) => setState(() => _pendingMedia = v),
              onUpload: _uploadMedia,
              onRemove: _removeMedia,
            ),
            historyChild: _ActivityHistoryTab(
              rows: _historyRows,
              loading: _historyLoading,
              error: _historyError,
              onRetry: _loadHistory,
            ),
          ),
        );
      case ProjectDetailTab.taskList:
        return TasksListScreen(
          key: ValueKey('project-tasks-${widget.projectId}-$_taskPaneRevision'),
          fixedProjectId: widget.projectId,
          fixedProjectLabel:
              _project?['project_name']?.toString() ?? labelOf(_project),
          canAddTask: _canAddTask(),
          onAddTask: _openAddTask,
        );
      case ProjectDetailTab.gantt:
        return ProjectTimelineWithForecast(
          projectId: widget.projectId,
          placeFilter: _placeFilter,
          onPlaceFilterChanged: _onPlaceFilterChanged,
          timeline: _timeline,
          forecast: _scheduleForecast,
          forecastBusy: _forecastBusy,
          forecastLoading: _forecastLoading,
          archived: archived,
          filtered: _placeFilter.isActive,
          criticalPath: _criticalPath,
          baseline: _baselineVariance,
          onTakeBaseline: _takeBaseline,
          timelineBusy: _ganttTabBusy,
          timelineError: _ganttTabError,
          onRefresh: _refreshScheduleEstimates,
          onAccept: _acceptScheduleEstimates,
          onReloadForecast: _loadScheduleForecast,
        );
      case ProjectDetailTab.kanban:
        return ProjectKanbanPanel(
          board: _board,
          onOpen: (id) => context.push('/pms/tasks/$id'),
          onChangeStatus: _changeBoardTaskStatus,
        );
      case ProjectDetailTab.import:
        return _ImportTab(
          jsonCtrl: _jsonCtrl,
          preview: _importPreview,
          importing: _importing,
          onPickFile: () => _pickImportFile(dryRun: true),
          onJsonPreview: _jsonImportPreview,
          onCommit: _commitImport,
          onExport: _exportTasks,
          onTemplate: _downloadImportTemplate,
        );
      case ProjectDetailTab.structure:
        return StructureTab(projectId: widget.projectId);
      case ProjectDetailTab.constraints:
        return PrimaryScrollController.none(
          child: ProjectConstraintsPanel(
            projectId: widget.projectId,
            openId: widget.openConstraintId,
            fill: true,
            scrollableTab: true,
          ),
        );
      case ProjectDetailTab.progressModel:
        return ProgressModelView(
          projectId: widget.projectId,
          tabController: _tabs,
          tabIndex: progressIndex ?? 0,
          canCreateStructure: canCreateStructure,
          canOpenStructure: showStructure,
          onOpenStructure: structureIndex != null
              ? () => _tabs?.animateTo(structureIndex)
              : null,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<OrgSession>();
    context.watch<AuthProvider>();
    final tabKinds = _currentTabs();
    final showStructure = _showStructure();
    final perms = Permissions(context.watch<AuthProvider>().user);
    final canCreateStructure =
        showStructure && canStructureAction(perms, 'create');
    final progressIndex =
        indexOfProjectDetailTab(tabKinds, ProjectDetailTab.progressModel);
    final structureIndex =
        indexOfProjectDetailTab(tabKinds, ProjectDetailTab.structure);
    final project = _project ??
        ((_overview?['project'] is Map)
            ? Map<String, dynamic>.from(_overview!['project'] as Map)
            : null);
    final title = project?['project_name']?.toString() ?? 'Project';
    final showAddTaskFab = _showAddTaskFab();

    return Scaffold(
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: showAddTaskFab
          ? PressScale(
              child: FloatingActionButton(
                tooltip: 'Add task',
                onPressed: _openAddTask,
                child: const Icon(Icons.add),
              ),
            )
          : null,
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Edit',
            onPressed: () async {
              final updated =
                  await context.push<bool>('/pms/projects/${widget.projectId}/edit');
              if (updated == true && mounted) _loadCore();
            },
            icon: const Icon(Icons.edit_outlined),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (value) {
              final archived = project?['status']?.toString() == 'archived';
              if (value == 'archive') {
                _archive(archive: !archived);
              } else if (value == 'delete') {
                _deleteProject();
              }
            },
            itemBuilder: (_) {
              final archived = project?['status']?.toString() == 'archived';
              return [
                PopupMenuItem(
                  value: 'archive',
                  child: Text(archived ? 'Unarchive' : 'Archive'),
                ),
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete', style: TextStyle(color: AppTheme.danger)),
                ),
              ];
            },
          ),
          IconButton(
            tooltip: 'Save as template',
            onPressed: _saveAsTemplate,
            icon: const Icon(Icons.copy_all_outlined),
          ),
          IconButton(
            tooltip: 'Audit',
            onPressed: _showAudit,
            icon: const Icon(Icons.history),
          ),
        ],
        bottom: AppBarTabBar(
          controller: _tabs!,
          isScrollable: true,
          tabs: [
            for (final kind in tabKinds) Tab(text: projectDetailTabLabel(kind)),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _noAccess
              ? NoAccessNotice(message: _error ?? 'You are not assigned to this project\'s site', onRetry: _loadCore)
              : _error != null
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: ErrorBanner(message: _error!, onRetry: _loadCore),
                )
              : TabBarView(
                  controller: _tabs!,
                  children: [
                    for (final kind in tabKinds)
                      _buildTabPane(
                        kind,
                        project: project,
                        showStructure: showStructure,
                        canCreateStructure: canCreateStructure,
                        progressIndex: progressIndex,
                        structureIndex: structureIndex,
                      ),
                  ],
                ),
    );
  }
}

class _ActivityHistoryTab extends StatelessWidget {
  const _ActivityHistoryTab({
    required this.rows,
    required this.loading,
    required this.error,
    required this.onRetry,
  });

  final List<Map<String, dynamic>> rows;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (loading && rows.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (error != null && rows.isEmpty) {
      return ListView(
        padding: AppTheme.formPadding,
        children: [
          ErrorBanner(message: error!, onRetry: onRetry),
        ],
      );
    }
    if (rows.isEmpty) {
      return const Center(child: EmptyState(message: 'No history yet'));
    }
    final sorted = [...rows];
    sorted.sort((a, b) {
      final ad = DateTime.tryParse('${a['createdAt'] ?? a['timestamp'] ?? ''}');
      final bd = DateTime.tryParse('${b['createdAt'] ?? b['timestamp'] ?? ''}');
      if (ad == null && bd == null) return 0;
      if (ad == null) return 1;
      if (bd == null) return -1;
      return bd.compareTo(ad);
    });
    return ListView.separated(
      padding: AppTheme.formPadding,
      itemCount: sorted.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final row = sorted[i];
        return ListTile(
          dense: true,
          title: Text(
            row['action']?.toString() ?? row['event']?.toString() ?? 'Change',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
          subtitle: Text(
            [
              labelOf(row['actor'] ?? row['user']),
              formatDateTime(row['createdAt'] ?? row['timestamp']),
              if (row['reason'] != null) row['reason'].toString(),
            ].where((s) => s.isNotEmpty && s != '—').join(' · '),
            style: const TextStyle(fontSize: 12, color: AppTheme.muted),
          ),
        );
      },
    );
  }
}

class _MediaTab extends StatelessWidget {
  const _MediaTab({
    required this.project,
    required this.pending,
    required this.busy,
    required this.error,
    required this.onPendingChanged,
    required this.onUpload,
    required this.onRemove,
  });

  final Map<String, dynamic> project;
  final List<PendingFile> pending;
  final bool busy;
  final String? error;
  final ValueChanged<List<PendingFile>> onPendingChanged;
  final VoidCallback onUpload;
  final Future<void> Function(String type, String url) onRemove;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: AppTheme.formPadding,
      children: [
        if (error != null) ErrorBanner(message: error!, onRetry: busy ? null : onUpload),
        MediaPickerBar(files: pending, onChanged: onPendingChanged),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: busy ? null : onUpload,
          child: busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Upload media'),
        ),
        const SizedBox(height: 16),
        MediaListPanel(entity: project, onRemove: onRemove, busy: busy),
      ],
    );
  }
}

class _ImportTab extends StatelessWidget {
  const _ImportTab({
    required this.jsonCtrl,
    required this.preview,
    required this.importing,
    required this.onPickFile,
    required this.onJsonPreview,
    required this.onCommit,
    required this.onExport,
    required this.onTemplate,
  });

  final TextEditingController jsonCtrl;
  final Map<String, dynamic>? preview;
  final bool importing;
  final VoidCallback onPickFile;
  final VoidCallback onJsonPreview;
  final VoidCallback onCommit;
  final VoidCallback onExport;
  final VoidCallback onTemplate;

  @override
  Widget build(BuildContext context) {
    final errors = (preview?['errors'] is List) ? preview!['errors'] as List : const [];
    final tree = (preview?['tree'] is List) ? preview!['tree'] as List : const [];
    return ListView(
      padding: AppTheme.formPadding,
      children: [
        const Text(
          'Upload an .xlsx dry-run preview, then commit. Or paste JSON rows.',
          style: TextStyle(color: AppTheme.muted),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: importing ? null : onTemplate,
              icon: const Icon(Icons.download_outlined),
              label: const Text('Import template'),
            ),
            OutlinedButton.icon(
              onPressed: importing ? null : onExport,
              icon: const Icon(Icons.ios_share),
              label: const Text('Export tasks'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: importing ? null : onPickFile,
          icon: const Icon(Icons.upload_file),
          label: const Text('Pick Excel (dry-run)'),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: jsonCtrl,
          maxLines: 6,
          decoration: const InputDecoration(
            labelText: 'JSON rows (optional)',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: importing ? null : onJsonPreview,
          child: const Text('Preview JSON'),
        ),
        if (importing) ...[
          const SizedBox(height: 16),
          const Center(child: CircularProgressIndicator()),
        ],
        if (preview != null) ...[
          const SizedBox(height: 16),
          FilledButton(
            onPressed: importing ? null : onCommit,
            child: const Text('Commit import'),
          ),
          if (errors.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final e in errors.take(5))
              Text(
                e.toString(),
                style: const TextStyle(color: AppTheme.danger, fontSize: 12),
              ),
          ],
          const SizedBox(height: 12),
          const Text('Preview tree', style: TextStyle(fontWeight: FontWeight.w700)),
          if (tree.isEmpty)
            const Text('No tree in preview', style: TextStyle(color: AppTheme.muted))
          else
            ..._flattenPreview(tree, 0),
        ],
      ],
    );
  }

  List<Widget> _flattenPreview(List nodes, int depth) {
    final out = <Widget>[];
    for (final n in nodes) {
      if (n is! Map) continue;
      out.add(
        Padding(
          padding: EdgeInsets.only(left: depth * 12.0, top: 4),
          child: Text('• ${n['title'] ?? 'Task'}'),
        ),
      );
      if (n['children'] is List) {
        out.addAll(_flattenPreview(n['children'] as List, depth + 1));
      }
    }
    return out;
  }
}
