import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../utils/progress_model_grid.dart';
import '../utils/progress_model_view.dart';
import '../utils/structure_nodes.dart';

/// 2D tower × floor grid (parity with web `ProgressModelGrid.jsx`).
class ProgressModelGridView extends StatelessWidget {
  const ProgressModelGridView({
    super.key,
    required this.model,
    required this.nodes,
    required this.legend,
    required this.onPartTap,
    this.selectedId = '',
    this.buildingFilter = '',
    this.maxLevel,
  });

  final Map<String, dynamic>? model;
  final Map<String, Map<String, dynamic>> nodes;
  final List<Map<String, dynamic>> legend;
  final ValueChanged<String> onPartTap;
  final String selectedId;
  final String buildingFilter;
  final num? maxLevel;

  Map<String, dynamic>? _node(String id) => nodes[id];

  String _tileColor(String id) {
    final n = _node(id);
    final raw = n?['color']?.toString();
    if (raw != null && raw.isNotEmpty) return raw;
    return legendColor(legend, n?['status']?.toString() ?? 'no_tasks') ?? gridFallbackColor;
  }

  @override
  Widget build(BuildContext context) {
    final sections = gridSections(
      model,
      buildingId: buildingFilter,
      maxLevel: maxLevel,
    );
    if (sections.buildings.isEmpty && sections.external.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('No grid layout for this building yet.', style: TextStyle(color: AppTheme.muted)),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final building in sections.buildings) ...[
          _TowerSection(
            building: building,
            legend: legend,
            nodeColor: _tileColor,
            nodeOf: _node,
            selectedId: selectedId,
            onSelect: onPartTap,
          ),
          const SizedBox(height: 16),
        ],
        if (sections.external.isNotEmpty) ...[
          const Text(
            'External areas',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final part in sections.external)
                _GridTile(
                  part: part,
                  colorHex: _tileColor(part.id),
                  node: _node(part.id),
                  legend: legend,
                  selected: selectedId == part.id,
                  onTap: () => onPartTap(part.id),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _TowerSection extends StatelessWidget {
  const _TowerSection({
    required this.building,
    required this.legend,
    required this.nodeColor,
    required this.nodeOf,
    required this.selectedId,
    required this.onSelect,
  });

  final GridBuilding building;
  final List<Map<String, dynamic>> legend;
  final String Function(String id) nodeColor;
  final Map<String, dynamic>? Function(String id) nodeOf;
  final String selectedId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SelectableHeader(
          label: building.name,
          dotColor: nodeColor(building.id),
          selected: selectedId == building.id,
          onTap: () => onSelect(building.id),
        ),
        for (final floor in building.floors) ...[
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 52,
                child: _FloorLabel(
                  label: structureFloorShortLabel(floor.level),
                  selected: selectedId == floor.id,
                  onTap: () => onSelect(floor.id),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final cell in floor.cells)
                      _GridTile(
                        part: cell,
                        colorHex: nodeColor(cell.id),
                        node: nodeOf(cell.id),
                        legend: legend,
                        selected: selectedId == cell.id,
                        onTap: () => onSelect(cell.id),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
        if (building.cores.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(
                width: 52,
                child: Text('Cores', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final core in building.cores)
                      _GridTile(
                        part: core,
                        colorHex: nodeColor(core.id),
                        node: nodeOf(core.id),
                        legend: legend,
                        selected: selectedId == core.id,
                        onTap: () => onSelect(core.id),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _SelectableHeader extends StatelessWidget {
  const _SelectableHeader({
    required this.label,
    required this.dotColor,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String dotColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppTheme.primary.withValues(alpha: 0.08) : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            children: [
              _ColorDot(hex: dotColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FloorLabel extends StatelessWidget {
  const _FloorLabel({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primary.withValues(alpha: 0.12) : null,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? AppTheme.primary : AppTheme.muted,
          ),
        ),
      ),
    );
  }
}

class _GridTile extends StatelessWidget {
  const _GridTile({
    required this.part,
    required this.colorHex,
    required this.node,
    required this.legend,
    required this.selected,
    required this.onTap,
  });

  final GridPart part;
  final String colorHex;
  final Map<String, dynamic>? node;
  final List<Map<String, dynamic>> legend;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = part.code.isNotEmpty ? part.code : (part.name.isNotEmpty ? part.name : 'Part');
    final fgHex = textOnColor(colorHex);
    final fg = Color(colorValueFromHex(fgHex) ?? 0xFF1E293B);
    final bg = Color(colorValueFromHex(colorHex) ?? 0xFFE5E7EB);
    final status = legendLabel(legend, node?['status']?.toString());
    final progress = formatProgressPercent(node?['progress']);
    return Material(
      color: bg,
      elevation: selected ? 2 : 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: selected ? AppTheme.primary : Colors.black12,
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 72, maxWidth: 120),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: fg,
                  ),
                ),
                if (status.isNotEmpty || progress != '—')
                  Text(
                    [if (status.isNotEmpty) status, if (progress != '—') progress].join(' · '),
                    style: TextStyle(fontSize: 11, color: fg.withValues(alpha: 0.85)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({required this.hex});

  final String hex;

  @override
  Widget build(BuildContext context) {
    var raw = hex.replaceFirst('#', '');
    if (raw.length == 6) raw = 'FF$raw';
    final value = int.tryParse(raw, radix: 16);
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: value != null ? Color(value) : const Color(0xFFE5E7EB),
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFD1D5DB)),
      ),
    );
  }
}