import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/modern_widgets.dart';
import '../services/pms_services.dart';
import '../utils/progress_model_view.dart';
import '../widgets/pickers.dart';
import '../widgets/progress_model_3d_view.dart';
import '../widgets/progress_model_grid_view.dart';
import '../widgets/pms_widgets.dart';
import '../widgets/structure_setup_empty.dart';

enum _HubView { threeD, grid, list }

/// Mobile progress model hub — layout aligned with web `ProjectProgressModelPanel`.
class ProgressHubScreen extends StatefulWidget {
  const ProgressHubScreen({super.key});

  @override
  State<ProgressHubScreen> createState() => _ProgressHubScreenState();
}

class _ProgressHubScreenState extends State<ProgressHubScreen> {
  bool _loadingProjects = true;
  bool _loadingGrid = false;
  bool _loadingDrawing = false;
  String? _error;
  List<OptionItem> _projects = const [];
  String? _projectId;
  String _projectLabel = 'Select project';
  Map<String, dynamic>? _grid;
  Map<String, dynamic>? _progressModel;
  Map<String, Map<String, dynamic>> _progressNodes = const {};
  List<Map<String, dynamic>> _progressLegend = const [];
  String? _drawingError;
  String? _buildingFilter;
  List<OptionItem> _buildings = const [];
  _HubView _view = _HubView.threeD;
  String _selectedNodeId = '';
  Map<String, dynamic> _summary = const {};
  Map<String, dynamic> _coverage = const {};
  bool _refreshing = false;
  bool _hasStructure = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadProjects());
  }

  Future<void> _loadProjects() async {
    setState(() {
      _loadingProjects = true;
      _error = null;
    });
    try {
      final res = await context.read<PmsServices>().projects.list({
        'page': 1,
        'limit': 100,
      });
      if (!mounted) return;
      final options = res.items
          .map((p) => OptionItem(
                value: idOf(p) ?? '',
                label: p['project_name']?.toString() ?? labelOf(p),
              ))
          .where((o) => o.value.isNotEmpty)
          .toList();
      setState(() {
        _projects = options;
        _loadingProjects = false;
        if (_projectId == null && options.length == 1) {
          _projectId = options.first.value;
          _projectLabel = options.first.label;
        }
      });
      if (_projectId != null) {
        await Future.wait([_loadGrid(), _loadDrawing()]);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loadingProjects = false;
      });
    }
  }

  Future<void> _loadGrid() async {
    final pid = _projectId;
    if (pid == null || pid.isEmpty) return;
    setState(() {
      _loadingGrid = true;
      _error = null;
    });
    try {
      final data = await context.read<PmsServices>().structure.grid(
            pid,
            buildingId: _buildingFilter,
            compact: true,
          );
      if (!mounted) return;
      final buildings = data['buildings'];
      final buildingOptions = <OptionItem>[
        const OptionItem(value: '', label: 'All buildings'),
      ];
      if (buildings is List) {
        for (final raw in buildings) {
          if (raw is! Map) continue;
          final b = Map<String, dynamic>.from(raw);
          final id = b['node_id']?.toString() ?? idOf(b);
          if (id == null || id.isEmpty) continue;
          final name = b['name']?.toString() ?? b['code']?.toString() ?? 'Building';
          buildingOptions.add(OptionItem(value: id, label: name));
        }
      }
      setState(() {
        _grid = data;
        _buildings = buildingOptions;
        _loadingGrid = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.isForbiddenSite
            ? 'You are not assigned to this site.'
            : e.message;
        _loadingGrid = false;
      });
    }
  }

  Future<void> _pickProject() async {
    final picked = await showOptionPicker(
      context,
      title: 'Project',
      options: _projects,
      selected: _projectId ?? '',
      emptyMessage: 'No projects',
    );
    if (picked == null) return;
    setState(() {
      _projectId = picked.value;
      _projectLabel = picked.label;
      _buildingFilter = null;
      _hasStructure = false;
    });
    await Future.wait([_loadGrid(), _loadDrawing()]);
  }

  Future<void> _loadDrawing() async {
    final pid = _projectId;
    if (pid == null || pid.isEmpty) return;
    final quiet = _refreshing;
    if (!quiet) {
      setState(() {
        _loadingDrawing = true;
        _drawingError = null;
      });
    } else {
      setState(() => _refreshing = true);
    }
    try {
      final data = await context.read<PmsServices>().structure.progress(
            pid,
            includeModel: true,
          );
      if (!mounted) return;
      var model = data['model'] is Map
          ? Map<String, dynamic>.from(data['model'] as Map)
          : null;
      if (!modelHasLayout(model)) {
        try {
          final only = await context.read<PmsServices>().structure.model(pid);
          if (modelHasLayout(only)) model = only;
        } catch (_) {}
      }
      final summary = data['summary'];
      final coverage = data['coverage'];
      final hasStructure = data['has_structure'] == true;
      setState(() {
        _hasStructure = hasStructure;
        _progressNodes = indexProgressNodes(data['nodes']);
        _progressLegend = legendItems(data['legend']);
        _progressModel = model;
        _summary = summary is Map
            ? Map<String, dynamic>.from(summary)
            : const {};
        _coverage = coverage is Map
            ? Map<String, dynamic>.from(coverage)
            : const {};
        _loadingDrawing = false;
        _refreshing = false;
        _drawingError = null;
        if (hasStructure && !modelHasLayout(model)) {
          _drawingError = 'Could not load the floor layout for drawing view.';
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _drawingError = e.isForbiddenSite
            ? 'You are not assigned to this site.'
            : e.message;
        _loadingDrawing = false;
        _refreshing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _drawingError = e.toString();
        _loadingDrawing = false;
        _refreshing = false;
      });
    }
  }

  Future<void> _refreshQuiet() async {
    setState(() => _refreshing = true);
    await Future.wait([_loadGrid(), _loadDrawing()]);
  }

  Future<void> _pickBuilding() async {
    final picked = await showOptionPicker(
      context,
      title: 'Building',
      options: _buildings,
      selected: _buildingFilter ?? '',
    );
    if (picked == null) return;
    setState(() => _buildingFilter = picked.value.isEmpty ? null : picked.value);
    await _loadGrid();
    await _loadDrawing();
  }

  Future<void> _openNodeTasks(String nodeId, String title) async {
    final pid = _projectId;
    if (pid == null) return;
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _NodeTasksSheet(projectId: pid, nodeId: nodeId, title: title),
    );
  }

  @override
  Widget build(BuildContext context) {
    final legend = legendItems(_grid?['legend']);

    final legendForView =
        _progressLegend.isNotEmpty ? _progressLegend : legend;

    return Scaffold(
      extendBody: true,
      appBar: ModernAppBar(
        title: 'Progress model',
        animateTitle: true,
        actions: [
          if (_projectId != null)
            IconButton(
              tooltip: 'Refresh colours',
              onPressed: _refreshing ? null : _refreshQuiet,
              icon: _refreshing
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.refresh_rounded),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          if (_projectId != null) {
            await Future.wait([
              _loadGrid(),
              _loadDrawing(),
            ]);
          } else {
            await _loadProjects();
          }
        },
        child: ListView(
          padding: AppTheme.pagePadding,
          children: [
            Text(
              'Colours come from task progress. Tap a part to see its tasks.',
              style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
            ),
            const SizedBox(height: 12),
            _Section(
              title: 'Project',
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_projectLabel),
                trailing: const Icon(Icons.chevron_right),
                onTap: _loadingProjects ? null : _pickProject,
              ),
            ),
            if (_projectId != null && _buildings.length > 1)
              _Section(
                title: 'Building',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_buildingFilterLabel()),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _pickBuilding,
                ),
              ),
            if (_projectId != null && _summary.isNotEmpty) ...[
              const SizedBox(height: 4),
              _ProgressKpiStrip(summary: _summary, coverage: _coverage),
            ],
            if (_projectId != null && _hasStructure) ...[
              const SizedBox(height: 12),
              SegmentedButton<_HubView>(
                segments: const [
                  ButtonSegment(value: _HubView.threeD, label: Text('3D')),
                  ButtonSegment(value: _HubView.grid, label: Text('Grid')),
                  ButtonSegment(value: _HubView.list, label: Text('List')),
                ],
                selected: {_view},
                onSelectionChanged: (s) {
                  setState(() => _view = s.first);
                  if (_progressModel == null && !_loadingDrawing) {
                    _loadDrawing();
                  }
                },
              ),
            ],
            if (_projectId != null && _hasStructure && legendForView.isNotEmpty) ...[
              const SizedBox(height: 12),
              _LegendRow(legend: legendForView),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              ErrorBanner(message: _error!, onRetry: _loadProjects),
            ],
            if (_loadingProjects || _loadingGrid)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_projectId == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Choose a project to view the progress model.',
                  textAlign: TextAlign.center,
                ),
              )
            else if (!_hasStructure && !_loadingDrawing)
              StructureSetupEmpty(
                projectId: _projectId!,
                canCreate: userCanCreateStructure(context),
                onStructureReady: () async {
                  await Future.wait([_loadGrid(), _loadDrawing()]);
                },
              )
            else if (_loadingDrawing && !_hasStructure)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_view == _HubView.threeD) ...[
              if (_loadingDrawing && !_refreshing)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_drawingError != null)
                ErrorBanner(
                  message: _drawingError!,
                  onRetry: _loadDrawing,
                )
              else
                ProgressModel3DView(
                  model: _progressModel,
                  nodes: _progressNodes,
                  legend: legendForView,
                  buildingFilter: _buildingFilter ?? '',
                  selectedId: _selectedNodeId,
                  onPartTap: (nodeId) {
                    if (nodeId.isEmpty) {
                      setState(() => _selectedNodeId = '');
                      return;
                    }
                    setState(() => _selectedNodeId = nodeId);
                    final name =
                        _progressNodes[nodeId]?['name']?.toString() ?? 'Node';
                    _openNodeTasks(nodeId, name);
                  },
                ),
            ] else if (_view == _HubView.grid) ...[
              if (_loadingDrawing && !_refreshing)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_drawingError != null)
                ErrorBanner(
                  message: _drawingError!,
                  onRetry: _loadDrawing,
                )
              else
                ProgressModelGridView(
                  model: _progressModel,
                  nodes: _progressNodes,
                  legend: legendForView,
                  buildingFilter: _buildingFilter ?? '',
                  selectedId: _selectedNodeId,
                  onPartTap: (nodeId) {
                    setState(() => _selectedNodeId = nodeId);
                    final name =
                        _progressNodes[nodeId]?['name']?.toString() ?? 'Node';
                    _openNodeTasks(nodeId, name);
                  },
                ),
            ] else ...[
              ..._progressNodes.entries.map((e) {
                final node = e.value;
                final name = node['name']?.toString() ?? e.key;
                final prog = formatProgressPercent(node['progress']);
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text(name),
                    subtitle: Text(prog),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _openNodeTasks(e.key, name),
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }

  String _buildingFilterLabel() {
    final id = _buildingFilter ?? '';
    for (final b in _buildings) {
      if (b.value == id) return b.label;
    }
    return 'All buildings';
  }
}

class _ProgressKpiStrip extends StatelessWidget {
  const _ProgressKpiStrip({
    required this.summary,
    required this.coverage,
  });

  final Map<String, dynamic> summary;
  final Map<String, dynamic> coverage;

  @override
  Widget build(BuildContext context) {
    final planned = summary['planned_progress'];
    final variance = summary['variance'];
    final overdue = summary['overdue_count'];
    final covered = coverage['covered_tasks'];
    final total = coverage['total_tasks'];
    final unassigned = coverage['unassigned_tasks'];

    Widget kpi(String value, String label) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            kpi(
              formatProgressPercent(summary['progress']),
              'Overall progress',
            ),
            const SizedBox(width: 8),
            kpi(
              formatProgressPercent(planned),
              variance is num
                  ? 'Planned (${variance >= 0 ? '+' : ''}${formatProgressPercent(variance)})'
                  : 'Planned',
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            kpi(
              '${summary['task_count'] ?? 0}',
              overdue is num && overdue > 0
                  ? 'Tasks · $overdue overdue'
                  : 'Tasks',
            ),
            const SizedBox(width: 8),
            kpi(
              '${covered ?? 0}/${total ?? 0}',
              unassigned is num && unassigned > 0
                  ? 'On model · $unassigned not linked'
                  : 'Placed on the model',
            ),
          ],
        ),
      ],
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({required this.legend});

  final List<Map<String, dynamic>> legend;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 6,
      children: [
        for (final item in legend)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: _parseLegendColor(item['color']?.toString()),
                  borderRadius: BorderRadius.circular(2),
                  border: Border.all(color: const Color(0xFFD1D5DB)),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                item['label']?.toString() ?? item['key']?.toString() ?? '',
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
      ],
    );
  }
}

