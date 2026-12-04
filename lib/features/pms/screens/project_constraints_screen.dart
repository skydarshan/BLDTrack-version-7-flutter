import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/modern_widgets.dart';
import '../../auth/providers/auth_provider.dart';
import '../../org/org_session.dart';
import '../../settings/utils/permissions.dart';
import '../services/pms_services.dart';
import '../utils/constraints.dart';
import '../widgets/pickers.dart';
import '../widgets/pms_widgets.dart';

bool canSeeProjectConstraints(OrgSession org, Permissions perms) {
  if (!org.hasModule('project_management', 'projects')) return false;
  return perms.isSuperAdmin ||
      perms.can('projectconstraint', 'read') ||
      perms.can('project', 'read');
}

class ProjectConstraintsScreen extends StatelessWidget {
  const ProjectConstraintsScreen({
    super.key,
    required this.projectId,
    this.taskId = '',
    this.openId = '',
  });

  final String projectId;
  final String taskId;
  final String openId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      appBar: const ModernAppBar(title: 'Constraints', animateTitle: true),
      body: ProjectConstraintsPanel(
        projectId: projectId,
        taskId: taskId,
        openId: openId,
        fill: true,
      ),
    );
  }
}

/// Project constraints register. `taskId` limits the list to one task.
/// `openId` opens one constraint (notification links use `?open=<id>`).
class ProjectConstraintsPanel extends StatefulWidget {
  const ProjectConstraintsPanel({
    super.key,
    required this.projectId,
    this.taskId = '',
    this.openId = '',
    this.embedded = false,
    this.fill = false,
    this.scrollableTab = false,
    this.reloadToken = 0,
  });

  final String projectId;
  final String taskId;
  final String openId;
  final bool embedded;
  final bool fill;
  /// Inside [TabBarView]: use a [ListView] body instead of [Column]+[Expanded].
  final bool scrollableTab;
  final int reloadToken;

  @override
  State<ProjectConstraintsPanel> createState() => _ProjectConstraintsPanelState();
}

