import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/form_validation_helpers.dart';
import '../../auth/providers/auth_provider.dart';
import '../../settings/utils/permissions.dart';
import '../services/pms_services.dart';
import '../utils/structure_access.dart';
import '../utils/structure_errors.dart';
import '../utils/structure_from_tasks.dart';
import '../utils/structure_nodes.dart';
import '../../org/org_session.dart';
import '../utils/tower_generate.dart';
import '../widgets/pms_widgets.dart';
import '../widgets/structure_detail_panel.dart';
import '../widgets/structure_tower_view.dart';
import 'apply_template_structure_screen.dart';
import 'structure_from_tasks_screen.dart';
import 'tower_generate_screen.dart';
import '../widgets/structure_form_widgets.dart';

class StructureTab extends StatefulWidget {
  const StructureTab({super.key, required this.projectId});

  final String projectId;

  @override
  State<StructureTab> createState() => _StructureTabState();
}

class _StructureTabState extends State<StructureTab> {
  bool _loading = true;
  bool _reordering = false;
  bool _noAccess = false;
  String? _error;
  List<Map<String, dynamic>> _roots = [];
  Map<String, dynamic> _summary = const {};
  final Set<String> _openIds = {};
  final _search = TextEditingController();
  String _view = 'towers';
  String _selectedId = '';
  String? _openTowerId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Set<String>? _visibleIds() {
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return null;
    final flat = flattenStructureNodes(_roots);
    final byId = <String, Map<String, dynamic>>{};
    for (final node in flat) {
      final id = idOf(node);
      if (id != null && id.isNotEmpty) byId[id] = node;
    }
    final keep = <String>{};
    for (final node in flat) {
      final label = node['label']?.toString() ?? '';
      final hay = '$label ${node['code'] ?? ''} ${node['category'] ?? ''}'.toLowerCase();
      if (!hay.contains(q)) continue;
      var cur = node;
      while (true) {
        final id = idOf(cur);
        if (id == null || id.isEmpty) break;
        keep.add(id);
        final parentId = idOf(cur['parent']);
        if (parentId == null || parentId.isEmpty) break;
        final parent = byId[parentId];
        if (parent == null) break;
        cur = parent;
      }
    }
    return keep;
  }

