import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../services/pms_services.dart';
import '../utils/structure_access.dart';
import '../utils/structure_errors.dart';
import '../utils/structure_nodes.dart';
import '../widgets/pickers.dart';
import '../widgets/pms_widgets.dart';
import '../widgets/structure_form_widgets.dart';

const _applyPickTypes = ['floor', 'unit', 'common_area', 'core', 'external_area'];
const _maxNodes = 200;

/// Apply a project template once per selected structure node.
class ApplyTemplateStructureScreen extends StatefulWidget {
  const ApplyTemplateStructureScreen({super.key, required this.projectId});

  final String projectId;

  @override
  State<ApplyTemplateStructureScreen> createState() => _ApplyTemplateStructureScreenState();
}

class _ApplyTemplateStructureScreenState extends State<ApplyTemplateStructureScreen> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<OptionItem> _templates = const [];
  List<Map<String, dynamic>> _allNodes = const [];
  List<OptionItem> _parentTasks = const [];
  String? _templateId;
  final _selected = <String>{};
  String? _parentTaskId;
  DateTime? _startDate;
  bool _confirming = false;
  Map<String, dynamic>? _result;

  String _pickType = 'unit';
  String? _pickBuildingId;
  final _fromLevel = TextEditingController();
  final _toLevel = TextEditingController();
  final _pickCategory = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _fromLevel.dispose();
    _toLevel.dispose();
    _pickCategory.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _buildings =>
      _allNodes.where((n) => n['type']?.toString() == 'building').toList();

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final services = context.read<PmsServices>();
      final templates = await services.templates.list({
        'page': 1,
        'limit': 100,
        'sortBy': 'name',
        'sortOrder': 'asc',
      });
      final tree = await services.structure.tree(widget.projectId, flat: true);
      List<Map<String, dynamic>> taskRoots = const [];
      try {
        taskRoots = await services.projects.getTaskTree(widget.projectId);
      } catch (_) {
        taskRoots = const [];
      }
      if (!mounted) return;
      final allNodes = readStructureNodeList(tree);
      setState(() {
        _templates = templates.items
            .map(
              (t) => OptionItem(
                value: idOf(t) ?? '',
                label: t['name']?.toString() ?? 'Template',
                raw: t,
              ),
            )
            .where((o) => o.value.isNotEmpty)
            .toList();
        _allNodes = allNodes;
        _parentTasks = _flattenTasks(taskRoots);
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      final err = readStructureError(e);
      if (err.isNoAccess || err.isNotFound) {
        Navigator.pop(context, err);
        return;
      }
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  List<OptionItem> _flattenTasks(List<Map<String, dynamic>> roots) {
    final out = <OptionItem>[];
    void walk(List<Map<String, dynamic>> nodes, int depth) {
      for (final node in nodes) {
        final id = idOf(node);
        if (id != null && id.isNotEmpty) {
          final title = node['title']?.toString() ?? 'Task';
          final prefix = depth > 0 ? '${'· ' * depth}' : '';
          out.add(OptionItem(value: id, label: '$prefix$title', raw: node));
        }
        final children = node['children'];
        if (children is List) {
          walk(
            children.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
            depth + 1,
          );
        }
      }
    }

    walk(roots, 0);
    return out;
  }

  int _perNodeTasks() {
    for (final item in _templates) {
      if (item.value != _templateId) continue;
      final raw = item.raw;
      if (raw == null) return 0;
      return countTemplateTaskTree(raw['tasks']);
    }
    return 0;
  }

  String _templateName() {
    for (final item in _templates) {
      if (item.value == _templateId) return item.label;
    }
    return 'Template';
  }

  String _selectionWord() {
    if (_selected.isEmpty) return 'location';
    final types = <String>{};
    for (final node in _allNodes) {
      final id = idOf(node);
      if (id == null || !_selected.contains(id)) continue;
      types.add(node['type']?.toString() ?? '');
    }
    types.remove('');
    if (types.length != 1) return 'location';
    final only = types.first;
  return (structureNodeTypeLabels[only] ?? 'location').toLowerCase();
  }

  void _toggleNode(String id, String type) {
    if (type == 'building') return;
    setState(() {
      if (_selected.contains(id)) {
        _selected.remove(id);
      } else {
        if (_selected.length >= _maxNodes) {
          showPmsSnack(context, 'Up to $_maxNodes locations at a time', error: true);
          return;
        }
        _selected.add(id);
      }
    });
  }

  Future<void> _quickResolve() async {
    setState(() => _busy = true);
    try {
      final from = int.tryParse(_fromLevel.text.trim());
      final to = int.tryParse(_toLevel.text.trim());
      final data = await context.read<PmsServices>().structure.resolve(
            widget.projectId,
            types: [_pickType],
            buildingId: _pickBuildingId,
            fromLevel: from,
            toLevel: to,
            category: _pickCategory.text.trim().isEmpty ? null : _pickCategory.text.trim(),
          );
      final found = readStructureNodeList(data);
      if (!mounted) return;
      if (found.isEmpty) {
        showPmsSnack(context, 'Nothing matches these filters', error: true);
        return;
      }
      setState(() {
        for (final node in found) {
          final id = idOf(node);
          if (id == null) continue;
          if (_selected.length >= _maxNodes) break;
          _selected.add(id);
        }
      });
      showPmsSnack(context, '${found.length} location(s) selected');
    } on ApiException catch (e) {
      if (!mounted) return;
      showPmsSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apply() async {
    final templateId = _templateId;
    if (templateId == null || templateId.isEmpty || _selected.isEmpty) return;
    setState(() => _busy = true);
    try {
      final data = await context.read<PmsServices>().templates.applyToStructure(
            templateId,
            {
              'project_id': widget.projectId,
              'node_ids': _selected.toList(),
              if (_parentTaskId != null && _parentTaskId!.isNotEmpty)
                'parent_task_id': _parentTaskId,
              if (_startDate != null) 'start_date': _startDate!.toIso8601String().substring(0, 10),
            },
          );
      if (!mounted) return;
      setState(() {
        _result = data;
        _busy = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _confirming = false;
        _error = e.message;
      });
    }
  }

  String _summaryText(Map<String, dynamic>? summary) {
    if (summary == null) return '';
    final parts = <String>[];
    void add(String key, String singular, String plural) {
      final n = asNum(summary[key])?.toInt() ?? 0;
      if (n <= 0) return;
      parts.add('$n ${n == 1 ? singular : plural}');
    }

    add('tasks_created', 'task created', 'tasks created');
    add('containers_created', 'location task created', 'location tasks created');
    add('structure_nodes_created', 'structure item created', 'structure items created');
    add('structure_links_applied', 'link applied', 'links applied');
    final unmatched = asNum(summary['structure_links_unmatched'])?.toInt() ?? 0;
    if (unmatched > 0) parts.add('$unmatched link(s) did not match');
    return parts.join(' · ');
  }

  Widget _templateField() {
    return PickerField(
          label: 'Template',
          required: true,
          valueLabel: _templateId == null
              ? ''
              : _templates
                  .firstWhere(
                    (t) => t.value == _templateId,
                    orElse: () => const OptionItem(value: '', label: ''),
                  )
                  .label,
          onTap: _busy
              ? () {}
              : () async {
                  final picked = await showOptionPicker(
                    context,
                    title: 'Template',
                    options: _templates,
                    selected: _templateId,
                  );
                  if (picked == null || !mounted) return;
                  setState(() => _templateId = picked.value);
                },
        );
  }

  Widget _locationsSection() {
    final buildings = _buildings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Locations (${_selected.length} selected)',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            if (_selected.isNotEmpty)
              TextButton(
                onPressed: _busy ? null : () => setState(_selected.clear),
                child: const Text('Clear'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 140,
              child: DropdownButtonFormField<String>(
                value: _pickType,
                decoration: const InputDecoration(
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                ),
                items: [
                  for (final t in _applyPickTypes)
                    DropdownMenuItem(
                      value: t,
                      child: Text('All ${(structureNodeTypeLabels[t] ?? t).toLowerCase()}s'),
                    ),
                ],
                onChanged: _busy ? null : (v) => setState(() => _pickType = v ?? 'unit'),
              ),
            ),
            if (buildings.length > 1)
              SizedBox(
                width: 140,
                child: DropdownButtonFormField<String?>(
                  value: _pickBuildingId,
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Any building')),
                    for (final b in buildings)
                      DropdownMenuItem<String?>(
                        value: idOf(b),
                        child: Text(b['name']?.toString() ?? 'Building'),
                      ),
                  ],
                  onChanged: _busy ? null : (v) => setState(() => _pickBuildingId = v),
                ),
              ),
            SizedBox(
              width: 100,
              child: TextField(
                controller: _fromLevel,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  hintText: 'From level',
                  isDense: true,
                ),
              ),
            ),
            SizedBox(
              width: 100,
              child: TextField(
                controller: _toLevel,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  hintText: 'To level',
                  isDense: true,
                ),
              ),
            ),
            SizedBox(
              width: 120,
              child: TextField(
                controller: _pickCategory,
                decoration: const InputDecoration(
                  hintText: 'Category',
                  isDense: true,
                ),
              ),
            ),
            OutlinedButton(
              onPressed: _busy ? null : _quickResolve,
              child: const Text('Select matches'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        StructureLocationTree(
          nodes: _allNodes,
          selected: _selected,
          onToggle: _toggleNode,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: AppTheme.surface,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final perNode = _perNodeTasks();
    final selectionWord = _selectionWord();

    Widget footer;
    Widget body;

    if (_result != null) {
      body = ListView(
        padding: AppTheme.formPadding,
        children: [
          const Icon(Icons.check_circle_outline, color: AppTheme.success, size: 48),
          const SizedBox(height: 12),
          Text(
            '${_templateName()} applied',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(_summaryText(_result!['summary'] is Map
              ? Map<String, dynamic>.from(_result!['summary'] as Map)
              : null)),
        ],
      );
      footer = StructureFlowFooter(
        hint: '',
        primaryLabel: 'Done',
        secondaryLabel: 'Close',
        onPrimary: () => Navigator.pop(context, _result),
        onSecondary: () => Navigator.pop(context, _result),
      );
    } else if (_confirming) {
      body = ListView(
        padding: AppTheme.formPadding,
        children: [
          Text(
            'Create ${_templateName()} for ${_selected.length} $selectionWord?',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          StructureBulletList(
            items: [
              'One location task per $selectionWord, with up to $perNode task(s) under each — '
                  '${perNode * _selected.length + _selected.length} tasks in total at most.',
              'Safe to repeat: existing location tasks are reused and only missing tasks are added.',
              _parentTaskId == null
                  ? 'Placed at the top level of the project.'
                  : 'Placed under the selected parent task.',
              _startDate == null
                  ? 'Scheduled from the project start date.'
                  : 'Scheduled from ${_startDate!.toIso8601String().substring(0, 10)}.',
            ],
          ),
        ],
      );
      footer = StructureFlowFooter(
        hint: '',
        primaryLabel: 'Create for ${_selected.length} $selectionWord',
        secondaryLabel: 'Back',
        primaryEnabled: !_busy,
        onSecondary: _busy ? null : () => setState(() => _confirming = false),
        onPrimary: _busy ? null : _apply,
      );
    } else {
      body = ListView(
        padding: AppTheme.formPadding,
        children: [
          if (_error != null) ...[
            ErrorBanner(message: _error!, onRetry: _load),
            const SizedBox(height: 12),
          ],
          _templateField(),
          if (perNode > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '$perNode task(s) per location',
                style: const TextStyle(fontSize: 12, color: AppTheme.muted),
              ),
            ),
          const SizedBox(height: 16),
          _locationsSection(),
          const SizedBox(height: 16),
          PickerField(
            label: 'Put under a task (optional)',
            valueLabel: _parentTaskId == null
                ? 'Top level of the project'
                : _parentTasks
                    .firstWhere(
                      (t) => t.value == _parentTaskId,
                      orElse: () => const OptionItem(value: '', label: ''),
                    )
                    .label,
            onTap: _busy
                ? () {}
                : () async {
                    final picked = await showOptionPicker(
                      context,
                      title: 'Parent task',
                      options: [
                        const OptionItem(value: '', label: 'Top level of the project'),
                        ..._parentTasks,
                      ],
                      selected: _parentTaskId ?? '',
                    );
                    if (picked == null || !mounted) return;
                    setState(() => _parentTaskId = picked.value.isEmpty ? null : picked.value);
                  },
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Start from (optional)'),
            subtitle: Text(
              _startDate == null
                  ? 'Uses project start date'
                  : _startDate!.toIso8601String().substring(0, 10),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.calendar_today_outlined),
              onPressed: _busy
                  ? null
                  : () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _startDate ?? DateTime.now(),
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (picked == null) return;
                      setState(() => _startDate = picked);
                    },
            ),
          ),
        ],
      );
      final canContinue = _templateId != null && _selected.isNotEmpty && perNode > 0;
      footer = StructureFlowFooter(
        hint: '',
        primaryLabel: _selected.isEmpty
            ? 'Select locations'
            : 'Continue with ${_selected.length} $selectionWord',
        secondaryLabel: 'Cancel',
        primaryEnabled: canContinue && !_busy,
        onSecondary: _busy ? null : () => Navigator.pop(context),
        onPrimary: canContinue && !_busy ? () => setState(() => _confirming = true) : null,
      );
    }

    return StructureFlowScaffold(
      title: 'Apply template to floors / units',
      leadingIcon: Icons.bolt_outlined,
      busy: _busy,
      onClose: () => Navigator.pop(context),
      body: body,
      footer: footer,
    );
  }
}