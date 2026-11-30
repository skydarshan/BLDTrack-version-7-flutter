import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/org/org_modules.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/modern_widgets.dart';
import '../../../core/widgets/motion.dart';
import '../../org/org_session.dart';
import '../services/pms_services.dart';
import '../utils/labour_attendance_utils.dart';
import '../widgets/pickers.dart';
import '../widgets/pms_widgets.dart';

class QualityHubScreen extends StatefulWidget {
  const QualityHubScreen({super.key});

  @override
  State<QualityHubScreen> createState() => _QualityHubScreenState();
}

class _QualityHubScreenState extends State<QualityHubScreen> {
  int _tab = 0;
  String? _projectId;
  String _projectLabel = 'Select project';
  List<OptionItem> _projects = const [];

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _snags = [];
  List<Map<String, dynamic>> _inspections = [];
  List<Map<String, dynamic>> _templates = [];
  Map<String, dynamic>? _snagCounts;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  Future<void> _bootstrap() async {
    try {
      final res = await context.read<PmsServices>().projects.list({
        'limit': 100,
        'page': 1,
      });
      _projects = res.items
          .map((p) => OptionItem(
                value: idOf(p) ?? '',
                label: p['project_name']?.toString() ?? labelOf(p),
              ))
          .where((o) => o.value.isNotEmpty)
          .toList();
    } catch (_) {}
    final query = GoRouterState.of(context).uri.queryParameters;
    final project = query['project'];
    if (project != null && project.isNotEmpty) {
      _projectId = project;
      for (final p in _projects) {
        if (p.value == project) {
          _projectLabel = p.label;
          break;
        }
      }
    }
    await _reload();
    final snagOpen = query['snag'];
    if (snagOpen != null && snagOpen.isNotEmpty && _projectId != null && mounted) {
      await _openSnag(snagOpen);
    }
  }

