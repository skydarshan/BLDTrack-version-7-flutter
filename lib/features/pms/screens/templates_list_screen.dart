import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/widgets/sort_menu.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/providers/auth_provider.dart';
import '../../settings/services/settings_apis.dart';
import '../services/pms_services.dart';
import '../utils/site_access.dart';
import '../utils/site_options.dart';
import '../utils/task_coordinator_options.dart';
import '../widgets/pickers.dart';
import '../widgets/pms_widgets.dart';

class TemplatesListScreen extends StatefulWidget {
  const TemplatesListScreen({super.key});

  @override
  State<TemplatesListScreen> createState() => _TemplatesListScreenState();
}

class _TemplatesListScreenState extends State<TemplatesListScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  bool _loading = true;
  bool _noAccess = false;
  String? _error;
  bool _inactiveOnly = false;
  String _search = '';
  List<Map<String, dynamic>> _items = [];
  int _page = 1;
  bool _hasMore = false;
  String _sortBy = 'createdAt';
  String _sortOrder = 'desc';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(reset: true));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  int _countTasks(dynamic tasks) {
    int walk(dynamic list) {
      if (list is! List) return 0;
      var n = list.length;
      for (final t in list) {
        if (t is Map) n += walk(t['children']);
      }
      return n;
    }

    return walk(tasks);
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      _page = 1;
      setState(() {
        _loading = true;
        _error = null;
        _noAccess = false;
      });
    }
    try {
      final res = await context.read<PmsServices>().templates.list({
        'page': _page,
        'limit': 20,
        'search': _search,
        'sortBy': _sortBy,
        'sortOrder': _sortOrder,
        if (_inactiveOnly) 'inactiveOnly': true,
      });
      if (!mounted) return;
      final totalPages = res.pagination?['totalPages'];
      setState(() {
        _items = reset ? res.items : [..._items, ...res.items];
        _hasMore = totalPages is num && _page < totalPages;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (isSiteAccessDenied(e)) {
        setState(() {
          _items = [];
          _hasMore = false;
          _noAccess = true;
          _error = e.message;
          _loading = false;
        });
        return;
      }
      setState(() {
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

  Future<void> _clone(Map<String, dynamic> tpl) async {
    final id = idOf(tpl);
    if (id == null) return;
    try {
      await context.read<PmsServices>().templates.clone(id);
      if (!mounted) return;
      showPmsSnack(context, 'Template cloned');
      await _load(reset: true);
    } on ApiException catch (e) {
      if (mounted) showPmsSnack(context, e.message, error: true);
    }
  }

  Future<void> _delete(Map<String, dynamic> tpl) async {
    final id = idOf(tpl);
    if (id == null) return;
    final ok = await confirmAction(
      context,
      title: 'Deactivate template?',
      message: tpl['name']?.toString() ?? id,
      confirmLabel: 'Delete',
    );
    if (!ok || !mounted) return;
    try {
      await context.read<PmsServices>().templates.delete(id);
      if (!mounted) return;
      showPmsSnack(context, 'Template deleted');
      await _load(reset: true);
    } on ApiException catch (e) {
      if (mounted) showPmsSnack(context, e.message, error: true);
    }
  }

  Future<void> _restore(Map<String, dynamic> tpl) async {
    final id = idOf(tpl);
    if (id == null) return;
    try {
      await context.read<PmsServices>().templates.restore(id);
      if (!mounted) return;
      showPmsSnack(context, 'Template restored');
      await _load(reset: true);
    } on ApiException catch (e) {
      if (mounted) showPmsSnack(context, e.message, error: true);
    }
  }

  Future<void> _createProject(Map<String, dynamic> tpl) async {
    final id = idOf(tpl);
    if (id == null) return;
    final nameCtrl = TextEditingController(text: tpl['name']?.toString() ?? '');
    final codeCtrl = TextEditingController();
    String? siteId;
    String siteLabel = '';
    String? managerId;
    String managerLabel = '';
    String? leadId;
    String leadLabel = '';
    String? coordinatorId;
    String coordinatorLabel = '';
    var memberIds = <String>[];
    var memberLabels = <String, String>{};
    var startDate = DateTime.now();
    var endDate = DateTime.now().add(const Duration(days: 30));
    List<OptionItem> sites = const [];
    List<OptionItem> users = const [];
    try {
      final api = context.read<PmsServices>();
      sites = await loadSiteOptions(context);
      users = mapToOptions(await api.masters.listUsers());
      final me = context.read<AuthProvider>().user;
      if (me != null) {
        managerId = me.id;
        managerLabel = me.name;
        leadId = me.id;
        leadLabel = me.name;
        coordinatorId = me.id;
        coordinatorLabel = me.name;
        memberIds = [me.id];
        memberLabels[me.id] = me.name;
      }
    } catch (_) {}
    if (!mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModal) {
            return AlertDialog(
              title: const Text('Create project from template'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Project name *',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: codeCtrl,
                      decoration: const InputDecoration(labelText: 'Code'),
                    ),
                    const SizedBox(height: 12),
                    PickerField(
                      label: 'Site',
                      required: true,
                      valueLabel: siteLabel,
                      onTap: () async {
                        final picked = await showOptionPicker(
                          context,
                          title: 'Select site',
                          options: sites,
                          selected: siteId,
                        );
                        if (picked == null) return;
                        setModal(() {
                          siteId = picked.value;
                          siteLabel = picked.label;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    PickerField(
                      label: 'Project manager',
                      required: true,
                      valueLabel: managerLabel,
                      onTap: () async {
                        final picked = await showOptionPicker(
                          context,
                          title: 'Project manager',
                          options: users,
                          selected: managerId,
                        );
                        if (picked == null) return;
                        setModal(() {
                          managerId = picked.value;
                          managerLabel = picked.label;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    PickerField(
                      label: 'Project lead',
                      required: true,
                      valueLabel: leadLabel,
                      onTap: () async {
                        final picked = await showOptionPicker(
                          context,
                          title: 'Project lead',
                          options: users,
                          selected: leadId,
                        );
                        if (picked == null) return;
                        setModal(() {
                          leadId = picked.value;
                          leadLabel = picked.label;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    PickerField(
                      label: 'Task coordinator',
                      required: true,
                      valueLabel: coordinatorLabel,
                      onTap: () async {
                        final picked = await showOptionPicker(
                          context,
                          title: 'Task coordinator',
                          options: users,
                          selected: coordinatorId,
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
                      label: 'Assigned members',
                      required: true,
                      valueLabel: memberIds.isEmpty
                          ? ''
                          : memberIds.map((m) => memberLabels[m] ?? m).join(', '),
                      onTap: () async {
                        final picked = await showOptionPicker(
                          context,
                          title: 'Add member',
                          options: users,
                        );
                        if (picked == null) return;
                        setModal(() {
                          if (!memberIds.contains(picked.value)) {
                            memberIds = [...memberIds, picked.value];
                            memberLabels[picked.value] = picked.label;
                          }
                        });
                      },
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Start ${formatDate(startDate.toIso8601String())}'),
                      trailing: const Icon(Icons.calendar_today_outlined),
                      onTap: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: startDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (d != null) setModal(() => startDate = d);
                      },
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('End ${formatDate(endDate.toIso8601String())}'),
                      trailing: const Icon(Icons.event_outlined),
                      onTap: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: endDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (d != null) setModal(() => endDate = d);
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Create'),
                ),
              ],
            );
          },
        );
      },
    );
    if (ok != true || !mounted) return;
    if (nameCtrl.text.trim().isEmpty ||
        siteId == null ||
        managerId == null ||
        leadId == null ||
        coordinatorId == null ||
        memberIds.isEmpty) {
      showPmsSnack(
        context,
        'Name, site, manager, lead, coordinator and at least one member are required',
        error: true,
      );
      return;
    }
    try {
      final created = await context.read<PmsServices>().templates.createProject(
        id,
        {
          'project_name': nameCtrl.text.trim(),
          if (codeCtrl.text.trim().isNotEmpty) 'code': codeCtrl.text.trim(),
          'site': siteId,
          'project_manager': managerId,
          'project_lead': leadId,
          'default_coordinator': coordinatorId,
          'assigned_members': memberIds,
          'timeline': {
            'start_date': startDate.toIso8601String().substring(0, 10),
            'end_date': endDate.toIso8601String().substring(0, 10),
          },
        },
      );
      if (!mounted) return;
      showPmsSnack(context, 'Project created');
      final projectId = idOf(created);
      if (projectId != null) {
        context.push('/pms/projects/$projectId');
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (presentSiteAccessDenied(context, e)) return;
      showPmsSnack(context, e.message, error: true);
    }
  }

  Future<void> _applyToProject(Map<String, dynamic> tpl) async {
    final id = idOf(tpl);
    if (id == null) return;
    List<OptionItem> projects = const [];
    try {
      final res = await context.read<PmsServices>().projects.list({
        'page': 1,
        'limit': 100,
        'sortBy': 'project_name',
        'sortOrder': 'asc',
      });
      projects = res.items
          .map(
            (p) => OptionItem(
              value: idOf(p) ?? '',
              label: p['project_name']?.toString() ?? labelOf(p),
              raw: p,
            ),
          )
          .where((o) => o.value.isNotEmpty)
          .toList();
    } catch (_) {}
    if (!mounted) return;

    String? projectId;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModal) {
            return AlertDialog(
              title: const Text('Apply template to project'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Template: ${tpl['name']}. Target project must have no existing tasks.',
                    style: const TextStyle(color: AppTheme.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  PickerField(
                    label: 'Project',
                    required: true,
                    valueLabel: projectId == null
                        ? ''
                        : projects
                            .firstWhere(
                              (p) => p.value == projectId,
                              orElse: () => const OptionItem(value: '', label: ''),
                            )
                            .label,
                    onTap: () async {
                      final picked = await showOptionPicker(
                        context,
                        title: 'Select project',
                        options: projects,
                        selected: projectId,
                      );
                      if (picked == null) return;
                      setModal(() => projectId = picked.value);
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Apply'),
                ),
              ],
            );
          },
        );
      },
    );
    if (ok != true || !mounted) return;
    if (projectId == null || projectId!.isEmpty) {
      showPmsSnack(context, 'Select a project', error: true);
      return;
    }
    try {
      await context.read<PmsServices>().templates.apply(
        id,
        {'project_id': projectId},
      );
      if (!mounted) return;
      showPmsSnack(context, 'Template applied');
      context.push('/pms/projects/$projectId');
    } on ApiException catch (e) {
      if (!mounted) return;
      if (presentSiteAccessDenied(context, e)) return;
      showPmsSnack(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Templates'),
        actions: [
          SortMenuButton(
            choices: const [
              SortChoice(by: 'createdAt', order: 'desc', label: 'Newest'),
              SortChoice(by: 'createdAt', order: 'asc', label: 'Oldest'),
              SortChoice(by: 'name', order: 'asc', label: 'Name A–Z'),
              SortChoice(by: 'name', order: 'desc', label: 'Name Z–A'),
            ],
            sortBy: _sortBy,
            sortOrder: _sortOrder,
            onSelected: (by, order) {
              setState(() {
                _sortBy = by;
                _sortOrder = order;
              });
              _load(reset: true);
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final created = await context.push<bool>('/pms/templates/new');
          if (created == true && mounted) _load(reset: true);
        },
        child: const Icon(Icons.add),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: AppTheme.searchPadding,
            child: TextField(
              controller: _searchCtrl,
              decoration: const InputDecoration(
                hintText: 'Search templates…',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 400), () {
                  _search = v.trim();
                  _load(reset: true);
                });
              },
            ),
          ),
          SwitchListTile(
            title: const Text('Show inactive only'),
            value: _inactiveOnly,
            onChanged: (v) {
              setState(() => _inactiveOnly = v);
              _load(reset: true);
            },
          ),
          if (_error != null && !_noAccess)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ErrorBanner(
                message: _error!,
                onRetry: () => _load(reset: true),
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _load(reset: true),
              child: _noAccess
                ? NoAccessNotice(
                    message: _error ?? 'You are not assigned to this site',
                    onRetry: () => _load(reset: true),
                  )
                : _loading && _items.isEmpty
                  ? const CenteredScrollLoader()
                  : _items.isEmpty
                      ? EmptyListBody(message: 'No templates found')
                      : ListView.builder(
                          padding: AppTheme.listPadding,
                          itemCount: _items.length + (_hasMore ? 1 : 0),
                          itemBuilder: (context, i) {
                            if (i >= _items.length) {
                              return TextButton(
                                onPressed: () {
                                  _page += 1;
                                  _load();
                                },
                                child: const Text('Load more'),
                              );
                            }
                            final tpl = _items[i];
                            final id = idOf(tpl);
                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                title: Text(tpl['name']?.toString() ?? 'Template'),
                                subtitle: Text(
                                  [
                                    tpl['scope']?.toString() ?? 'organization',
                                    '${_countTasks(tpl['tasks'])} tasks',
                                  ].join(' · '),
                                ),
                                trailing: PopupMenuButton<String>(
                                  onSelected: (v) async {
                                    switch (v) {
                                      case 'edit':
                                        if (id != null) {
                                          final updated = await context.push<bool>(
                                            '/pms/templates/$id/edit',
                                          );
                                          if (updated == true && mounted) {
                                            _load(reset: true);
                                          }
                                        }
                                      case 'clone':
                                        await _clone(tpl);
                                      case 'create_project':
                                        await _createProject(tpl);
                                      case 'apply':
                                        await _applyToProject(tpl);
                                      case 'restore':
                                        await _restore(tpl);
                                      case 'delete':
                                        await _delete(tpl);
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    if (!_inactiveOnly) ...[
                                      const PopupMenuItem(
                                        value: 'edit',
                                        child: Text('Edit'),
                                      ),
                                      const PopupMenuItem(
                                        value: 'clone',
                                        child: Text('Clone'),
                                      ),
                                      const PopupMenuItem(
                                        value: 'create_project',
                                        child: Text('Create project'),
                                      ),
                                      const PopupMenuItem(
                                        value: 'apply',
                                        child: Text('Apply to project'),
                                      ),
                                      const PopupMenuItem(
                                        value: 'delete',
                                        child: Text(
                                          'Delete',
                                          style: TextStyle(color: AppTheme.danger),
                                        ),
                                      ),
                                    ] else
                                      const PopupMenuItem(
                                        value: 'restore',
                                        child: Text('Restore'),
                                      ),
                                  ],
                                ),
                                onTap: id == null || _inactiveOnly
                                    ? null
                                    : () => context.push('/pms/templates/$id/edit'),
                              ),
                            );
                          },
                        ),
            ),
          ),
        ],
      ),
    );
  }
}