  bool _canApplyTemplate(Permissions perms) {
    final org = context.read<OrgSession>();
    return org.hasModule('project_management', 'templates') &&
        perms.can('projecttemplate', 'read') &&
        perms.can('task', 'create');
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
        _noAccess = false;
      });
    }
    try {
      final data = await context.read<PmsServices>().structure.tree(
            widget.projectId,
            flat: true,
          );
      if (!mounted) return;
      setState(() {
        _roots = structureTreeRoots(data);
        _summary = data['summary'] is Map
            ? Map<String, dynamic>.from(data['summary'] as Map)
            : const {};
        _loading = false;
        _reordering = false;
        _error = null;
        _noAccess = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      final error = readStructureError(e);
      setState(() {
        _noAccess = error.isNoAccess;
        _error = error.isNotFound ? error.notFoundMessage : error.message;
        _loading = false;
        _reordering = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
        _reordering = false;
      });
    }
  }

  void _selectNode(String? id) {
    setState(() => _selectedId = id ?? '');
  }

  void _openAdd(String type, [Map<String, dynamic>? parent]) {
    final parentId = parent != null ? idOf(parent) : null;
    _editNode(parentId: parentId, initialType: type);
  }

  void _expandAll() {
    final flat = flattenStructureNodes(_roots);
    setState(() {
      for (final node in flat) {
        if (structureChildNodes(node).isEmpty) continue;
        final id = idOf(node);
        if (id != null && id.isNotEmpty) _openIds.add(id);
      }
    });
  }

  void _collapseAll() => setState(_openIds.clear);

  Future<void> _editNode({
    Map<String, dynamic>? existing,
    String? parentId,
    String? initialType,
  }) async {
    final perms = Permissions(context.read<AuthProvider>().user);
    final creating = existing == null;
    if (creating && !canStructureAction(perms, 'create')) return;
    if (!creating && !canStructureAction(perms, 'update')) return;

    final flat = flattenStructureNodes(_roots);
    final result = await showModalBottomSheet<Object?>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _NodeDialog(
        existing: existing,
        parentId: parentId ?? idOf(existing?['parent']),
        initialType: initialType,
        lockType: creating &&
            initialType != null &&
            structureNodeTypeLabels.containsKey(initialType),
        nodes: flat,
        onSave: (payload) async {
          if (!mounted) return null;
          try {
            final api = context.read<PmsServices>().structure;
            if (creating) {
              await api.createNode(widget.projectId, payload);
            } else {
              final id = idOf(existing);
              if (id == null || id.isEmpty) {
                return readStructureError(
                  ApiException(statusCode: 404, message: 'Not found'),
                );
              }
              await api.updateNode(widget.projectId, id, payload);
            }
            return null;
          } on ApiException catch (e) {
            return readStructureError(e);
          }
        },
      ),
    );
    if (!mounted || result == null) return;
    if (result is StructureApiError) {
      if (result.isNoAccess) {
        setState(() {
          _noAccess = true;
          _error = result.message;
        });
        return;
      }
      if (result.isNotFound) {
        showPmsSnack(context, result.notFoundMessage, error: true);
        await _load(silent: true);
      }
      return;
    }
    if (creating && parentId != null && parentId.isNotEmpty) {
      _openIds.add(parentId);
    }
    await _load(silent: true);
    if (!mounted) return;
    showPmsSnack(context, creating ? 'Node added.' : 'Node updated.');
  }

  void _toggleOpen(String id) {
    setState(() {
      if (!_openIds.remove(id)) _openIds.add(id);
    });
  }

  Future<void> _deleteNode(Map<String, dynamic> node) async {
    final perms = Permissions(context.read<AuthProvider>().user);
    if (!canStructureAction(perms, 'delete')) return;
    final id = idOf(node);
    if (id == null || id.isEmpty) return;
    final ok = await confirmAction(
      context,
      title: 'Delete node?',
      message: structureDeleteMessage(node),
      confirmLabel: 'Delete',
    );
    if (!ok || !mounted) return;
    await _deleteWithConflicts(id);
  }

  /// 409 delete: confirm `cascade`, then `unlink_tasks`, and retry with those flags.
  Future<void> _deleteWithConflicts(String id) async {
    if (!mounted) return;
    final api = context.read<PmsServices>().structure;
    var cascade = false;
    var unlinkTasks = false;
    while (mounted) {
      try {
        final result = await api.deleteNode(
              widget.projectId,
              id,
              cascade: cascade,
              unlinkTasks: unlinkTasks,
            );
        if (!mounted) return;
        final deleted = asNum(result['deleted_nodes'])?.toInt() ?? 0;
        final unlinked = asNum(result['unlinked_tasks'])?.toInt() ?? 0;
        if (deleted > 0 || unlinked > 0) {
          final taskNote = unlinked > 0 ? ' Unlinked $unlinked task(s).' : '';
          showPmsSnack(context, 'Removed $deleted node(s).$taskNote');
        }
        await _load(silent: true);
        return;
      } on ApiException catch (e) {
        if (!mounted) return;
        final error = readStructureError(e);
        if (error.isNoAccess) {
          setState(() {
            _noAccess = true;
            _error = error.message;
          });
          return;
        }
        if (error.isNotFound) {
          showPmsSnack(context, error.notFoundMessage, error: true);
          await _load(silent: true);
          return;
        }
        if (error.needsCascade && !cascade) {
          final confirmed = await confirmAction(
            context,
            title: 'Delete child nodes?',
            message: error.messageFor('cascade'),
            confirmLabel: 'Delete',
          );
          if (!confirmed || !mounted) return;
          cascade = true;
          continue;
        }
        if (error.needsUnlinkTasks && !unlinkTasks) {
          final confirmed = await confirmAction(
            context,
            title: 'Unlink tasks?',
            message: error.messageFor('unlink_tasks'),
            confirmLabel: 'Unlink',
          );
          if (!confirmed || !mounted) return;
          unlinkTasks = true;
          continue;
        }
        showPmsSnack(context, error.message, error: true);
        return;
      }
    }
  }

  Future<Object?> _previewFromTasks() async {
    try {
      final data = await context.read<PmsServices>().structure.fromTasks(
            widget.projectId,
            preview: true,
          );
      if (fromTasksPreviewAccepted(data)) return data;
      return readStructureError(
        ApiException(
          statusCode: 400,
          message: 'Nothing was detected in the task titles',
        ),
      );
    } on ApiException catch (e) {
      return readStructureError(e);
    }
  }

  Future<Object?> _commitFromTasks() async {
    try {
      return await context.read<PmsServices>().structure.fromTasks(
            widget.projectId,
            preview: false,
          );
    } on ApiException catch (e) {
      return readStructureError(e);
    }
  }

  Future<Object?> _previewTower(Map<String, dynamic> payload) async {
    try {
      final remote = await context.read<PmsServices>().structure.generateTower(
            widget.projectId,
            payload,
          );
      if (towerSpecPreview(remote)) return remote;
      return readStructureError(
        ApiException(statusCode: 400, message: 'Preview did not return a plan'),
      );
    } on ApiException catch (e) {
      return readStructureError(e);
    }
  }

  Future<Object?> _commitTower(Map<String, dynamic> payload) async {
    try {
      final remote = await context.read<PmsServices>().structure.generateTower(
            widget.projectId,
            payload,
            preview: false,
          );
      if (towerSpecCommit(remote)) return remote;
      return readStructureError(
        ApiException(statusCode: 400, message: 'Create did not complete'),
      );
    } on ApiException catch (e) {
      return readStructureError(e);
    }
  }

  Future<void> _applyTemplate() async {
    final result = await openStructureFlow<Object?>(
      context,
      ApplyTemplateStructureScreen(projectId: widget.projectId),
    );
    if (!mounted || result == null) return;
    if (result is StructureApiError) {
      if (result.isNoAccess) {
        setState(() {
          _noAccess = true;
          _error = result.message;
        });
      } else if (result.isNotFound) {
        showPmsSnack(context, result.notFoundMessage, error: true);
        await _load(silent: true);
      }
      return;
    }
    if (result is Map) {
      showPmsSnack(context, 'Template applied to selected locations.');
      await _load(silent: true);
    }
  }

  Future<void> _fromTasks() async {
    final result = await openStructureFlow<Object?>(
      context,
      StructureFromTasksScreen(
        onPreview: _previewFromTasks,
        onCommit: _commitFromTasks,
      ),
    );
    if (!mounted || result == null) return;
    if (result is StructureApiError) {
      if (result.isNoAccess) {
        setState(() {
          _noAccess = true;
          _error = result.message;
        });
      } else if (result.isNotFound) {
        showPmsSnack(context, result.notFoundMessage, error: true);
        await _load(silent: true);
      }
      return;
    }
    final data = result is Map ? Map<String, dynamic>.from(result) : const <String, dynamic>{};
    final created = asNum(data['created_nodes'])?.toInt() ?? 0;
    final linked = asNum(data['linked_tasks'])?.toInt() ?? 0;
    showPmsSnack(
      context,
      fromTasksResultMessage(createdNodes: created, linkedTasks: linked),
    );
    await _load(silent: true);
  }

  Future<void> _generate() async {
    final result = await openStructureFlow<Object?>(
      context,
      TowerGenerateScreen(
        onPreview: _previewTower,
        onCreate: _commitTower,
      ),
    );
    if (!mounted || result == null) return;
    if (result is StructureApiError) {
      if (result.isNoAccess) {
        setState(() {
          _noAccess = true;
          _error = result.message;
        });
      } else if (result.isNotFound) {
        showPmsSnack(context, result.notFoundMessage, error: true);
        await _load(silent: true);
      }
      return;
    }
    showPmsSnack(context, 'Tower added.');
    await _load(silent: true);
  }

  Future<void> _reorder(
    String? parentId,
    List<Map<String, dynamic>> siblings,
    int oldIndex,
    int newIndex,
  ) async {
    if (_reordering) return;
    if (oldIndex == newIndex) return;
    final next = [...siblings];
    final moved = next.removeAt(oldIndex);
    next.insert(newIndex, moved);
    final ids = <String>[];
    for (final node in next) {
      final id = idOf(node);
      if (id == null || id.isEmpty) return;
      ids.add(id);
    }
    setState(() {
      _roots = reorderStructureSiblings(_roots, parentId, ids);
      _reordering = true;
    });
    try {
      await context.read<PmsServices>().structure.reorder(
            widget.projectId,
            parentId: parentId,
            nodeIds: ids,
          );
      if (!mounted) return;
      await _load(silent: true);
    } on ApiException catch (e) {
      if (!mounted) return;
      final error = readStructureError(e);
      if (error.isNoAccess) {
        setState(() {
          _noAccess = true;
          _error = error.message;
          _reordering = false;
        });
        return;
      }
      showPmsSnack(
        context,
        error.isNotFound ? error.notFoundMessage : error.message,
        error: true,
      );
      await _load(silent: true);
    } catch (e) {
      if (!mounted) return;
      showPmsSnack(context, e.toString(), error: true);
      setState(() => _reordering = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final perms = Permissions(context.watch<AuthProvider>().user);
    final canCreate = canStructureAction(perms, 'create');
    final canUpdate = canStructureAction(perms, 'update');
    final canDelete = canStructureAction(perms, 'delete');

    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_noAccess) {
      return NoAccessNotice(
        message: _error ?? 'You are not assigned to this project\'s site',
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: ErrorBanner(message: _error!, onRetry: _load),
      );
    }

    final canApply = _canApplyTemplate(perms) && canCreate && _roots.isNotEmpty;
    final selected = findStructureNode(_roots, _selectedId);
    final visible = _visibleIds();

    if (_roots.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          _StructureHeader(canCreate: canCreate, canApply: canApply, actions: _topActions(canCreate, canApply)),
          const SizedBox(height: 24),
          const Icon(Icons.apartment_outlined, size: 48, color: AppTheme.muted),
          const SizedBox(height: 12),
          const Text(
            'Set up this project\'s buildings and floors',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            canCreate
                ? 'Generate a whole tower, build from task titles, or add each part by hand.'
                : 'No structure has been set up for this project yet.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.muted),
          ),
          if (canCreate) ...[
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _generate,
                  icon: const Icon(Icons.auto_fix_high_outlined, size: 18),
                  label: const Text('Generate a tower'),
                ),
                OutlinedButton(
                  onPressed: _fromTasks,
                  child: const Text('Build from task titles'),
                ),
                OutlinedButton(
                  onPressed: () => _openAdd('building'),
                  child: const Text('Add manually'),
                ),
              ],
            ),
          ],
        ],
      );
    }

    final detail = StructureDetailPanel(
      node: selected,
      canCreate: canCreate,
      canUpdate: canUpdate,
      canDelete: canDelete,
      onAddChild: (type, parent) => _openAdd(type, parent),
      onEdit: () => _editNode(existing: selected),
      onDelete: () {
        if (selected != null) _deleteNode(selected);
      },
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked = constraints.maxWidth < 720;
        final toolbar = _StructureToolbar(
          view: _view,
          canUpdate: canUpdate,
          search: _search,
          onViewChanged: (v) => setState(() => _view = v),
          onExpandAll: _expandAll,
          onCollapseAll: _collapseAll,
          onSearchChanged: () => setState(() {}),
        );

        Widget treeBody;
        if (_view == 'towers') {
          treeBody = StructureTowerView(
            roots: _roots,
            openTowerId: _openTowerId,
            selectedId: _selectedId,
            onOpenTower: (id) => setState(() => _openTowerId = id),
            onSelect: _selectNode,
            onAdd: (type, parent) => _openAdd(type, parent),
            onEdit: canUpdate ? (node) => _editNode(existing: node) : null,
            canCreate: canCreate,
            canUpdate: canUpdate,
          );
        } else if (visible != null && visible.isEmpty) {
          treeBody = Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Nothing matches "${_search.text.trim()}".',
              style: const TextStyle(color: AppTheme.muted),
            ),
          );
        } else {
          treeBody = _SiblingList(
            nodes: _roots,
            parentId: null,
            depth: 0,
            openIds: visible == null ? _openIds : {..._openIds, ...visible},
            visibleIds: visible,
            selectedId: _selectedId,
            canUpdate: canUpdate,
            canDelete: canDelete,
            canCreate: canCreate,
            canDrag: canUpdate && !_reordering && visible == null,
            onToggle: _toggleOpen,
            onSelect: _selectNode,
            onEdit: (item) => _editNode(existing: item),
            onDelete: _deleteNode,
            onAddChild: (item) {
              final childTypes = structureChildTypes(item['type']?.toString());
              _editNode(
                parentId: idOf(item),
                initialType: childTypes.length == 1 ? childTypes.first : null,
              );
            },
            onReorder: _reorder,
          );
        }

        final treeCard = DecoratedBox(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            border: Border.all(color: AppTheme.border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [toolbar, treeBody],
            ),
          ),
        );

        final bodyRow = stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [treeCard, const SizedBox(height: 12), detail],
              )
            : IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 3, child: treeCard),
                    const SizedBox(width: 12),
                    Expanded(flex: 2, child: detail),
                  ],
                ),
              );

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            _StructureHeader(
              canCreate: canCreate,
              canApply: canApply,
              actions: _topActions(canCreate, canApply),
            ),
            const SizedBox(height: 12),
            StructureKpiRow(summary: _summary),
            const SizedBox(height: 12),
            bodyRow,
          ],
        );
      },
    );
  }

  List<Widget> _topActions(bool canCreate, bool canApply) {
    if (!canCreate && !canApply) return const [];
    return [
      if (canApply)
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: _applyTemplate,
          icon: const Icon(Icons.bolt_outlined, size: 18),
          label: const Text('Apply template'),
        ),
      if (canCreate) ...[
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: _fromTasks,
          icon: const Icon(Icons.checklist_outlined, size: 18),
          label: const Text('Build from tasks'),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: _generate,
          icon: const Icon(Icons.auto_fix_high_outlined, size: 18),
          label: const Text('Generate tower'),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: () => _openAdd('external_area'),
          icon: const Icon(Icons.park_outlined, size: 18),
          label: const Text('Add external area'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: () => _openAdd('building'),
          icon: const Icon(Icons.add),
          label: const Text('Add building'),
        ),
      ],
    ];
  }
}

