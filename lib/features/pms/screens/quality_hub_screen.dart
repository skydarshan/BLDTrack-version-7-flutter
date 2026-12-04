import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/org/org_modules.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/modern_widgets.dart';
import '../../auth/providers/auth_provider.dart';
import '../../org/org_session.dart';
import '../services/pms_services.dart';
import '../utils/approvals_inbox_utils.dart';
import '../utils/labour_attendance_utils.dart';
import '../utils/quality_desk.dart';
import '../utils/site_access.dart';
import '../widgets/pickers.dart';
import '../widgets/pms_widgets.dart';
import '../widgets/quality/checklist_template_modal.dart';
import '../widgets/quality/quality_ai_finding_card.dart';
import '../widgets/quality/quality_desk_widgets.dart';
import '../widgets/quality/quality_snag_panel.dart';

const _checkResults = [
  (value: 'pass', label: 'Pass'),
  (value: 'fail', label: 'Fail'),
  (value: 'na', label: 'NA'),
];

/// Quality desk — mirrors web `QualityPage.jsx` + quality components (mobile layout).
class QualityHubScreen extends StatefulWidget {
  const QualityHubScreen({super.key});

  @override
  State<QualityHubScreen> createState() => _QualityHubScreenState();
}

class _QualityHubScreenState extends State<QualityHubScreen> {
  String? _projectId;
  String _projectLabel = 'Select project';
  List<OptionItem> _projects = const [];

  List<Map<String, dynamic>> _templates = const [];
  String? _templateId;

  List<Map<String, dynamic>> _snags = const [];
  Map<String, dynamic> _snagCounts = const {};
  List<Map<String, dynamic>> _unitStates = const [];
  List<Map<String, dynamic>> _inspections = const [];

  String _floor = defaultQualityFloors.first;
  String _unitOpen = '${defaultQualityFloors.first}-${defaultQualityUnits.first}';
  final List<String> _highlight = [];
  String _selectedSnagId = '';
  String _snagStatusFilter = 'all';
  final TextEditingController _newSnagTitle = TextEditingController();

