import 'package:flutter/material.dart';

import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../utils/progress_model_view.dart';
import '../utils/structure_access.dart';
import '../utils/structure_nodes.dart';

/// Right-hand / below detail card — web `bx-detail` parity.
class StructureDetailPanel extends StatelessWidget {
  const StructureDetailPanel({
    super.key,
    required this.node,
    required this.canCreate,
    required this.canUpdate,
    required this.canDelete,
    required this.onAddChild,
    required this.onEdit,
    required this.onDelete,
  });

  final Map<String, dynamic>? node;
  final bool canCreate;
  final bool canUpdate;
  final bool canDelete;
  final void Function(String type, Map<String, dynamic> parent) onAddChild;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final selected = node;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.card,
        border: Border.all(color: AppTheme.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: selected == null ? const _DetailEmpty() : _DetailBody(
          node: selected,
          canCreate: canCreate,
          canUpdate: canUpdate,
          canDelete: canDelete,
          onAddChild: onAddChild,
          onEdit: onEdit,
          onDelete: onDelete,
        ),
      ),
    );
  }
}

class _DetailEmpty extends StatelessWidget {
  const _DetailEmpty();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 160,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.layers_outlined, size: 40, color: AppTheme.muted),
          SizedBox(height: 12),
          Text(
            'Select a part to see its details.',
            style: TextStyle(color: AppTheme.muted),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _DetailBody extends StatelessWidget {
  const _DetailBody({
    required this.node,
    required this.canCreate,
    required this.canUpdate,
    required this.canDelete,
    required this.onAddChild,
    required this.onEdit,
    required this.onDelete,
  });

  final Map<String, dynamic> node;
  final bool canCreate;
  final bool canUpdate;
  final bool canDelete;
  final void Function(String type, Map<String, dynamic> parent) onAddChild;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final type = node['type']?.toString() ?? '';
    final children = structureChildNodes(node);
    final childCounts = <String, int>{};
    for (final c in children) {
      final t = c['type']?.toString() ?? '';
      if (t.isEmpty) continue;
      childCounts[t] = (childCounts[t] ?? 0) + 1;
    }
    final levelLine = describeStructureNodeLevel(node);
    final addTypes = structureChildTypes(type);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _TypePill(type: type),
        const SizedBox(height: 8),
        Text(
          node['name']?.toString().trim().isNotEmpty == true
              ? node['name'].toString()
              : 'Unnamed',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        if (node['label'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              node['label']?.toString() ?? '',
              style: const TextStyle(color: AppTheme.muted, fontSize: 13),
            ),
          ),
        const SizedBox(height: 16),
        _DetailRow(label: 'Code', value: node['code']?.toString().trim().isNotEmpty == true ? node['code'].toString() : '—'),
        _DetailRow(
          label: 'Category',
          value: node['category']?.toString().trim().isNotEmpty == true ? node['category'].toString() : '—',
        ),
        if (levelLine.isNotEmpty)
          _DetailRow(label: type == 'core' ? 'Runs' : 'Level', value: levelLine),
        _DetailRow(label: 'Linked tasks', value: '${structureTaskCount(node)}'),
        if (childCounts.isNotEmpty)
          _DetailRow(
            label: 'Contains',
            value: childCounts.entries
                .map((e) {
                  final label = structureNodeTypeLabels[e.key] ?? e.key;
                  final n = e.value;
                  return '$n ${label.toLowerCase()}${n == 1 ? '' : 's'}';
                })
                .join(' · '),
          ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (canCreate && addTypes.isNotEmpty)
              MenuAnchor(
                builder: (context, controller, child) {
                  return OutlinedButton.icon(
                    onPressed: () {
                      if (controller.isOpen) {
                        controller.close();
                      } else {
                        controller.open();
                      }
                    },
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add inside'),
                  );
                },
                menuChildren: [
                  for (final t in addTypes)
                    MenuItemButton(
                      onPressed: () => onAddChild(t, node),
                      child: Text('Add ${(structureNodeTypeLabels[t] ?? t).toLowerCase()}'),
                    ),
                ],
              ),
            if (canUpdate)
              OutlinedButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit'),
              ),
            if (canDelete)
              OutlinedButton.icon(
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline, size: 18),
                style: OutlinedButton.styleFrom(foregroundColor: AppTheme.danger),
                label: const Text('Delete'),
              ),
          ],
        ),
      ],
    );
  }
}

class _TypePill extends StatelessWidget {
  const _TypePill({required this.type});

  final String type;

  Color _color() {
    switch (type) {
      case 'building':
        return AppTheme.brand;
      case 'floor':
        return AppTheme.info;
      case 'unit':
        return AppTheme.success;
      case 'common_area':
        return AppTheme.muted;
      case 'core':
        return AppTheme.orange;
      case 'external_area':
        return AppTheme.accent;
      default:
        return AppTheme.muted;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: _color().withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        structureTypeLabel(type),
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _color()),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: Text(label, style: const TextStyle(color: AppTheme.muted, fontSize: 13)),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
        ],
      ),
    );
  }
}

/// KPI row under the structure header (web `bx-kpis`).
class StructureKpiRow extends StatelessWidget {
  const StructureKpiRow({super.key, required this.summary});

  final Map<String, dynamic> summary;

  IconData _icon(String type) {
    switch (type) {
      case 'building':
        return Icons.apartment_rounded;
      case 'floor':
        return Icons.layers_rounded;
      case 'unit':
        return Icons.door_front_door_outlined;
      case 'common_area':
        return Icons.grid_view_rounded;
      case 'core':
        return Icons.swap_vert_rounded;
      case 'external_area':
        return Icons.park_outlined;
      default:
        return Icons.category_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 76,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        itemCount: structureKpiTypes.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final k = structureKpiTypes[i];
          final value = asNum(summary[k.type])?.toInt() ?? 0;
          return Container(
            width: 108,
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
            decoration: BoxDecoration(
              color: AppTheme.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.border),
            ),
            child: Row(
              children: [
                Icon(_icon(k.type), size: 22, color: AppTheme.brand),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$value',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        k.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 10, color: AppTheme.muted, height: 1.15),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Towers / List segment control.
class StructureViewToggle extends StatelessWidget {
  const StructureViewToggle({
    super.key,
    required this.view,
    required this.onChanged,
  });

  final String view;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _SegmentButton(
            label: 'Towers',
            icon: Icons.grid_view_rounded,
            selected: view == 'towers',
            onTap: () => onChanged('towers'),
          ),
          _SegmentButton(
            label: 'List',
            icon: Icons.format_list_bulleted_rounded,
            selected: view == 'list',
            onTap: () => onChanged('list'),
          ),
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppTheme.card : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: selected ? AppTheme.brand : AppTheme.muted),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: selected ? AppTheme.brand : AppTheme.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}