class _StructureToolbar extends StatelessWidget {
  const _StructureToolbar({
    required this.view,
    required this.canUpdate,
    required this.search,
    required this.onViewChanged,
    required this.onExpandAll,
    required this.onCollapseAll,
    required this.onSearchChanged,
  });

  final String view;
  final bool canUpdate;
  final TextEditingController search;
  final ValueChanged<String> onViewChanged;
  final VoidCallback onExpandAll;
  final VoidCallback onCollapseAll;
  final VoidCallback onSearchChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StructureViewToggle(view: view, onChanged: onViewChanged),
              if (view == 'list') ...[
                TextButton(onPressed: onExpandAll, child: const Text('Expand all')),
                TextButton(onPressed: onCollapseAll, child: const Text('Collapse')),
              ],
            ],
          ),
        ),
        if (view == 'list')
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: TextField(
              controller: search,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search by name, code or category',
                isDense: true,
              ),
              onChanged: (_) => onSearchChanged(),
            ),
          ),
        if (view == 'list' && canUpdate)
          const Padding(
            padding: EdgeInsets.only(left: 12, bottom: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Drag a row to reorder', style: TextStyle(fontSize: 11, color: AppTheme.muted)),
            ),
          ),
      ],
    );
  }
}

class _StructureHeader extends StatelessWidget {
  const _StructureHeader({
    required this.canCreate,
    required this.canApply,
    required this.actions,
  });