  Future<void> _reload() async {
    if (_projectId == null) {
      setState(() {
        _loading = false;
        _snags = [];
        _inspections = [];
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<PmsServices>().quality;
      final snagRes = await api.snags(_projectId!, {'limit': 50, 'page': 1});
      final inspectionRes = await api.inspections(_projectId!, {'limit': 50, 'page': 1});
      final templates = await api.templates({'limit': 50, 'page': 1});
      final counts = await api.snagCounts(_projectId!);
      if (!mounted) return;
      setState(() {
        _snags = snagRes.items;
        _inspections = inspectionRes.items;
        _templates = templates.items;
        _snagCounts = counts;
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
    });
    await _reload();
  }

  Future<void> _createSnag() async {
    if (_projectId == null || !canSnag(context, 'create')) return;
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('New snag', style: AppTheme.titleMedium),
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Title *'),
              ),
              TextField(
                controller: descCtrl,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Create'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    if (titleCtrl.text.trim().isEmpty) {
      showPmsSnack(context, 'Title is required', error: true);
      titleCtrl.dispose();
      descCtrl.dispose();
      return;
    }
    try {
      await context.read<PmsServices>().quality.createSnag(
        _projectId!,
        {
          'title': titleCtrl.text.trim(),
          if (descCtrl.text.trim().isNotEmpty) 'description': descCtrl.text.trim(),
        },
      );
      showPmsSnack(context, 'Snag created');
      _reload();
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    } finally {
      titleCtrl.dispose();
      descCtrl.dispose();
    }
  }

  Future<void> _openSnag(String snagId) async {
    if (_projectId == null) return;
    try {
      final snag = await context.read<PmsServices>().quality.getSnag(_projectId!, snagId);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) {
          final status = snag['status']?.toString() ?? '';
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(snag['title']?.toString() ?? 'Snag', style: AppTheme.titleMedium),
                const SizedBox(height: 8),
                StatusChip(status: status),
                if ((snag['description']?.toString() ?? '').isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(snag['description']!.toString()),
                  ),
                const SizedBox(height: 12),
                if (canSnag(context, 'update') && status == 'open')
                  OutlinedButton(
                    onPressed: () async {
                      await context.read<PmsServices>().quality.markSnagFixed(_projectId!, snagId);
                      if (ctx.mounted) Navigator.pop(ctx);
                      showPmsSnack(context, 'Marked fixed');
                      _reload();
                    },
                    child: const Text('Mark fixed'),
                  ),
                if (canSnag(context, 'approve') && status == 'fixed') ...[
                  FilledButton(
                    onPressed: () async {
                      await context.read<PmsServices>().quality.approveSnag(_projectId!, snagId);
                      if (ctx.mounted) Navigator.pop(ctx);
                      showPmsSnack(context, 'Snag approved');
                      _reload();
                    },
                    child: const Text('Approve'),
                  ),
                  OutlinedButton(
                    onPressed: () async {
                      await context.read<PmsServices>().quality.declineSnag(
                        _projectId!,
                        snagId,
                        {'remarks': 'Sent back from mobile'},
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                      _reload();
                    },
                    child: const Text('Send back'),
                  ),
                ],
              ],
            ),
          );
        },
      );
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    }
  }

  Future<void> _applyTemplate() async {
    if (_projectId == null || !canQualityChecklist(context, 'create')) return;
    if (_templates.isEmpty) {
      showPmsSnack(context, 'No checklist templates available', error: true);
      return;
    }
    final options = _templates
        .map((t) => OptionItem(
              value: idOf(t) ?? '',
              label: t['name']?.toString() ?? labelOf(t),
            ))
        .where((o) => o.value.isNotEmpty)
        .toList();
    final picked = await showOptionPicker(
      context,
      title: 'Checklist template',
      options: options,
    );
    if (picked == null) return;
    try {
      await context.read<PmsServices>().quality.applyChecklist(
        _projectId!,
        {'template': picked.value},
      );
      showPmsSnack(context, 'Checklist applied');
      _reload();
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    }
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

    final open = _snagCounts?['open'];
    final fixed = _snagCounts?['fixed'];

    return Scaffold(
      appBar: ModernAppBar(
        title: 'Quality',
        actions: [
          PressScale(
            child: IconButton(
              tooltip: _projectLabel,
              onPressed: _pickProject,
              icon: const Icon(Icons.folder_special_rounded),
            ),
          ),
        ],
      ),
      floatingActionButton: _tab == 0 && canSnag(context, 'create') && _projectId != null
          ? FloatingActionButton(
              onPressed: _createSnag,
              child: const Icon(Icons.add),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Snags'),
                  selected: _tab == 0,
                  onSelected: (_) => setState(() => _tab = 0),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Inspections'),
                  selected: _tab == 1,
                  onSelected: (_) => setState(() => _tab = 1),
                ),
              ],
            ),
          ),
          if (_projectId != null && (open != null || fixed != null))
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(
                children: [
                  if (open != null)
                    Chip(label: Text('Open $open'), backgroundColor: AppTheme.softBg(AppTheme.warning)),
                  const SizedBox(width: 8),
                  if (fixed != null)
                    Chip(label: Text('Fixed $fixed'), backgroundColor: AppTheme.softBg(AppTheme.info)),
                  const Spacer(),
                  if (canQualityChecklist(context, 'create'))
                    TextButton(onPressed: _applyTemplate, child: const Text('Apply template')),
                ],
              ),
            ),
          if (_projectId == null)
            const Expanded(
              child: EmptyState(message: 'Pick a project to view quality data.'),
            )
          else if (_loading)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else
            Expanded(
              child: RefreshIndicator(
                onRefresh: _reload,
                child: _tab == 0
                    ? _buildSnagList()
                    : _buildInspectionList(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSnagList() {
    if (_error != null) {
      return ListView(
        children: [ErrorBanner(message: _error!, onRetry: _reload)],
      );
    }
    if (_snags.isEmpty) {
      return const EmptyListBody(message: 'No snags for this project.');
    }
    return ListView.builder(
      padding: AppTheme.pagePadding,
      itemCount: _snags.length,
      itemBuilder: (_, i) {
        final snag = _snags[i];
        final id = idOf(snag);
        return PressScale(
          enabled: id != null,
          child: ModernListCard(
            title: snag['title']?.toString() ?? 'Snag',
            subtitle: statusLabel(snag['status']?.toString()),
            icon: Icons.report_problem_rounded,
            color: AppTheme.colorAt(i),
            trailing: StatusChip(status: snag['status']?.toString()),
            onTap: id == null ? null : () => _openSnag(id),
          ),
        );
      },
    );
  }

  Widget _buildInspectionList() {
    if (_inspections.isEmpty) {
      return const EmptyListBody(message: 'No inspections yet.');
    }
    return ListView.builder(
      padding: AppTheme.pagePadding,
      itemCount: _inspections.length,
      itemBuilder: (_, i) {
        final row = _inspections[i];
        final pct = row['completion_percent'] ?? row['percent'];
        return ModernListCard(
          title: row['name']?.toString() ?? row['title']?.toString() ?? 'Inspection',
          subtitle: [
            labelOf(row['structure_node'], fallback: ''),
            if (pct != null) '${pct}%',
          ].where((e) => e.isNotEmpty).join(' · '),
          icon: Icons.checklist_rounded,
          color: AppTheme.colorAt(i),
        );
      },
    );
  }
}