  bool _loading = false;
  bool _applying = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    _newSnagTitle.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<PmsServices>().projects.list({
        'limit': 100,
        'page': 1,
        'sortBy': 'project_name',
        'sortOrder': 'asc',
      });
      final options = res.items
          .map((p) => OptionItem(
                value: idOf(p) ?? '',
                label: p['project_name']?.toString() ?? labelOf(p),
              ))
          .where((o) => o.value.isNotEmpty)
          .toList();
      if (!mounted) return;
      setState(() {
        _projects = options;
        if (options.isNotEmpty && _projectId == null) {
          _projectId = options.first.value;
          _projectLabel = options.first.label;
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not load projects.');
    }
    await _loadTemplates();
    await _reload();
  }

  Future<void> _loadTemplates() async {
    try {
      final res = await context.read<PmsServices>().quality.templates({'limit': 100, 'page': 1});
      if (!mounted) return;
      setState(() {
        _templates = res.items;
        if (_templates.isNotEmpty) {
          final pick = _templateId;
          if (pick == null || !_templates.any((t) => idOf(t) == pick)) {
            _templateId = idOf(_templates.first);
          }
        }
      });
    } catch (_) {
      if (mounted) setState(() => _templates = const []);
    }
  }

  Future<void> _reload() async {
    final pid = _projectId;
    if (pid == null) {
      setState(() {
        _loading = false;
        _snags = const [];
        _inspections = const [];
        _unitStates = const [];
        _snagCounts = const {};
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });

    final api = context.read<PmsServices>().quality;
    var snags = const <Map<String, dynamic>>[];
    var inspections = const <Map<String, dynamic>>[];
    var unitStates = const <Map<String, dynamic>>[];
    var counts = const <String, dynamic>{};
    String? loadError;

    Future<void> capture(Future<void> Function() op) async {
      try {
        await op();
      } on ApiException catch (e) {
        loadError ??= e.message;
        if (isSiteAccessDenied(e)) {
          loadError =
              'You are not assigned to this project\'s site. Pick another project or ask an admin for site access.';
        }
      } catch (_) {
        loadError ??= 'Could not load quality data for this project.';
      }
    }

    await capture(() async {
      final res = await api.snags(
        pid,
        {'limit': 100, 'page': 1, 'status': 'open,fixed,approved,closed'},
      );
      snags = res.items;
    });
    await capture(() async {
      counts = await api.snagCounts(pid);
    });
    await capture(() async {
      unitStates = await api.unitStates(pid);
    });
    await capture(() async {
      final res = await api.inspections(pid, {'limit': 200, 'page': 1});
      inspections = res.items;
    });

    if (!mounted) return;
    setState(() {
      _snags = snags;
      _snagCounts = counts;
      _unitStates = unitStates;
      _inspections = inspections;
      _error = loadError;
      _loading = false;
      final floors = _floorsForData(unitStates, snags, inspections);
      if (floors.isNotEmpty && !floors.contains(_floor)) {
        _floor = floors.first;
        _unitOpen = '$_floor-${defaultQualityUnits.first}';
      }
    });
  }

  List<String> _floorsForData(
    List<Map<String, dynamic>> unitStates,
    List<Map<String, dynamic>> snags,
    List<Map<String, dynamic>> inspections,
  ) {
    final fromData = <String>{};
    for (final u in unitStates) {
      final f = u['floor']?.toString();
      if (f != null && f.isNotEmpty) fromData.add(f);
    }
    for (final s in snags) {
      final f = s['floor']?.toString();
      if (f != null && f.isNotEmpty) fromData.add(f);
    }
    for (final i in inspections) {
      final f = i['floor']?.toString();
      if (f != null && f.isNotEmpty) fromData.add(f);
    }
    final list = fromData.isEmpty
        ? List<String>.from(defaultQualityFloors)
        : fromData.toList();
    list.sort((a, b) => a.compareTo(b));
    return list;
  }

  Future<void> _pickProject() async {
    final picked = await showOptionPicker(
      context,
      title: 'Project',
      options: _projects,
      selected: _projectId ?? '',
    );
    if (picked == null) return;
    setState(() {
      _projectId = picked.value;
      _projectLabel = picked.label;
      _selectedSnagId = '';
      _highlight.clear();
    });
    await _reload();
  }

  Future<void> _pickTemplate() async {
    if (_templates.isEmpty) return;
    final options = _templates
        .map((t) => OptionItem(value: idOf(t) ?? '', label: t['name']?.toString() ?? 'Checklist'))
        .where((o) => o.value.isNotEmpty)
        .toList();
    final picked = await showOptionPicker(
      context,
      title: 'Checklist template',
      options: options,
      selected: _templateId ?? '',
    );
    if (picked == null) return;
    setState(() => _templateId = picked.value);
  }

  List<String> get _floors => _floorsForData(_unitStates, _snags, _inspections);

  List<Map<String, dynamic>> get _unitsOnFloor {
    final map = <String, Map<String, dynamic>>{};
    final known = _unitStates.where((u) => u['floor']?.toString() == _floor).toList();
    final inspected = _inspections.where((i) => i['floor']?.toString() == _floor).toList();
    if (known.isNotEmpty || inspected.isNotEmpty) {
      for (final u in known) {
        final unit = u['unit']?.toString() ?? '';
        if (unit.isNotEmpty) {
          map[unit] = {...u, 'id': '${u['floor']}-$unit'};
        }
      }
      for (final i in inspected) {
        final unit = i['unit']?.toString() ?? '';
        if (unit.isNotEmpty && !map.containsKey(unit)) {
          map[unit] = {'floor': _floor, 'unit': unit, 'id': '$_floor-$unit', 'state': 'not'};
        }
      }
    } else {
      for (final unit in defaultQualityUnits) {
        map[unit] = {'floor': _floor, 'unit': unit, 'id': '$_floor-$unit', 'state': 'not'};
      }
    }
    final values = map.values.toList();
    values.sort((a, b) => (a['unit']?.toString() ?? '').compareTo(b['unit']?.toString() ?? ''));
    return values;
  }

  Map<String, dynamic>? get _activeInspection {
    final unit = unitFromOpenId(_unitOpen, _floor);
    for (final i in _inspections) {
      if (i['floor']?.toString() == _floor && i['unit']?.toString() == unit) return i;
    }
    return null;
  }

  Map<String, dynamic>? get _selectedSnag {
    for (final s in _snags) {
      if (idOf(s) == _selectedSnagId) return s;
    }
    return null;
  }

  List<Map<String, dynamic>> get _filteredSnags {
    if (_snagStatusFilter == 'all') return _snags;
    return _snags.where((s) => s['status']?.toString() == _snagStatusFilter).toList();
  }

  Future<void> _pickSnagStatusFilter() async {
    final options = snagStatusFilters
        .map((f) => OptionItem(value: f.value, label: f.label))
        .toList();
    final picked = await showOptionPicker(
      context,
      title: 'Snag status',
      options: options,
      selected: _snagStatusFilter,
    );
    if (picked == null) return;
    setState(() => _snagStatusFilter = picked.value);
  }

  String get _snagFilterLabel =>
      snagStatusFilters.firstWhere((f) => f.value == _snagStatusFilter, orElse: () => snagStatusFilters.first).label;

  Map<String, dynamic>? get _selectedTemplate {
    for (final t in _templates) {
      if (idOf(t) == _templateId) return t;
    }
    return null;
  }

  int get _completedUnits => _unitStates.where((u) => u['state']?.toString() == 'complete').length;
  int get _reviewUnits => _unitStates.where((u) => u['state']?.toString() == 'review').length;

  QualityFinding get _finding => computeQualityFinding(_snags);

  Future<void> _applyToFloor() async {
    final pid = _projectId;
    if (pid == null) return;
    if (_templateId == null || _templateId!.isEmpty) {
      if (canQualityChecklist(context, 'create')) {
        await _openTemplateModal(create: true);
        showPmsSnack(context, 'Create a checklist first, then apply it to this floor');
      } else {
        showPmsSnack(context, 'Create a checklist template first', error: true);
      }
      return;
    }
    final units = _unitsOnFloor.map((u) => u['unit']?.toString() ?? '').where((e) => e.isNotEmpty).toList();
    if (units.isEmpty) {
      showPmsSnack(context, 'No units on this floor to apply to', error: true);
      return;
    }
    setState(() => _applying = true);
    try {
      await context.read<PmsServices>().quality.applyChecklist(pid, {
        'template': _templateId,
        'floor': _floor,
        'units': units,
      });
      showPmsSnack(context, 'Checklist applied on $_floor (${units.length} unit${units.length == 1 ? '' : 's'})');
      await _reload();
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  Future<void> _setCheckResult(String inspectionId, String itemId, String result) async {
    if (!canQualityChecklist(context, 'update')) {
      showPmsSnack(context, 'You do not have permission to update checklists', error: true);
      return;
    }
    try {
      await context.read<PmsServices>().quality.updateInspectionItem(
            _projectId!,
            inspectionId,
            itemId,
            {'result': result},
          );
      await _reload();
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    }
  }

  Future<void> _promptAddSnag() async {
    if (!canSnag(context, 'create') || _projectId == null) return;
    final unit = unitFromOpenId(_unitOpen, _floor);
    final ctrl = TextEditingController(text: _newSnagTitle.text);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final bottom = MediaQuery.viewInsetsOf(ctx).bottom;
        return Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, bottom + 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Add snag · $_floor · $unit', style: AppTheme.titleSmall),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Snag title'),
                onSubmitted: (_) => Navigator.pop(ctx, true),
              ),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppTheme.accent),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Add snag'),
              ),
            ],
          ),
        );
      },
    );
    if (ok != true || !mounted) {
      ctrl.dispose();
      return;
    }
    _newSnagTitle.text = ctrl.text;
    ctrl.dispose();
    await _createSnag();
  }

  Future<void> _createSnag() async {
    final title = _newSnagTitle.text.trim();
    final pid = _projectId;
    if (title.isEmpty || pid == null) return;
    if (!canSnag(context, 'create')) {
      showPmsSnack(context, 'You do not have permission to create snags', error: true);
      return;
    }
    final unit = unitFromOpenId(_unitOpen, _floor);
    try {
      await context.read<PmsServices>().quality.createSnag(pid, {
        'title': title,
        'floor': _floor,
        'unit': unit,
        'trade': 'Quality',
        'severity': 'Medium',
        'status': 'open',
      });
      _newSnagTitle.clear();
      showPmsSnack(context, 'Snag created');
      await _reload();
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    }
  }

  Future<void> _openTemplateModal({bool create = false, Map<String, dynamic>? template}) async {
    final saved = await showChecklistTemplateModal(
      context,
      template: create ? null : (template ?? _selectedTemplate),
    );
    if (saved != null) {
      await _loadTemplates();
      final sid = idOf(saved);
      if (sid != null) setState(() => _templateId = sid);
    }
  }

  void _highlightSnags(List<String> ids) {
    setState(() {
      _highlight
        ..clear()
        ..addAll(ids);
    });
  }

  @override
  Widget build(BuildContext context) {
    final org = context.watch<OrgSession>();
    if (!orgHasModule(org.organization, 'project_management', 'quality')) {
      return const Scaffold(
        appBar: ModernAppBar(title: 'Quality'),
        body: EmptyState(message: 'Quality module is not enabled.'),
      );
    }
    if (!canSnag(context, 'read') && !canQualityChecklist(context, 'read')) {
      return const Scaffold(
        appBar: ModernAppBar(title: 'Quality'),
        body: EmptyState(message: 'You do not have permission to view quality.'),
      );
    }

    final tiles = [
      (label: 'Completed', value: _completedUnits, color: AppTheme.success, hint: 'Units signed off'),
      (label: 'In review', value: _reviewUnits, color: AppTheme.info, hint: 'Units in review'),
      (label: 'Issues', value: (_snagCounts['open'] as num?)?.toInt() ?? 0, color: AppTheme.danger, hint: 'Open snags'),
      (label: 'Overdue', value: (_snagCounts['overdue'] as num?)?.toInt() ?? 0, color: AppTheme.orange, hint: 'Past the snag date'),
    ];

    final canCreateSnag = canSnag(context, 'create');
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: const ModernAppBar(title: 'Quality'),
      floatingActionButton: _projectId != null && canCreateSnag
          ? FloatingActionButton(
              backgroundColor: AppTheme.accent,
              onPressed: _promptAddSnag,
              tooltip: 'Add snag on $_floor · ${unitFromOpenId(_unitOpen, _floor)}',
              child: const Icon(Icons.add),
            )
          : null,
      body: _projectId == null
          ? EmptyState(
              message: _projects.isEmpty
                  ? (_error ?? 'No projects available for your site access.')
                  : 'Select a project to load inspections and snags.',
              icon: Icons.folder_off_outlined,
            )
          : RefreshIndicator(
              onRefresh: _reload,
              color: AppTheme.accent,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: AppTheme.pagePadding.copyWith(bottom: 88),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                children: _qualityBodyChildren(tiles, canCreateSnag),
              ),
            ),
    );
  }

  List<Widget> _qualityBodyChildren(
    List<({String label, int value, Color color, String hint})> tiles,
    bool canCreateSnag,
  ) {
    return [
      const QualityDeskHeader(),
      const SizedBox(height: 16),
      if (_loading)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: LinearProgressIndicator(),
        ),
      _buildToolbar(),
      if (_error != null) ...[
        const SizedBox(height: 8),
        ErrorBanner(message: _error!, onRetry: _reload),
      ],
      if (_templates.isEmpty && canQualityChecklist(context, 'create')) ...[
        const SizedBox(height: 12),
        _qualityCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'No checklist questionnaires yet. Create one with the questions inspectors will answer (Pass / Fail / NA), then apply it to a floor.',
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppTheme.accent),
                onPressed: () => _openTemplateModal(create: true),
                icon: const Icon(Icons.add),
                label: const Text('Create checklist'),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 12),
      _buildKpis(tiles),
      const SizedBox(height: 12),
      _buildFloorPicker(),
      const SizedBox(height: 8),
      _buildUnitPicker(),
      const SizedBox(height: 12),
      _buildInspectionCard(),
      const SizedBox(height: 12),
      QualityAiFindingCard(
        hot: true,
        finding: _finding.finding,
        why: _finding.why,
        confidence: _finding.confidence,
        sourceLabel: 'Open snags',
        onSource: () => _highlightSnags(_finding.ids),
        actions: [
          (label: 'Show the snag rows', onTap: () => _highlightSnags(_finding.ids)),
        ],
      ),
      if (canCreateSnag) ...[
        const SizedBox(height: 12),
        _qualityCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'New snag on $_floor · ${unitFromOpenId(_unitOpen, _floor)}',
                style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
              ),
              const SizedBox(height: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _newSnagTitle,
                    decoration: const InputDecoration(hintText: 'Snag title'),
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _createSnag(),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppTheme.accent),
                    onPressed: _createSnag,
                    child: const Text('Add snag'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
      if (_templates.isNotEmpty) ...[
        const SizedBox(height: 12),
        _buildTemplatesList(),
      ],
      const SizedBox(height: 12),
      _buildSnagTable(),
      if (_selectedSnag != null && _projectId != null) ...[
        const SizedBox(height: 12),
        RepaintBoundary(
          child: QualitySnagPanel(
            key: ValueKey(idOf(_selectedSnag)),
            projectId: _projectId!,
            snag: _selectedSnag!,
            canUpdate: canSnag(context, 'update'),
            canApprove: canActOnSnagApproval(
              _selectedSnag,
              context.read<OrgSession>().organization,
              context.read<AuthProvider>().user,
            ),
            onChanged: _reload,
          ),
        ),
      ],
      const SizedBox(height: 24),
    ];
  }

  Widget _qualityCard({required Widget child, EdgeInsetsGeometry? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: child,
    );
  }

  Widget _buildToolbar() {
    final templateName = _selectedTemplate?['name']?.toString() ?? 'Checklist';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: QualityDeskSelect(label: _projectLabel, onTap: _pickProject)),
            const SizedBox(width: 8),
            Expanded(
              child: QualityDeskSelect(
                label: templateName,
                onTap: _templates.isEmpty ? null : _pickTemplate,
                enabled: _templates.isNotEmpty,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (canQualityChecklist(context, 'create'))
              OutlinedButton.icon(
                onPressed: () => _openTemplateModal(create: true),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New checklist'),
              ),
            if (canQualityChecklist(context, 'update') && _selectedTemplate != null)
              OutlinedButton.icon(
                onPressed: () => _openTemplateModal(template: _selectedTemplate),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit'),
              ),
            if (canQualityChecklist(context, 'create') && _selectedTemplate != null)
              OutlinedButton.icon(
                onPressed: _projectId == null
                    ? null
                    : () async {
                        final tid = _templateId;
                        if (tid == null) return;
                        try {
                          await context.read<PmsServices>().quality.copyTemplate(tid, {
                            'name': '${_selectedTemplate?['name'] ?? 'Checklist'} (copy)',
                          });
                          showPmsSnack(context, 'Checklist duplicated');
                          await _loadTemplates();
                        } on ApiException catch (e) {
                          showPmsSnack(context, e.message, error: true);
                        }
                      },
                icon: const Icon(Icons.copy_outlined, size: 18),
                label: const Text('Duplicate'),
              ),
            if (canQualityChecklist(context, 'create'))
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppTheme.accent),
                onPressed: _projectId == null || _applying ? null : _applyToFloor,
                icon: _applying
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.add, size: 18),
                label: Text('Apply to $_floor'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildKpis(List<({String label, int value, Color color, String hint})> tiles) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final tile in tiles)
          SizedBox(
            width: (MediaQuery.sizeOf(context).width - AppTheme.spacePage * 2 - 8) / 2,
            child: _qualityCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: tile.color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          tile.label,
                          style: AppTheme.bodySmall.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _loading ? '—' : '${tile.value}',
                    style: AppTheme.titleMedium.copyWith(fontSize: 28, fontWeight: FontWeight.w600),
                  ),
                  Text(tile.hint, style: AppTheme.bodySmall.copyWith(color: AppTheme.muted)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFloorPicker() {
    final floors = _floors;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final f in floors)
          QualitySegButton(
            label: f,
            selected: _floor == f,
            onTap: () {
              setState(() {
                _floor = f;
                _unitOpen = '$f-${defaultQualityUnits.first}';
              });
            },
          ),
      ],
    );
  }

  Widget _buildUnitPicker() {
    const cols = 4;
    const gap = 8.0;
    final pageW = MediaQuery.sizeOf(context).width - AppTheme.spacePage * 2;
    final tileW = (pageW - gap * (cols - 1)) / cols;
    final units = _unitsOnFloor;
    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: [
        for (final u in units)
          SizedBox(
            width: tileW,
            child: _unitTile(u),
          ),
      ],
    );
  }

  Widget _unitTile(Map<String, dynamic> u) {
    final state = u['state']?.toString() ?? 'not';
    final tone = qualityUnitTone[state] ?? qualityUnitTone['not']!;
    final id = u['id']?.toString() ?? '';
    return QualityUnitTile(
      unit: u['unit']?.toString() ?? '',
      statusLabel: tone.label,
      statusColor: Color(tone.color),
      bg: Color(tone.bg),
      selected: _unitOpen == id,
      onTap: () => setState(() => _unitOpen = id),
    );
  }

  Widget _buildInspectionCard() {
    final insp = _activeInspection;
    if (insp == null) {
      return _qualityCard(
        child: Text(
          canQualityChecklist(context, 'create')
              ? 'No inspection on this unit yet. Pick a checklist above and use Apply to this floor to start the questionnaire.'
              : 'No inspection on this unit yet.',
        ),
      );
    }
    final items = insp['items'];
    final rows = items is List ? asMapList(items) : <Map<String, dynamic>>[];
    return _qualityCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(insp['template_name']?.toString() ?? 'Inspection', style: AppTheme.titleMedium),
          Text(
            'Unit ${insp['unit']?.toString() ?? ''} · answer each check',
            style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
          ),
          const SizedBox(height: 12),
          for (final row in rows) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(row['label']?.toString() ?? ''),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final res in _checkResults)
                        QualitySegButton(
                          label: res.label,
                          selected: row['result']?.toString() == res.value,
                          enabled: canQualityChecklist(context, 'update'),
                          onTap: () {
                            final inspId = idOf(insp);
                            final rowId = idOf(row);
                            if (inspId == null || rowId == null) return;
                            _setCheckResult(inspId, rowId, res.value);
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
          ],
        ],
      ),
    );
  }

  Widget _buildTemplatesList() {
    return _qualityCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Text(
              'Checklist templates',
              style: AppTheme.titleSmall.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          for (final t in _templates) ...[
            Material(
              color: idOf(t) == _templateId ? const Color(0xFFEFF6FF) : Colors.transparent,
              child: ListTile(
                title: Text(t['name']?.toString() ?? 'Checklist'),
                subtitle: (t['description']?.toString() ?? '').isEmpty
                    ? null
                    : Text(
                        t['description']!.toString(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                trailing: canQualityChecklist(context, 'update')
                    ? IconButton(
                        tooltip: 'Edit checklist',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _openTemplateModal(template: t),
                      )
                    : null,
                onTap: () => setState(() => _templateId = idOf(t)),
              ),
            ),
            const Divider(height: 1),
          ],
        ],
      ),
    );
  }

  Widget _buildSnagTable() {
    final rows = _filteredSnags;
    return _qualityCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text('Snags', style: AppTheme.titleSmall.copyWith(fontWeight: FontWeight.w600)),
                ),
                TextButton(
                  onPressed: _pickSnagStatusFilter,
                  child: Text(_snagFilterLabel),
                ),
              ],
            ),
          ),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
              child: Text(
                _loading
                    ? 'Loading snags…'
                    : _snags.isEmpty
                        ? 'No snags yet for this project.'
                        : 'No snags match this status filter.',
                textAlign: TextAlign.center,
                style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
              ),
            )
          else
            for (final s in rows) _snagTableRow(s),
        ],
      ),
    );
  }

  Widget _snagTableRow(Map<String, dynamic> s) {
    final sid = idOf(s) ?? '';
    final hot = _highlight.contains(sid) || _selectedSnagId == sid;
    final tone = severityTone(s['severity']?.toString());
    final pin = s['pin'];
    final pinned = pin is Map && (pin['document'] != null || pin['pin'] != null);
    final photoCount = s['photos'] is List ? (s['photos'] as List).length : 0;
    final owner = s['owner'];
    final ownerName = owner is Map ? (owner['name']?.toString() ?? '—') : '—';
    final overdue = s['is_overdue'] == true;

    return Material(
      color: hot ? const Color(0xFFF5F3FF) : Colors.transparent,
      child: InkWell(
        onTap: sid.isEmpty
            ? null
            : () => setState(() {
                  _selectedSnagId = sid;
                  _highlight
                    ..clear()
                    ..add(sid);
                }),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppTheme.border)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s['title']?.toString() ?? 'Snag', style: const TextStyle(fontWeight: FontWeight.w700)),
              if (pinned || photoCount > 0)
                Text(
                  [
                    if (pinned) 'Pinned',
                    if (photoCount > 0) '$photoCount photo${photoCount == 1 ? '' : 's'}',
                  ].join(' · '),
                  style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
                ),
              const SizedBox(height: 4),
              Text(
                'Floor · ${s['floor'] ?? '—'} · ${s['unit'] ?? '—'}',
                style: AppTheme.bodySmall,
              ),
              Text('Trade · ${s['trade'] ?? '—'}', style: AppTheme.bodySmall),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: Color(tone.bg),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      s['severity']?.toString() ?? '—',
                      style: TextStyle(color: Color(tone.color), fontSize: 12),
                    ),
                  ),
                  Text('Owner · $ownerName', style: AppTheme.bodySmall),
                  Text(
                    'Due · ${formatQualityDue(s['due_date'])}',
                    style: TextStyle(
                      color: overdue ? AppTheme.danger : AppTheme.primary,
                      fontSize: 12,
                    ),
                  ),
                  Text('Status · ${s['status']?.toString() ?? ''}', style: AppTheme.bodySmall),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}