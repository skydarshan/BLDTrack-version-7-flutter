import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../services/pms_services.dart';
import 'pms_widgets.dart';

/// Linked DPR / constraints / tasks — web `LinkedRecordsPanel` (project).
class ProjectLinkedRecordsPanel extends StatefulWidget {
  const ProjectLinkedRecordsPanel({super.key, required this.projectId});

  final String projectId;

  @override
  State<ProjectLinkedRecordsPanel> createState() =>
      _ProjectLinkedRecordsPanelState();
}

class _ProjectLinkedRecordsPanelState extends State<ProjectLinkedRecordsPanel> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _sections = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<PmsServices>().links.fetch(
            'project',
            widget.projectId,
            types: 'daily_progress_reports,constraints,tasks',
            limit: 5,
          );
      if (!mounted) return;
      final raw = data['groups'];
      final sections = <Map<String, dynamic>>[];
      if (raw is List) {
        for (final g in raw) {
          if (g is! Map) continue;
          final map = Map<String, dynamic>.from(g);
          final items = map['items'] is List ? map['items'] as List : const [];
          if (items.isEmpty) continue;
          sections.add(map);
        }
      }
      setState(() {
        _sections = sections;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  IconData _iconFor(String type) => switch (type) {
        'daily_progress_reports' => Icons.assignment_outlined,
        'constraints' => Icons.warning_amber_outlined,
        'tasks' => Icons.checklist_outlined,
        _ => Icons.link,
      };

  void _open(String group, Map<String, dynamic> item) {
    final id = idOf(item);
    if (id == null) return;
    switch (group) {
      case 'daily_progress_reports':
        context.push('/pms/dpr/$id');
        break;
      case 'constraints':
        context.push(
          '/pms/projects/${widget.projectId}?tab=constraints&open=$id',
        );
        break;
      case 'tasks':
        context.push('/pms/tasks/$id');
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.link, size: 18, color: AppTheme.brand),
                const SizedBox(width: 8),
                Text(
                  'Linked records',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const Spacer(),
                if (_loading)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              ErrorBanner(message: _error!, onRetry: _load),
            ],
            if (!_loading && _error == null && _sections.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'No linked records yet',
                  style: TextStyle(color: AppTheme.muted, fontSize: 13),
                ),
              ),
            for (final section in _sections) ..._buildSection(section),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildSection(Map<String, dynamic> section) {
    final type = section['type']?.toString() ?? '';
    final title = section['label']?.toString() ?? type.replaceAll('_', ' ');
    final items = (section['items'] is List ? section['items'] as List : const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    if (items.isEmpty) return const [];

    return [
      const SizedBox(height: 14),
      Text(
        '$title (${section['count'] ?? items.length})',
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
      ),
      const SizedBox(height: 6),
      for (final item in items)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(_iconFor(type), size: 20, color: AppTheme.muted),
          title: Text(
            item['title']?.toString() ??
                item['name']?.toString() ??
                item['report_date']?.toString() ??
                'Record',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            _statusLabel(item['status']?.toString()),
            style: const TextStyle(fontSize: 12),
          ),
          trailing: const Icon(Icons.chevron_right, size: 20),
          onTap: () => _open(type, item),
        ),
    ];
  }

  String _statusLabel(String? status) {
    if (status == null || status.isEmpty) return '';
    return status.replaceAll('_', ' ');
  }
}