  final bool canCreate;
  final bool canApply;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Project structure',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        const Text(
          'Buildings, floors, units, cores and external areas. Tasks link to these parts, and the 3D model is drawn from them.',
          style: TextStyle(color: AppTheme.muted, fontSize: 13),
        ),
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: actions),
        ],
      ],
    );
  }
}

class _SiblingList extends StatelessWidget {
  const _SiblingList({
    required this.nodes,
    required this.parentId,
    required this.depth,
    required this.openIds,
    this.visibleIds,
    required this.selectedId,
    required this.onToggle,
    required this.onSelect,
    required this.canUpdate,
    required this.canDelete,
    required this.canCreate,
    required this.canDrag,
    required this.onEdit,
    required this.onDelete,
    required this.onAddChild,
    required this.onReorder,
  });

  final List<Map<String, dynamic>> nodes;
  final String? parentId;
  final int depth;
  final Set<String> openIds;
  final Set<String>? visibleIds;
  final String selectedId;
  final ValueChanged<String> onToggle;
  final ValueChanged<String> onSelect;
  final bool canUpdate;
  final bool canDelete;
  final bool canCreate;
  final bool canDrag;
  final ValueChanged<Map<String, dynamic>> onEdit;
  final ValueChanged<Map<String, dynamic>> onDelete;
  final ValueChanged<Map<String, dynamic>> onAddChild;
  final void Function(String? parentId, List<Map<String, dynamic>> siblings, int oldIndex, int newIndex)
      onReorder;