class _ProjectConstraintsPanelState extends State<ProjectConstraintsPanel>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _rows = const [];
  Map<String, int> _counts = const {};
  Map<String, dynamic>? _pagination;
  String _tab = 'active';
  String _typeFilter = '';
  String _ownerFilter = '';
  String _nodeFilter = '';
  String _dueFilter = '';
  int _page = 1;
  int _pageSize = 20;
  int _loadGen = 0;
  String _openedId = '';
  bool _lookupsLoaded = false;
  List<OptionItem> _users = const [];
  List<OptionItem> _nodes = const [];
  List<OptionItem> _tasks = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadLookups();
      _load();
      if (widget.openId.isNotEmpty) _openById(widget.openId);
    });
  }

  @override
  void didUpdateWidget(ProjectConstraintsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final projectChanged = oldWidget.projectId != widget.projectId;
    final listChanged = projectChanged ||
        oldWidget.taskId != widget.taskId ||
        oldWidget.reloadToken != widget.reloadToken;
    final openChanged = widget.openId.isNotEmpty && widget.openId != _openedId;
    if (projectChanged) {
      _lookupsLoaded = false;
      _users = const [];
      _nodes = const [];
      _tasks = const [];
    }
    if (!projectChanged && !listChanged && !openChanged) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (projectChanged) _loadLookups();
      if (listChanged) _load();
      if (openChanged) _openById(widget.openId);
    });
  }

  bool _can(String action) {
    final perms = Permissions(context.read<AuthProvider>().user);
    return perms.isSuperAdmin || perms.can('projectconstraint', action);
  }

  bool get _canRead {
    final perms = Permissions(context.read<AuthProvider>().user);
    return perms.isSuperAdmin ||
        perms.can('projectconstraint', 'read') ||
        perms.can('project', 'read');
  }

  Future<void> _loadLookups() async {
    if (!mounted || !_canRead || _lookupsLoaded) return;
    _lookupsLoaded = true;
    final api = context.read<PmsServices>();
    try {
      final results = await Future.wait([
        api.structure.tree(widget.projectId, flat: true).catchError((_) => <String, dynamic>{}),
        api.masters.listUsers().catchError((_) => <Map<String, dynamic>>[]),
      ]);
      if (!mounted) return;
      final tree = results[0] as Map<String, dynamic>;
      final nodes = tree['nodes'];
      setState(() {
        _nodes = nodes is List
            ? mapToOptions(
                asMapList(nodes),
                labelOfRow: (row) {
                  final text = constraintNodeText(row);
                  return text.isEmpty ? labelOf(row) : text;
                },
              )
            : const [];
        _users = mapToOptions(
          results[1] as List<Map<String, dynamic>>,
          labelOfRow: (row) => constraintPersonLabel(row, fallback: labelOf(row)),
        );
      });
    } catch (_) {
      _lookupsLoaded = false;
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    if (!_canRead) {
      setState(() {
        _loading = false;
        _rows = const [];
      });
      return;
    }
    final gen = ++_loadGen;
    setState(() {
      _loading = true;
      _error = null;
    });
    final tab = constraintTabs.firstWhere((item) => item.key == _tab, orElse: () => constraintTabs.first);
    final due = _dueFilter.isNotEmpty;
    final api = context.read<PmsServices>();
    try {
      final results = await Future.wait([
        api.constraints.list(widget.projectId, {
          if (tab.status != null) 'status': tab.status,
          if (tab.overdue) 'overdue': true,
          if (_typeFilter.isNotEmpty) 'type': _typeFilter,
          if (_ownerFilter.isNotEmpty) 'owner': _ownerFilter,
          if (_nodeFilter.isNotEmpty) 'structure_node': _nodeFilter,
          if (widget.taskId.isNotEmpty) 'task': widget.taskId,
          'page': due ? 1 : _page,
          'limit': due ? constraintDueFilterLimit : _pageSize,
        }),
        if (widget.taskId.isNotEmpty)
          api.constraints.list(widget.projectId, {
            'task': widget.taskId,
            'limit': constraintDueFilterLimit,
          }),
      ]);
      if (!mounted || gen != _loadGen) return;
      final list = results[0];
      final taskList = results.length > 1 ? results[1] : null;
      setState(() {
        _rows = list.constraints;
        _counts = taskList != null ? countConstraints(taskList.constraints) : list.counts;
        _pagination = list.pagination;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || gen != _loadGen) return;
      if (e.statusCode == 404) {
        setState(() {
          _rows = const [];
          _loading = false;
        });
        return;
      }
      setState(() {
        _error = e.message;
        _loading = false;
      });
      showPmsSnack(context, e.message, error: true);
    }
  }

  Future<void> _openById(String id) async {
    if (!mounted || id.isEmpty || !_canRead) return;
    _openedId = id;
    try {
      final row = await context.read<PmsServices>().constraints.getById(widget.projectId, id);
      if (!mounted) return;
      await _showDetail(row);
    } on ApiException catch (e) {
      if (mounted) showPmsSnack(context, e.message.isEmpty ? 'Constraint not found' : e.message, error: true);
    }
  }

  List<Map<String, dynamic>> get _visibleRows {
    if (_dueFilter.isEmpty) return _rows;
    return _rows.where((row) => matchesDueFilter(row, _dueFilter)).toList();
  }

  bool get _dueCapped {
    final total = (_pagination?['totalCount'] as num?)?.toInt() ?? 0;
    return _dueFilter.isNotEmpty && total > constraintDueFilterLimit;
  }

  Future<void> _ensureTasks() async {
    if (_tasks.isNotEmpty) return;
    try {
      final res = await context.read<PmsServices>().tasks.list({
        'project': widget.projectId,
        'page': 1,
        'limit': 100,
      });
      if (!mounted) return;
      setState(() {
        _tasks = mapToOptions(res.items, labelOfRow: (row) => row['title']?.toString() ?? labelOf(row));
      });
    } catch (_) {
      if (mounted) setState(() => _tasks = const []);
    }
  }

  Future<void> _showDetail(Map<String, dynamic> row) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return _ConstraintDetailSheet(
          row: row,
          canUpdate: _can('update'),
          canDelete: _can('delete'),
          onEdit: () {
            Navigator.pop(ctx);
            _openForm(row);
          },
          onResolve: () {
            Navigator.pop(ctx);
            _openForm(row, status: 'resolved');
          },
          onDelete: () async {
            final removed = await _delete(row);
            if (removed && ctx.mounted) Navigator.pop(ctx);
          },
        );
      },
    );
  }

  Future<bool> _delete(Map<String, dynamic> row) async {
    final id = idOf(row);
    if (id == null) return false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete constraint'),
        content: const Text('Delete this constraint? It will no longer show in the list.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return false;
    try {
      await context.read<PmsServices>().constraints.delete(widget.projectId, id);
      if (!mounted) return true;
      showPmsSnack(context, 'Constraint deleted');
      await _load();
      return true;
    } on ApiException catch (e) {
      if (mounted) showPmsSnack(context, e.message, error: true);
      return false;
    }
  }

  Future<void> _openForm(Map<String, dynamic>? row, {String? status}) async {
    await _ensureTasks();
    if (!mounted) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _ConstraintFormSheet(
        projectId: widget.projectId,
        lockedTaskId: widget.taskId,
        editing: row,
        presetStatus: status,
        users: _users,
        tasks: _tasks,
        nodes: _nodes,
      ),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _pickFilter({
    required String title,
    required List<OptionItem> options,
    required String selected,
    required ValueChanged<String> onPicked,
  }) async {
    final picked = await showOptionPicker(
      context,
      title: title,
      options: options,
      selected: selected,
    );
    if (picked == null || !mounted) return;
    setState(() {
      onPicked(picked.value);
      _page = 1;
    });
    await _load();
  }

  int _totalPages(Map<String, dynamic>? pagination) {
    final pages = pagination?['totalPages'];
    if (pages is num) return pages.toInt().clamp(1, 9999);
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    context.watch<AuthProvider>();
    if (!_canRead) {
      if (widget.embedded) return const SizedBox.shrink();
      final message = 'You do not have permission to view constraints.';
      if (widget.fill) {
        return Center(
          child: Padding(
            padding: AppTheme.pagePadding,
            child: NoAccessNotice(message: message, onRetry: _load),
          ),
        );
      }
      return EmptyListBody(message: message);
    }

    final visible = _visibleRows;
    final pages = _totalPages(_pagination);
    final cards = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [for (final row in visible) _card(row)],
    );
    final list = _loading
        ? const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(child: CircularProgressIndicator()),
          )
        : visible.isEmpty
            ? _empty()
            : cards;
    final footer = <Widget>[
      if (_dueCapped)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(
            'The due filter checks the first $constraintDueFilterLimit constraints. Narrow by type, owner or location to see the rest.',
            style: TextStyle(color: AppTheme.muted, fontSize: 12),
          ),
        ),
      if (_pagination != null && _rows.isNotEmpty && _dueFilter.isEmpty) ...[
        ListPaginationRow(
          page: _page,
          totalPages: pages,
          onPrev: _page > 1
              ? () {
                  setState(() => _page -= 1);
                  _load();
                }
              : null,
          onNext: _page < pages
              ? () {
                  setState(() => _page += 1);
                  _load();
                }
              : null,
        ),
        Align(
          alignment: Alignment.center,
          child: TextButton(
            onPressed: () => _pickFilter(
              title: 'Rows per page',
              selected: '$_pageSize',
              options: [
                for (final size in constraintPageSizes)
                  OptionItem(value: '$size', label: '$size per page'),
              ],
              onPicked: (value) {
                final next = int.tryParse(value);
                if (next != null) _pageSize = next;
              },
            ),
            child: Text('$_pageSize per page'),
          ),
        ),
      ],
    ];

    if (widget.fill && widget.scrollableTab) {
      final width = MediaQuery.sizeOf(context).width;
      return SizedBox(
        width: width,
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: AppTheme.pagePadding,
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              _toolbar(),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(color: AppTheme.danger)),
              ],
              const SizedBox(height: 12),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (visible.isEmpty)
                _empty()
              else ...[for (final row in visible) _card(row)],
              ...footer,
            ],
          ),
        ),
      );
    }

    if (widget.fill) {
      return Padding(
        padding: AppTheme.pagePadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _toolbar(),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: AppTheme.danger)),
            ],
            const SizedBox(height: 8),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        ConstrainedBox(
                          constraints: BoxConstraints(minHeight: constraints.maxHeight),
                          child: _loading
                              ? const Center(child: CircularProgressIndicator())
                              : visible.isEmpty
                                  ? Center(child: _empty())
                                  : cards,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            ...footer,
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.taskId.isNotEmpty) ...[
          Text('Constraints', style: AppTheme.titleMedium),
          const SizedBox(height: 8),
        ],
        _toolbar(),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: const TextStyle(color: AppTheme.danger)),
        ],
        const SizedBox(height: 8),
        list,
        ...footer,
      ],
    );
  }

  Widget _toolbar() {
    final addButton = _can('create')
        ? FilledButton(
            onPressed: () => _openForm(null),
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
            child: const Text('Add constraint'),
          )
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.scrollableTab) ...[
          _filters(),
          if (addButton != null) ...[
            const SizedBox(height: 8),
            addButton,
          ],
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _filters()),
              if (addButton != null) ...[
                const SizedBox(width: 8),
                addButton,
              ],
            ],
          ),
        const SizedBox(height: 8),
        _tabs(),
      ],
    );
  }

  Widget _filters() {
    String labelFor(List<OptionItem> options, String value, String fallback) {
      if (value.isEmpty) return fallback;
      for (final option in options) {
        if (option.value == value) return option.label;
      }
      return fallback;
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
          _filterChip(
            labelFor(
              [
                for (final entry in constraintTypeLabels.entries)
                  OptionItem(value: entry.key, label: entry.value),
              ],
              _typeFilter,
              'All types',
            ),
            selected: _typeFilter.isNotEmpty,
            onTap: () => _pickFilter(
              title: 'Constraint type',
              selected: _typeFilter,
              options: [
                const OptionItem(value: '', label: 'All types'),
                for (final entry in constraintTypeLabels.entries)
                  OptionItem(value: entry.key, label: entry.value),
              ],
              onPicked: (value) => _typeFilter = value,
            ),
          ),
          _filterChip(
            labelFor(_users, _ownerFilter, 'Any owner'),
            selected: _ownerFilter.isNotEmpty,
            onTap: () => _pickFilter(
              title: 'Owner',
              selected: _ownerFilter,
              options: [
                const OptionItem(value: '', label: 'Any owner'),
                ..._users,
              ],
              onPicked: (value) => _ownerFilter = value,
            ),
          ),
          _filterChip(
            constraintDueFilters
                .firstWhere((item) => item.key == _dueFilter, orElse: () => constraintDueFilters.first)
                .label,
            selected: _dueFilter.isNotEmpty,
            onTap: () => _pickFilter(
              title: 'Due date',
              selected: _dueFilter,
              options: [
                for (final item in constraintDueFilters)
                  OptionItem(value: item.key, label: item.label),
              ],
              onPicked: (value) => _dueFilter = value,
            ),
          ),
          if (widget.taskId.isEmpty && _nodes.isNotEmpty)
            _filterChip(
              labelFor(_nodes, _nodeFilter, 'Any location'),
              selected: _nodeFilter.isNotEmpty,
              onTap: () => _pickFilter(
                title: 'Location',
                selected: _nodeFilter,
                options: [
                  const OptionItem(value: '', label: 'Any location'),
                  ..._nodes,
                ],
                onPicked: (value) => _nodeFilter = value,
              ),
            ),
      ],
    );
  }

  Widget _filterChip(String label, {required bool selected, required VoidCallback onTap}) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: selected ? AppTheme.brand : AppTheme.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: const TextStyle(fontSize: 13)),
              const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabs() {
  Widget tabChip(ConstraintTab tab) {
    final selected = _tab == tab.key;
    return Material(
      color: selected ? Colors.white : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          setState(() {
            _tab = tab.key;
            _page = 1;
          });
          _load();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Text(
            '${tab.label} ${tab.count(_counts)}',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: tab.key == 'overdue' && tab.count(_counts) > 0
                  ? AppTheme.danger
                  : AppTheme.primary,
            ),
          ),
        ),
      ),
    );
  }

    final chips = [for (final tab in constraintTabs) tabChip(tab)];

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(10),
      ),
      child: widget.scrollableTab
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(mainAxisSize: MainAxisSize.min, children: chips),
            )
          : Row(
              children: [
                for (var i = 0; i < chips.length; i++)
                  Expanded(child: chips[i]),
              ],
            ),
    );
  }

  Widget _empty() {
    final overdue = _tab == 'overdue';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppTheme.border),
            ),
            child: Icon(
              Icons.priority_high_rounded,
              color: AppTheme.muted.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            overdue ? 'Nothing overdue' : 'No constraints here',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 8),
          const Text(
            'Constraints are things blocking work: a drawing not issued, material not delivered, an approval pending. They are listed here with an owner and a due date.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.muted, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _card(Map<String, dynamic> row) {
    final title = (row['title']?.toString().trim().isNotEmpty ?? false)
        ? row['title'].toString()
        : (row['description']?.toString() ?? 'Constraint');
    final description = row['description']?.toString() ?? '';
    final showDescription = (row['title']?.toString().trim().isNotEmpty ?? false) && description.isNotEmpty;
    final node = constraintNodeText(row['structure_node']);
    final taskTitle = row['task'] is Map ? (row['task']['title']?.toString() ?? '') : '';
    final overdue = row['is_overdue'] == true;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: overdue ? AppTheme.danger : AppTheme.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _showDetail(row),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 8),
                  _StatusPill(status: row['status']?.toString()),
                ],
              ),
              if (showDescription)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppTheme.muted, fontSize: 13),
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                [
                  constraintTypeLabels[row['type']?.toString()] ?? row['type']?.toString() ?? 'Other',
                  constraintPersonLabel(row['owner']),
                ].join(' · '),
                style: const TextStyle(color: AppTheme.muted, fontSize: 13),
              ),
              const SizedBox(height: 2),
              _DueText(row: row),
              if (node.isNotEmpty || taskTitle.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    [if (node.isNotEmpty) node, if (taskTitle.isNotEmpty) taskTitle].join(' · '),
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final String? status;

  @override
  Widget build(BuildContext context) {
    final key = status ?? '';
    final (Color bg, Color fg) = switch (key) {
      'open' => (const Color(0xFFFFF7E6), const Color(0xFFAD6800)),
      'in_progress' => (const Color(0xFFE6F4FF), const Color(0xFF0958D9)),
      'resolved' => (const Color(0xFFF6FFED), const Color(0xFF237804)),
      _ => (const Color(0xFFF5F5F5), const Color(0xFF595959)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Text(
        constraintStatusLabels[key] ?? (key.isEmpty ? '—' : key),
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _DueText extends StatelessWidget {
  const _DueText({required this.row});

  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final raw = row['due_date'];
    if (raw == null || raw.toString().isEmpty) {
      return const Text('Due —', style: TextStyle(color: AppTheme.muted, fontSize: 13));
    }
    final overdue = row['is_overdue'] == true;
    final days = (row['overdue_days'] as num?)?.toInt() ?? 0;
    return Text(
      overdue
          ? 'Due ${formatDate(raw)} · $days day${days == 1 ? '' : 's'} overdue'
          : 'Due ${formatDate(raw)}',
      style: TextStyle(
        fontSize: 13,
        color: overdue ? AppTheme.danger : AppTheme.muted,
        fontWeight: overdue ? FontWeight.w600 : FontWeight.w400,
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(label, style: const TextStyle(color: AppTheme.muted)),
          ),
          Expanded(child: value),
        ],
      ),
    );
  }
}

class _ConstraintDetailSheet extends StatelessWidget {
  const _ConstraintDetailSheet({
    required this.row,
    required this.canUpdate,
    required this.canDelete,
    required this.onEdit,
    required this.onResolve,
    required this.onDelete,
  });

  final Map<String, dynamic> row;
  final bool canUpdate;
  final bool canDelete;
  final VoidCallback onEdit;
  final VoidCallback onResolve;
  final Future<void> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    final title = (row['title']?.toString().trim().isNotEmpty ?? false)
        ? row['title'].toString()
        : (constraintTypeLabels[row['type']?.toString()] ?? 'Constraint');
    final links = row['links'] is Map ? Map<String, dynamic>.from(row['links'] as Map) : const {};
    final resolution = row['resolution'] is Map
        ? Map<String, dynamic>.from(row['resolution'] as Map)
        : const {};
    final node = constraintNodeText(row['structure_node']);
    final taskTitle = row['task'] is Map ? row['task']['title']?.toString() ?? '' : '';
    final contractor = links['contractor'] is Map ? links['contractor']['name']?.toString() ?? '' : '';
    final item = links['item'] is Map ? links['item']['item_name']?.toString() ?? '' : '';
    final open = row['status'] == 'open' || row['status'] == 'in_progress';
    return Padding(
      padding: AppTheme.sheetPadding(context),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.report_gmailerrorred_outlined, color: AppTheme.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(row['description']?.toString() ?? '', style: const TextStyle(height: 1.4)),
            const SizedBox(height: 12),
            _Fact(label: 'Status', value: _StatusPill(status: row['status']?.toString())),
            _Fact(
              label: 'Type',
              value: Text(constraintTypeLabels[row['type']?.toString()] ?? row['type']?.toString() ?? '—'),
            ),
            _Fact(label: 'Owner', value: Text(constraintPersonLabel(row['owner']))),
            _Fact(label: 'Due', value: _DueText(row: row)),
            if (node.isNotEmpty) _Fact(label: 'Location', value: Text(node)),
            if (taskTitle.isNotEmpty) _Fact(label: 'Task', value: Text(taskTitle)),
            if (contractor.isNotEmpty) _Fact(label: 'Contractor', value: Text(contractor)),
            if (item.isNotEmpty) _Fact(label: 'Item', value: Text(item)),
            if (resolution['resolved_at'] != null)
              _Fact(
                label: 'Resolved',
                value: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(formatDate(resolution['resolved_at'])),
                    if ((resolution['remarks']?.toString() ?? '').isNotEmpty)
                      Text(
                        resolution['remarks'].toString(),
                        style: const TextStyle(color: AppTheme.muted, fontSize: 13),
                      ),
                  ],
                ),
              ),
            if (canUpdate || canDelete) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (canDelete)
                    OutlinedButton(
                      onPressed: onDelete,
                      style: OutlinedButton.styleFrom(foregroundColor: AppTheme.danger),
                      child: const Text('Delete'),
                    ),
                  if (canUpdate && open)
                    OutlinedButton(onPressed: onResolve, child: const Text('Resolve')),
                  if (canUpdate) FilledButton(onPressed: onEdit, child: const Text('Edit')),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ConstraintFormSheet extends StatefulWidget {
  const _ConstraintFormSheet({
    required this.projectId,
    required this.lockedTaskId,
    required this.editing,
    required this.presetStatus,
    required this.users,
    required this.tasks,
    required this.nodes,
  });

  final String projectId;
  final String lockedTaskId;
  final Map<String, dynamic>? editing;
  final String? presetStatus;
  final List<OptionItem> users;
  final List<OptionItem> tasks;
  final List<OptionItem> nodes;

  @override
  State<_ConstraintFormSheet> createState() => _ConstraintFormSheetState();
}

class _ConstraintFormSheetState extends State<_ConstraintFormSheet> {
  late final TextEditingController _description;
  late final TextEditingController _title;
  late final TextEditingController _remarks;
  late String _type;
  late String _status;
  late String _owner;
  late String _due;
  late String _task;
  late String _node;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final row = widget.editing;
    final resolution = row?['resolution'];
    _description = TextEditingController(text: row?['description']?.toString() ?? '');
    _title = TextEditingController(text: row?['title']?.toString() ?? '');
    _remarks = TextEditingController(
      text: resolution is Map ? (resolution['remarks']?.toString() ?? '') : '',
    );
    _type = row?['type']?.toString() ?? 'other';
    _status = widget.presetStatus ?? row?['status']?.toString() ?? 'open';
    _owner = idOf(row?['owner']) ?? '';
    _due = constraintInputDate(row?['due_date']);
    _task = widget.lockedTaskId.isNotEmpty ? widget.lockedTaskId : (idOf(row?['task']) ?? '');
    _node = idOf(row?['structure_node']) ?? '';
  }

  @override
  void dispose() {
    _description.dispose();
    _title.dispose();
    _remarks.dispose();
    super.dispose();
  }

  Future<void> _pick(String title, List<OptionItem> options, String selected, ValueChanged<String> apply) async {
    final picked = await showOptionPicker(context, title: title, options: options, selected: selected);
    if (picked == null || !mounted) return;
    setState(() => apply(picked.value));
  }

  Future<void> _pickDate() async {
    final initial = DateTime.tryParse(_due) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      final month = picked.month.toString().padLeft(2, '0');
      final day = picked.day.toString().padLeft(2, '0');
      _due = '${picked.year}-$month-$day';
    });
  }

  String _optionLabel(List<OptionItem> options, String value, String fallback) {
    for (final option in options) {
      if (option.value == value) return option.label;
    }
    return fallback;
  }

  Future<void> _save() async {
    if (_description.text.trim().isEmpty) {
      showPmsSnack(context, 'Description is required', error: true);
      return;
    }
    final body = constraintSaveBody(
      form: {
        'description': _description.text,
        'title': _title.text,
        'type': _type,
        'status': _status,
        'due_date': _due,
        'owner': _owner,
        'task': _task,
        'structure_node': _node,
        'resolution_remarks': _remarks.text,
      },
      editing: widget.editing,
    );
    setState(() => _saving = true);
    final isEdit = idOf(widget.editing) != null;
    try {
      final api = context.read<PmsServices>().constraints;
      if (isEdit) {
        await api.update(widget.projectId, idOf(widget.editing)!, body);
      } else {
        await api.create(widget.projectId, body);
      }
      if (!mounted) return;
      showPmsSnack(context, isEdit ? 'Constraint updated' : 'Constraint added');
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showPmsSnack(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.editing;
    final ownerOptions = [
      const OptionItem(value: '', label: 'Unassigned'),
      if (_owner.isNotEmpty && !widget.users.any((user) => user.value == _owner))
        OptionItem(value: _owner, label: constraintPersonLabel(editing?['owner'], fallback: 'Current owner')),
      ...widget.users,
    ];
    final taskOptions = [
      const OptionItem(value: '', label: 'None'),
      ...widget.tasks,
      if (_task.isNotEmpty && !widget.tasks.any((task) => task.value == _task))
        OptionItem(
          value: _task,
          label: editing?['task'] is Map
              ? (editing!['task']['title']?.toString() ?? 'Linked task')
              : 'Linked task',
        ),
    ];
    final nodeOptions = [
      const OptionItem(value: '', label: 'None'),
      if (_node.isNotEmpty && !widget.nodes.any((node) => node.value == _node))
        OptionItem(
          value: _node,
          label: constraintNodeText(editing?['structure_node']).isEmpty
              ? 'Linked location'
              : constraintNodeText(editing?['structure_node']),
        ),
      ...widget.nodes,
    ];
    return Padding(
      padding: AppTheme.sheetPadding(context),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              editing == null ? 'Add constraint' : 'Edit constraint',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _description,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            const SizedBox(height: 8),
            TextField(controller: _title, decoration: const InputDecoration(labelText: 'Title')),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: constraintTypeLabels.containsKey(_type) ? _type : 'other',
              decoration: const InputDecoration(labelText: 'Type'),
              items: [
                for (final entry in constraintTypeLabels.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (value) => setState(() => _type = value ?? 'other'),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: constraintStatusLabels.containsKey(_status) ? _status : 'open',
              decoration: const InputDecoration(labelText: 'Status'),
              items: [
                for (final entry in constraintStatusLabels.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (value) => setState(() => _status = value ?? 'open'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Owner'),
              subtitle: Text(_optionLabel(ownerOptions, _owner, 'Unassigned')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _pick('Owner', ownerOptions, _owner, (value) => _owner = value),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Due date'),
              subtitle: Text(_due.isEmpty ? 'None' : formatDate(_due)),
              trailing: _due.isEmpty
                  ? const Icon(Icons.chevron_right)
                  : IconButton(
                      tooltip: 'Clear due date',
                      onPressed: () => setState(() => _due = ''),
                      icon: const Icon(Icons.close),
                    ),
              onTap: _pickDate,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              enabled: widget.lockedTaskId.isEmpty,
              title: const Text('Task'),
              subtitle: Text(_optionLabel(taskOptions, _task, 'None')),
              trailing: const Icon(Icons.chevron_right),
              onTap: widget.lockedTaskId.isEmpty
                  ? () => _pick('Task', taskOptions, _task, (value) => _task = value)
                  : null,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Structure'),
              subtitle: Text(_optionLabel(nodeOptions, _node, 'None')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _pick('Structure', nodeOptions, _node, (value) => _node = value),
            ),
            TextField(
              controller: _remarks,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Resolution remarks'),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving ? null : () => Navigator.pop(context, false),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(_saving ? 'Saving…' : 'Save'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Short raise form from a task. The task, location and owner are filled in by the API.
Future<bool> showRaiseConstraintSheet(BuildContext context, Map<String, dynamic> task) async {
  final taskId = idOf(task);
  if (taskId == null) return false;
  final description = TextEditingController();
  final title = TextEditingController();
  var type = 'other';
  var due = '';
  var saving = false;
  final coordinator = constraintPersonLabel(task['coordinator'], fallback: '');
  final raised = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (context, setLocal) {
          return Padding(
            padding: AppTheme.sheetPadding(ctx),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.report_gmailerrorred_outlined, color: AppTheme.warning),
                      SizedBox(width: 8),
                      Text('Raise constraint', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    coordinator.isEmpty
                        ? 'On ${task['title'] ?? 'this task'}.'
                        : 'On ${task['title'] ?? 'this task'}. It goes to $coordinator (task coordinator).',
                    style: const TextStyle(color: AppTheme.muted),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: description,
                    maxLines: 3,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'What is blocking the work?',
                      hintText: 'e.g. Shuttering material not on site for the slab pour',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: title,
                    decoration: const InputDecoration(labelText: 'Title (optional)'),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: type,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: [
                      for (final entry in constraintTypeLabels.entries)
                        DropdownMenuItem(value: entry.key, child: Text(entry.value)),
                    ],
                    onChanged: (value) => setLocal(() => type = value ?? 'other'),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Needed by (optional)'),
                    subtitle: Text(due.isEmpty ? 'None' : formatDate(due)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: DateTime.tryParse(due) ?? DateTime.now(),
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (picked == null) return;
                      final month = picked.month.toString().padLeft(2, '0');
                      final day = picked.day.toString().padLeft(2, '0');
                      setLocal(() => due = '${picked.year}-$month-$day');
                    },
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: saving
                        ? null
                        : () async {
                            if (description.text.trim().isEmpty) {
                              showPmsSnack(ctx, 'Describe what is blocking the work', error: true);
                              return;
                            }
                            setLocal(() => saving = true);
                            final body = <String, dynamic>{
                              'description': description.text.trim(),
                              'type': type,
                              if (title.text.trim().isNotEmpty) 'title': title.text.trim(),
                              if (due.isNotEmpty) 'due_date': due,
                            };
                            try {
                              final created = await ctx.read<PmsServices>().constraints.raiseFromTask(taskId, body);
                              if (!ctx.mounted) return;
                              final owner = constraintPersonLabel(created['owner'], fallback: '');
                              showPmsSnack(
                                ctx,
                                owner.isEmpty
                                    ? 'Constraint raised'
                                    : 'Constraint raised and sent to $owner',
                              );
                              Navigator.pop(ctx, true);
                            } on ApiException catch (e) {
                              if (!ctx.mounted) return;
                              setLocal(() => saving = false);
                              showPmsSnack(ctx, e.message, error: true);
                            }
                          },
                    child: Text(saving ? 'Raising…' : 'Raise constraint'),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
  description.dispose();
  title.dispose();
  return raised == true;
}