Color _parseLegendColor(String? raw) {
  if (raw == null || raw.isEmpty) return AppTheme.muted;
  var hex = raw.replaceFirst('#', '');
  if (hex.length == 6) hex = 'FF$hex';
  final value = int.tryParse(hex, radix: 16);
  if (value == null) return AppTheme.muted;
  return Color(value);
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }
}

class _NodeTasksSheet extends StatefulWidget {
  const _NodeTasksSheet({
    required this.projectId,
    required this.nodeId,
    required this.title,
  });

  final String projectId;
  final String nodeId;
  final String title;

  @override
  State<_NodeTasksSheet> createState() => _NodeTasksSheetState();
}

class _NodeTasksSheetState extends State<_NodeTasksSheet> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _tasks = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<PmsServices>().structure.nodeTasks(
            widget.projectId,
            widget.nodeId,
            compact: true,
          );
      if (!mounted) return;
      setState(() {
        _tasks = asMapList(data['tasks']);
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.sizeOf(context).height * 0.85;
    return SizedBox(
      height: maxH,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
              ],
            ),
          ),
          if (_loading) const Expanded(child: Center(child: CircularProgressIndicator())),
          if (_error != null)
            Expanded(child: Center(child: Text(_error!))),
          if (!_loading && _error == null)
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                child: ListView.builder(
                  padding: AppTheme.pagePadding,
                  itemCount: _tasks.length,
                  itemBuilder: (context, i) {
                    final t = _tasks[i];
                    final id = idOf(t);
                    final title = t['title']?.toString() ?? 'Task';
                    final status = t['status']?.toString() ?? '';
                    final overdue = t['overdue'] == true;
                    return ListTile(
                      title: Text(title),
                      subtitle: Text(
                        [
                          formatProgressPercent(t['progress']),
                          if (status.isNotEmpty) status,
                          if (overdue) 'Overdue',
                        ].join(' · '),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: id == null
                          ? null
                          : () {
                              Navigator.pop(context);
                              context.push('/pms/tasks/$id');
                            },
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