  @override
  Widget build(BuildContext context) {
    final shown = sortStructureChildren(nodes);
    final drag = canDrag && shown.where((node) => node['type'] != 'floor').length > 1;
    Widget block(Map<String, dynamic> node, int index) {
      final id = idOf(node);
      final filtered = visibleIds != null && (id == null || !visibleIds!.contains(id));
      if (filtered) return const SizedBox.shrink();
      final children = structureChildNodes(node);
      final open = id != null && openIds.contains(id);
      return Column(
        key: ValueKey(id ?? '$depth-$index'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _NodeTile(
            node: node,
            depth: depth,
            index: index,
            expanded: open,
            selected: id != null && id == selectedId,
            canDrag: drag && node['type'] != 'floor',
            canUpdate: canUpdate,
            canDelete: canDelete,
            canCreate: canCreate,
            onToggle: children.isNotEmpty && id != null ? () => onToggle(id) : null,
            onSelect: id != null ? () => onSelect(id) : null,
            onEdit: () => onEdit(node),
            onDelete: () => onDelete(node),
            onAddChild: () => onAddChild(node),
          ),
          if (children.isNotEmpty && open)
            _SiblingList(
              nodes: children,
              parentId: id,
              depth: depth + 1,
              openIds: openIds,
              visibleIds: visibleIds,
              selectedId: selectedId,
              onToggle: onToggle,
              onSelect: onSelect,
              canUpdate: canUpdate,
              canDelete: canDelete,
              canCreate: canCreate,
              canDrag: canDrag,
              onEdit: onEdit,
              onDelete: onDelete,
              onAddChild: onAddChild,
              onReorder: onReorder,
            ),
        ],
      );
    }

    final children = [for (var i = 0; i < shown.length; i++) block(shown[i], i)];
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
    if (!drag) return column;
    return _InlineReorder(
      onReorder: (oldIndex, newIndex) => onReorder(parentId, shown, oldIndex, newIndex),
      children: children,
    );
  }
}

class _ReorderDrag {
  const _ReorderDrag(this.token, this.index);

  final Object token;
  final int index;
}

class _ReorderScope extends InheritedWidget {
  const _ReorderScope({required this.token, required super.child});

  final Object token;

  static Object? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<_ReorderScope>()?.token;
  }

  @override
  bool updateShouldNotify(_ReorderScope oldWidget) => token != oldWidget.token;
}

/// Sibling reorder that stays inside the parent list. A nested
/// [ReorderableListView] paints its rows outside that list.
class _InlineReorder extends StatefulWidget {
  const _InlineReorder({required this.onReorder, required this.children});

  final void Function(int oldIndex, int newIndex) onReorder;
  final List<Widget> children;

  @override
  State<_InlineReorder> createState() => _InlineReorderState();
}

class _InlineReorderState extends State<_InlineReorder> {
  final Object _token = Object();

  @override
  Widget build(BuildContext context) {
    return _ReorderScope(
      token: _token,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < widget.children.length; i++)
            DragTarget<_ReorderDrag>(
              onWillAcceptWithDetails: (details) =>
                  details.data.token == _token && details.data.index != i,
              onAcceptWithDetails: (details) {
                final from = details.data.index;
                if (details.data.token != _token || from == i) return;
                widget.onReorder(from, i);
              },
              builder: (context, candidate, _) {
                return DecoratedBox(
                  decoration: BoxDecoration(
                    border: candidate.isEmpty
                        ? null
                        : const Border(top: BorderSide(color: AppTheme.brand, width: 2)),
                  ),
                  child: widget.children[i],
                );
              },
            ),
        ],
      ),
    );
  }
}

