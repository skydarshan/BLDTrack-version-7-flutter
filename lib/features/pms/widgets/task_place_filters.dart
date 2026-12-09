import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/providers/auth_provider.dart';
import '../../org/org_session.dart';
import '../../settings/services/settings_apis.dart';
import '../../settings/utils/permissions.dart';
import '../services/pms_services.dart';
import '../utils/place_filter.dart';
import '../utils/structure_access.dart';
import '../utils/structure_nodes.dart';
import 'pickers.dart';

/// Location + work type filters (web `TaskPlaceFilters.jsx`).
class TaskPlaceFilters extends StatefulWidget {
  const TaskPlaceFilters({
    super.key,
    required this.projectId,
    required this.value,
    required this.onChanged,
  });

  final String projectId;
  final TaskPlaceFilter value;
  final ValueChanged<TaskPlaceFilter> onChanged;

  @override
  State<TaskPlaceFilters> createState() => _TaskPlaceFiltersState();
}

class _TaskPlaceFiltersState extends State<TaskPlaceFilters> {
  bool _loadingNodes = false;
  List<OptionItem> _locations = const [];
  List<OptionItem> _workTypes = const [];
  bool _showLocation = false;
  bool _showWorkType = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(covariant TaskPlaceFilters oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.projectId != widget.projectId) _load();
  }

  Future<void> _load() async {
    final perms = Permissions(context.read<AuthProvider>().user);
    final org = context.read<OrgSession>();
    final api = context.read<PmsServices>();
    final settings = context.read<SettingsApis>();
    final canReadActivities = perms.can('activity', 'read');
    final canPickStructure = showStructurePicker(org, perms);

    setState(() => _loadingNodes = true);

    var locations = const <OptionItem>[];
    if (canPickStructure && widget.projectId.isNotEmpty) {
      try {
        final data = await api.structure.tree(widget.projectId, flat: true);
        if (mounted) {
          locations = structureNodeOptions(readStructureNodeList(data));
        }
      } on ApiException catch (_) {
        locations = const [];
      } catch (_) {
        locations = const [];
      }
    }

    var workTypes = const <OptionItem>[];
    if (canReadActivities) {
      try {
        final rows = await settings.activities.listAll({
          'sortBy': 'activity_name',
          'sortOrder': 'asc',
        });
        workTypes = mapToOptions(
          rows,
          labelOfRow: (row) => row['activity_name']?.toString() ?? labelOf(row),
        );
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _locations = locations;
      _workTypes = workTypes;
      _loadingNodes = false;
      _showLocation = widget.projectId.isNotEmpty &&
          (locations.isNotEmpty || widget.value.structureNode.isNotEmpty);
      _showWorkType = canReadActivities && workTypes.isNotEmpty;
    });
  }

  String _locationLabel() {
    if (widget.value.structureNode.isEmpty) return 'All locations';
    for (final o in _locations) {
      if (o.value == widget.value.structureNode) return o.label;
    }
    return 'Location';
  }

  String _workTypeLabel() {
    if (widget.value.workType.isEmpty) return 'All work types';
    for (final o in _workTypes) {
      if (o.value == widget.value.workType) return o.label;
    }
    return 'Work type';
  }

  @override
  Widget build(BuildContext context) {
    if (!_showLocation && !_showWorkType) return const SizedBox.shrink();

    return Material(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
        child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (_showLocation)
            OutlinedButton.icon(
              onPressed: _loadingNodes
                  ? null
                  : () async {
                      final picked = await showOptionPicker(
                        context,
                        title: 'Location',
                        options: [
                          const OptionItem(value: '', label: 'All locations'),
                          ..._locations,
                        ],
                      );
                      if (picked == null) return;
                      widget.onChanged(
                        widget.value.copyWith(structureNode: picked.value),
                      );
                    },
              icon: _loadingNodes
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.place_outlined, size: 16),
              label: Text(_locationLabel(), style: const TextStyle(fontSize: 12)),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              ),
            ),
          if (_showWorkType)
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await showOptionPicker(
                  context,
                  title: 'Work type',
                  options: [
                    const OptionItem(value: '', label: 'All work types'),
                    ..._workTypes,
                  ],
                );
                if (picked == null) return;
                widget.onChanged(widget.value.copyWith(workType: picked.value));
              },
              icon: const Icon(Icons.category_outlined, size: 16),
              label: Text(_workTypeLabel(), style: const TextStyle(fontSize: 12)),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                foregroundColor: AppTheme.primary,
              ),
            ),
        ],
        ),
      ),
    );
  }
}