class _NodeTile extends StatelessWidget {
  const _NodeTile({
    required this.node,
    required this.depth,
    required this.index,
    required this.expanded,
    required this.selected,
    required this.onToggle,
    required this.onSelect,
    required this.canDrag,
    required this.canUpdate,
    required this.canDelete,
    required this.canCreate,
    required this.onEdit,
    required this.onDelete,
    required this.onAddChild,
  });

  final Map<String, dynamic> node;
  final int depth;
  final int index;
  final bool expanded;
  final bool selected;
  final VoidCallback? onToggle;
  final VoidCallback? onSelect;
  final bool canDrag;
  final bool canUpdate;
  final bool canDelete;
  final bool canCreate;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onAddChild;

  @override
  Widget build(BuildContext context) {
    final type = node['type']?.toString() ?? '';
    final tasks = structureTaskCount(node);
    final name = node['name']?.toString().trim() ?? '';
    return Material(
      color: selected ? AppTheme.brandLight : Colors.transparent,
      child: ListTile(
      contentPadding: EdgeInsets.only(left: 8.0 + (depth * 16), right: 4),
      onTap: onSelect,
      title: Row(
        children: [
          if (onToggle != null)
            InkWell(
              onTap: onToggle,
              child: Icon(expanded ? Icons.expand_more : Icons.chevron_right, size: 20),
            ),
          Expanded(child: Text(name.isEmpty ? 'Node' : name)),
          if (tasks > 0)
            Container(
              margin: const EdgeInsets.only(left: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$tasks',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
        ],
      ),
      subtitle: Text(_subtitle(type)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (canDrag) _dragHandle(context, name),
          if (canCreate && structureAcceptsChildren(type))
            IconButton(
              tooltip: 'Add',
              visualDensity: VisualDensity.compact,
              onPressed: onAddChild,
              icon: const Icon(Icons.add),
            ),
          if (canUpdate)
            IconButton(
              tooltip: 'Edit',
              visualDensity: VisualDensity.compact,
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined),
            ),
          if (canDelete)
            IconButton(
              tooltip: 'Delete',
              visualDensity: VisualDensity.compact,
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline, color: AppTheme.danger),
            ),
        ],
      ),
    ),
    );
  }

  Widget _dragHandle(BuildContext context, String name) {
    final handle = const Tooltip(
      message: 'Reorder',
      child: Icon(Icons.drag_handle),
    );
    final token = _ReorderScope.maybeOf(context);
    if (token == null) return handle;
    return LongPressDraggable<_ReorderDrag>(
      data: _ReorderDrag(token, index),
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Material(
        elevation: 3,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(name.isEmpty ? 'Node' : name),
        ),
      ),
      child: handle,
    );
  }

  String _subtitle(String type) {
    final parts = <String>[structureNodeTypeLabels[type] ?? type];
    if (type == 'floor') {
      final level = asNum(node['level_number']);
      if (level != null) {
        parts.add('level ${level == level.roundToDouble() ? level.toInt() : level}');
      }
    }
    if (type == 'core') {
      final from = asNum(node['from_level']);
      final to = asNum(node['to_level']);
      if (from != null && to != null) {
        final fromText = from == from.roundToDouble() ? from.toInt() : from;
        final toText = to == to.roundToDouble() ? to.toInt() : to;
        parts.add('levels $fromText–$toText');
      }
    }
    final category = node['category']?.toString().trim() ?? '';
    if (category.isNotEmpty) parts.add(category);
    return parts.join(' · ');
  }
}

class _NodeDialog extends StatefulWidget {
  const _NodeDialog({
    required this.nodes,
    required this.onSave,
    this.existing,
    this.parentId,
    this.initialType,
    this.lockType = false,
  });

  final Map<String, dynamic>? existing;
  final String? parentId;
  final String? initialType;
  final bool lockType;
  final List<Map<String, dynamic>> nodes;

  /// Null when the node was saved. A [StructureApiError] stays on screen when
  /// the user can fix it, and closes the dialog for no-access or not-found.
  final Future<StructureApiError?> Function(Map<String, dynamic> payload) onSave;

  @override
  State<_NodeDialog> createState() => _NodeDialogState();
}

class _NodeDialogState extends State<_NodeDialog> {
  late final TextEditingController _name;
  late final TextEditingController _code;
  late final TextEditingController _category;
  late final TextEditingController _level;
  late final TextEditingController _fromLevel;
  late final TextEditingController _toLevel;
  late String _type;
  String? _parentId;
  final _fields = FieldErrors();
  String? _banner;
  bool _saving = false;

  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _name = TextEditingController(text: existing?['name']?.toString() ?? '');
    _code = TextEditingController(text: existing?['code']?.toString() ?? '');
    _category = TextEditingController(text: existing?['category']?.toString() ?? '');
    _level = TextEditingController(text: _levelText(existing?['level_number']));
    _fromLevel = TextEditingController(text: _levelText(existing?['from_level']));
    _toLevel = TextEditingController(text: _levelText(existing?['to_level']));
    if (existing != null) {
      _type = existing['type']?.toString() ?? 'building';
    } else if (widget.initialType != null &&
        structureNodeTypeLabels.containsKey(widget.initialType)) {
      _type = widget.initialType!;
    } else {
      _type = structureChildType(_typeOf(widget.parentId));
    }
    if (!_editing && !structureNodeTypeLabels.containsKey(_type)) _type = 'building';
    _parentId = widget.parentId;
    if (!structureTypeAllowsParent(_type)) _parentId = null;
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _category.dispose();
    _level.dispose();
    _fromLevel.dispose();
    _toLevel.dispose();
    super.dispose();
  }

  String _levelText(dynamic value) {
    final number = asNum(value);
    if (number == null) return '';
    if (number == number.roundToDouble()) return number.toInt().toString();
    return number.toString();
  }

  String? _typeOf(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final node in widget.nodes) {
      if (idOf(node) == id) return node['type']?.toString();
    }
    return null;
  }

  List<Map<String, dynamic>> _parentChoices() {
    if (!structureTypeAllowsParent(_type)) return const [];
    final selfId = idOf(widget.existing);
    final blocked = selfId == null
        ? const <String>{}
        : {selfId, ...structureDescendantIds(selfId, widget.nodes)};
    final requiredParent = structureRequiredParentType(_type);
    return [
      for (final node in widget.nodes)
        if (idOf(node) != null && !blocked.contains(idOf(node)))
          if (requiredParent != null && node['type']?.toString() == requiredParent) node,
    ];
  }

  Future<void> _submit() async {
    if (_saving) return;
    _fields.clear();
    final selfId = idOf(widget.existing);
    final blocked = selfId == null
        ? const <String>{}
        : {selfId, ...structureDescendantIds(selfId, widget.nodes)};
    final write = _editing
        ? structurePatchBody(
            existing: widget.existing!,
            parentId: _parentId,
            parentType: _typeOf(_parentId),
            name: _name.text,
            code: _code.text,
            category: _category.text,
            levelText: _level.text,
            fromLevelText: _fromLevel.text,
            toLevelText: _toLevel.text,
            blockedParentIds: blocked,
          )
        : structureCreateBody(
            type: _type,
            parentId: _parentId,
            parentType: _typeOf(_parentId),
            name: _name.text,
            code: _code.text,
            category: _category.text,
            levelText: _level.text,
            fromLevelText: _fromLevel.text,
            toLevelText: _toLevel.text,
          );
    if (!write.isValid) {
      setState(() {
        _banner = null;
        _fields.merge(write.errors);
      });
      return;
    }
    final payload = write.payload!;
    if (payload.isEmpty) {
      Navigator.pop(context, true);
      return;
    }

    setState(() {
      _saving = true;
      _banner = null;
    });
    final error = await widget.onSave(payload);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
      return;
    }
    if (error.isNoAccess || error.isNotFound) {
      Navigator.pop(context, error);
      return;
    }
    setState(() {
      _saving = false;
      _banner = error.message;
      if (error.highlightFields) _fields.merge(error.fieldMessages);
    });
  }

  String get _typeLabel => structureNodeTypeLabels[_type] ?? 'Node';

  String get _title =>
      _editing ? 'Edit ${_typeLabel.toLowerCase()}' : 'Add ${_typeLabel.toLowerCase()}';

  String get _submitLabel =>
      _saving ? 'Saving…' : (_editing ? 'Save changes' : 'Add ${_typeLabel.toLowerCase()}');

  @override
  Widget build(BuildContext context) {
    final parents = _parentChoices();
    final parentValue = parents.any((node) => idOf(node) == _parentId) ? _parentId : null;
    final typeChoices = _editing || widget.lockType
        ? <String>[_type]
        : () {
            if (widget.parentId != null && widget.parentId!.isNotEmpty) {
              final types = structureChildTypes(_typeOf(widget.parentId));
              if (types.isNotEmpty) return types;
            }
            return structureNodeTypeLabels.keys.toList();
          }();
    final showType = !_editing && !widget.lockType && typeChoices.length > 1;
    final suggestions = structureCategorySuggestions[_type] ?? const <String>[];
    final nameHint = structureNamePlaceholders[_type];
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final simpleTopLevel =
        !_editing && _type == 'building' && !structureTypeAllowsParent(_type);
    final sheetHeight = _editing
        ? 0.88
        : simpleTopLevel
            ? 0.52
            : showType
                ? 0.72
                : 0.62;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: DraggableScrollableSheet(
        initialChildSize: sheetHeight,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, scrollController) {
          return Material(
            color: AppTheme.card,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(_title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: _saving ? null : () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: AppTheme.formPadding,
                    children: [
                      if (_banner != null || _fields.hasErrors) ...[
                        ValidationSummaryBanner(
                          messages: [
                            ?_banner,
                            for (final message in _fields.messages)
                              if (message != _banner) message,
                          ],
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (structureTypeAllowsParent(_type)) ...[
                        if (parents.isEmpty)
                          InputDecorator(
                            decoration: InputDecoration(
                              labelText: _editing ? 'Parent (change to move) *' : 'Parent *',
                              errorText: _fields['parent'],
                            ),
                            child: const Text('No matching parent'),
                          )
                        else
                          DropdownButtonFormField<String?>(
                            key: ValueKey('parent-$_type-$parentValue'),
                            value: parentValue,
                            decoration: InputDecoration(
                              labelText: _editing ? 'Parent (change to move) *' : 'Parent *',
                              errorText: _fields['parent'],
                            ),
                            items: [
                              if (parentValue == null)
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('Select…'),
                                ),
                              for (final node in parents)
                                DropdownMenuItem<String?>(
                                  value: idOf(node),
                                  child: Text(node['label']?.toString() ?? node['name']?.toString() ?? 'Node'),
                                ),
                            ],
                            onChanged: _saving
                                ? null
                                : (value) => setState(() {
                                      _parentId = value;
                                      _fields.set('parent', null);
                                    }),
                          ),
                        const SizedBox(height: 12),
                      ],
                      if (_type == 'floor') ...[
                        TextField(
                          controller: _level,
                          keyboardType: const TextInputType.numberWithOptions(signed: true),
                          decoration: InputDecoration(
                            labelText: 'Level *',
                            helperText: 'e.g. 0 for ground, -1 for basement',
                            errorText: _fields['level_number'],
                          ),
                          onChanged: (_) {
                            if (_fields['level_number'] != null) {
                              setState(() => _fields.set('level_number', null));
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (showType) ...[
                        DropdownButtonFormField<String>(
                          key: ValueKey('type-$_type'),
                          value: _type,
                          decoration: InputDecoration(
                            labelText: 'Type',
                            errorText: _fields['type'],
                          ),
                          items: [
                            for (final type in typeChoices)
                              DropdownMenuItem(
                                value: type,
                                child: Text(structureNodeTypeLabels[type] ?? type),
                              ),
                          ],
                          onChanged: _saving
                              ? null
                              : (value) {
                                  if (value == null) return;
                                  setState(() {
                                    _type = value;
                                    _fields.set('type', null);
                                    if (!structureTypeAllowsParent(value) ||
                                        !_parentChoices().any((node) => idOf(node) == _parentId)) {
                                      _parentId = null;
                                    }
                                  });
                                },
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: _name,
                        autofocus: true,
                        decoration: InputDecoration(
                          labelText: _type == 'floor' ? 'Name' : 'Name *',
                          hintText: nameHint != null ? 'e.g. $nameHint' : null,
                          helperText: _type == 'floor'
                              ? 'Leave blank for Ground Floor, Floor 5, or Basement 2.'
                              : null,
                          errorText: _fields['name'],
                        ),
                        onChanged: (_) {
                          if (_fields['name'] != null) setState(() => _fields.set('name', null));
                        },
                      ),
                      if (_type == 'core') ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _fromLevel,
                                keyboardType: const TextInputType.numberWithOptions(signed: true),
                                decoration: InputDecoration(
                                  labelText: 'From level *',
                                  errorText: _fields['from_level'],
                                ),
                                onChanged: (_) {
                                  if (_fields['from_level'] != null) {
                                    setState(() => _fields.set('from_level', null));
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextField(
                                controller: _toLevel,
                                keyboardType: const TextInputType.numberWithOptions(signed: true),
                                decoration: InputDecoration(
                                  labelText: 'To level *',
                                  errorText: _fields['to_level'],
                                ),
                                onChanged: (_) {
                                  if (_fields['to_level'] != null) {
                                    setState(() => _fields.set('to_level', null));
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        controller: _code,
                        decoration: InputDecoration(
                          labelText: 'Code',
                          hintText: _type == 'unit' ? 'e.g. 503A' : 'Optional',
                          helperText: 'Unique in the project. Used in Excel.',
                          errorText: _fields['code'],
                        ),
                        onChanged: (_) {
                          if (_fields['code'] != null) setState(() => _fields.set('code', null));
                        },
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _category,
                        decoration: InputDecoration(
                          labelText: 'Category',
                          hintText: 'Optional',
                          errorText: _fields['category'],
                        ),
                        onChanged: (_) {
                          if (_fields['category'] != null) {
                            setState(() => _fields.set('category', null));
                          }
                        },
                      ),
                      if (suggestions.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final s in suggestions.take(6))
                              ActionChip(
                                label: Text(s, style: const TextStyle(fontSize: 12)),
                                onPressed: _saving ? null : () => setState(() => _category.text = s),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                StructureFlowFooter(
                  hint: '',
                  primaryLabel: _submitLabel,
                  secondaryLabel: 'Cancel',
                  primaryEnabled: !_saving,
                  onSecondary: _saving ? null : () => Navigator.pop(context),
                  onPrimary: _saving ? null : _submit,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
