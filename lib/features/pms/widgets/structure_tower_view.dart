import 'package:flutter/material.dart';

import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../utils/structure_nodes.dart';

/// Tower grid + floor drill-down — parity with web `StructureTowerView`.
class StructureTowerView extends StatelessWidget {
  const StructureTowerView({
    super.key,
    required this.roots,
    required this.openTowerId,
    required this.selectedId,
    required this.onOpenTower,
    required this.onSelect,
    required this.onAdd,
    this.onEdit,
    required this.canCreate,
    required this.canUpdate,
  });

  final List<Map<String, dynamic>> roots;
  final String? openTowerId;
  final String selectedId;
  final ValueChanged<String?> onOpenTower;
  final ValueChanged<String> onSelect;
  final void Function(String type, Map<String, dynamic>? parent) onAdd;
  final ValueChanged<Map<String, dynamic>>? onEdit;
  final bool canCreate;
  final bool canUpdate;

  @override
  Widget build(BuildContext context) {
    final buildings =
        _rootsOfType(roots, 'building');
    final externals = _rootsOfType(roots, 'external_area');
    Map<String, dynamic>? tower;
    if (openTowerId != null && openTowerId!.isNotEmpty) {
      for (final b in buildings) {
        if (idOf(b) == openTowerId) {
          tower = b;
          break;
        }
      }
    }
    if (tower != null) {
      return _TowerFloors(
        tower: tower,
        selectedId: selectedId,
        onSelect: onSelect,
        onBack: () => onOpenTower(null),
        onAdd: onAdd,
        onEdit: onEdit,
        canCreate: canCreate,
        canUpdate: canUpdate,
      );
    }
    return _TowerGrid(
      buildings: buildings,
      externals: externals,
      selectedId: selectedId,
      onSelect: onSelect,
      onOpenTower: (b) {
        final id = idOf(b);
        if (id != null && id.isNotEmpty) {
          onSelect(id);
          onOpenTower(id);
        }
      },
      onAdd: onAdd,
      canCreate: canCreate,
    );
  }

  static List<Map<String, dynamic>> _rootsOfType(
    List<Map<String, dynamic>> roots,
    String type,
  ) {
    return roots.where((n) => n['type']?.toString() == type).toList();
  }
}

class _TowerGrid extends StatelessWidget {
  const _TowerGrid({
    required this.buildings,
    required this.externals,
    required this.selectedId,
    required this.onSelect,
    required this.onOpenTower,
    required this.onAdd,
    required this.canCreate,
  });

  final List<Map<String, dynamic>> buildings;
  final List<Map<String, dynamic>> externals;
  final String selectedId;
  final ValueChanged<String> onSelect;
  final ValueChanged<Map<String, dynamic>> onOpenTower;
  final void Function(String type, Map<String, dynamic>? parent) onAdd;
  final bool canCreate;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (buildings.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final b in buildings) ...[
                  _TowerColumn(
                    building: b,
                    selectedId: selectedId,
                    onSelect: onSelect,
                    onOpenTower: () => onOpenTower(b),
                    onAddFloor: canCreate ? () => onAdd('floor', b) : null,
                    canCreate: canCreate,
                  ),
                  const SizedBox(width: 16),
                ],
              ],
            ),
          ),
        if (buildings.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              canCreate ? 'Add a building to see the tower view.' : 'No buildings yet.',
              style: const TextStyle(color: AppTheme.muted),
              textAlign: TextAlign.center,
            ),
          ),
        if (externals.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'EXTERNAL AREAS',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: AppTheme.muted,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final e in externals)
                  _StructureTile(
                    label: e['name']?.toString() ?? 'Area',
                    subtitle: e['category']?.toString(),
                    selected: selectedId == idOf(e),
                    wide: true,
                    onTap: () {
                      final id = idOf(e);
                      if (id != null) onSelect(id);
                    },
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _TowerColumn extends StatelessWidget {
  const _TowerColumn({
    required this.building,
    required this.selectedId,
    required this.onSelect,
    required this.onOpenTower,
    this.onAddFloor,
    required this.canCreate,
  });

  final Map<String, dynamic> building;
  final String selectedId;
  final ValueChanged<String> onSelect;
  final VoidCallback onOpenTower;
  final VoidCallback? onAddFloor;
  final bool canCreate;

  @override
  Widget build(BuildContext context) {
    final buildingId = idOf(building);
    final floors = structureChildNodes(building).where((c) => c['type'] == 'floor').toList();
    final topFloors = floors.reversed.toList();
    return SizedBox(
      width: 72,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (onAddFloor != null)
                _AddTile(label: 'Floor', onTap: onAddFloor!),
              for (final f in topFloors)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: _StructureTile(
                    label: structureFloorShortLabel(asNum(f['level_number'])),
                    selected: selectedId == idOf(f),
                    onTap: () {
                      final id = idOf(f);
                      if (id != null) onSelect(id);
                    },
                    tooltip: f['name']?.toString(),
                  ),
                ),
              if (floors.isEmpty && !canCreate)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('No floors', style: TextStyle(fontSize: 11, color: AppTheme.muted)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Material(
            color: selectedId == buildingId ? AppTheme.brandLight : AppTheme.surface,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              onTap: onOpenTower,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selectedId == buildingId ? AppTheme.brand : AppTheme.border,
                  ),
                ),
                child: Text(
                  building['name']?.toString() ?? 'Building',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selectedId == buildingId ? AppTheme.brand : AppTheme.primary,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${floors.length} floor${floors.length == 1 ? '' : 's'}',
            style: const TextStyle(fontSize: 11, color: AppTheme.muted),
          ),
        ],
      ),
    );
  }
}

class _TowerFloors extends StatelessWidget {
  const _TowerFloors({
    required this.tower,
    required this.selectedId,
    required this.onSelect,
    required this.onBack,
    required this.onAdd,
    this.onEdit,
    required this.canCreate,
    required this.canUpdate,
  });

  final Map<String, dynamic> tower;
  final String selectedId;
  final ValueChanged<String> onSelect;
  final VoidCallback onBack;
  final void Function(String type, Map<String, dynamic>? parent) onAdd;
  final ValueChanged<Map<String, dynamic>>? onEdit;
  final bool canCreate;
  final bool canUpdate;

  @override
  Widget build(BuildContext context) {
    final floors = structureChildNodes(tower).where((c) => c['type'] == 'floor').toList();
    final cores = structureChildNodes(tower).where((c) => c['type'] == 'core').toList();
    var unitTotal = 0;
    for (final f in floors) {
      unitTotal += structureChildNodes(f).where((c) => c['type'] == 'unit').length;
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        Row(
          children: [
            IconButton(
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back),
              tooltip: 'Back to all towers',
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: () {
                      final id = idOf(tower);
                      if (id != null) onSelect(id);
                    },
                    child: Text(
                      tower['name']?.toString() ?? 'Building',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                  ),
                  Text(
                    '${floors.length} floor${floors.length == 1 ? '' : 's'} · $unitTotal unit${unitTotal == 1 ? '' : 's'}',
                    style: const TextStyle(color: AppTheme.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (canCreate)
              TextButton(onPressed: () => onAdd('core', tower), child: const Text('+ Core')),
            if (canCreate)
              TextButton(onPressed: () => onAdd('floor', tower), child: const Text('+ Floor')),
          ],
        ),
        if (cores.isNotEmpty) ...[
          const SizedBox(height: 12),
          _FloorSectionTitle(title: 'Cores', count: cores.length),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in cores)
                _StructureTile(
                  label: c['name']?.toString() ?? 'Core',
                  subtitle: describeStructureNodeLevel(c).isNotEmpty
                      ? describeStructureNodeLevel(c)
                      : c['category']?.toString() ?? 'Core',
                  selected: selectedId == idOf(c),
                  wide: true,
                  onTap: () {
                    final id = idOf(c);
                    if (id != null) onSelect(id);
                  },
                ),
            ],
          ),
        ],
        if (floors.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: [
                Text('No floors in ${tower['name'] ?? 'this building'} yet.',
                    style: const TextStyle(color: AppTheme.muted)),
                if (canCreate) ...[
                  const SizedBox(height: 8),
                  _AddTile(label: 'Add floor', onTap: () => onAdd('floor', tower)),
                ],
              ],
            ),
          ),
        for (final f in floors) _FloorSection(
          floor: f,
          selectedId: selectedId,
          onSelect: onSelect,
          onAdd: onAdd,
          onEdit: onEdit,
          canCreate: canCreate,
          canUpdate: canUpdate,
        ),
      ],
    );
  }
}

class _FloorSection extends StatelessWidget {
  const _FloorSection({
    required this.floor,
    required this.selectedId,
    required this.onSelect,
    required this.onAdd,
    this.onEdit,
    required this.canCreate,
    required this.canUpdate,
  });

  final Map<String, dynamic> floor;
  final String selectedId;
  final ValueChanged<String> onSelect;
  final void Function(String type, Map<String, dynamic>? parent) onAdd;
  final ValueChanged<Map<String, dynamic>>? onEdit;
  final bool canCreate;
  final bool canUpdate;

  @override
  Widget build(BuildContext context) {
    final fid = idOf(floor);
    final units = structureChildNodes(floor).where((c) => c['type'] == 'unit').toList();
    final commons = structureChildNodes(floor).where((c) => c['type'] == 'common_area').toList();
    final selected = selectedId == fid;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () {
                    if (fid != null) onSelect(fid);
                  },
                  child: Text(
                    floor['name']?.toString() ?? 'Floor',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: selected ? AppTheme.brand : AppTheme.primary,
                    ),
                  ),
                ),
              ),
              Text(
                '${units.length} unit${units.length == 1 ? '' : 's'}',
                style: const TextStyle(color: AppTheme.muted, fontSize: 12),
              ),
              if (canUpdate && onEdit != null)
                IconButton(
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  onPressed: () => onEdit!(floor),
                  tooltip: 'Edit floor',
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final u in units)
                _StructureTile(
                  label: u['name']?.toString() ?? 'Unit',
                  subtitle: structureTaskCount(u) > 0 ? '${structureTaskCount(u)} task(s)' : u['category']?.toString(),
                  selected: selectedId == idOf(u),
                  onTap: () {
                    final id = idOf(u);
                    if (id != null) onSelect(id);
                  },
                ),
              for (final c in commons)
                _StructureTile(
                  label: c['name']?.toString() ?? 'Area',
                  subtitle: c['category']?.toString() ?? 'Common area',
                  selected: selectedId == idOf(c),
                  onTap: () {
                    final id = idOf(c);
                    if (id != null) onSelect(id);
                  },
                ),
              if (canCreate) _AddTile(label: 'Unit', onTap: () => onAdd('unit', floor)),
              if (canCreate) _AddTile(label: 'Common area', onTap: () => onAdd('common_area', floor)),
            ],
          ),
        ],
      ),
    );
  }
}

class _FloorSectionTitle extends StatelessWidget {
  const _FloorSectionTitle({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(width: 6),
          Text('($count)', style: const TextStyle(color: AppTheme.muted, fontSize: 12)),
        ],
      ),
    );
  }
}

class _StructureTile extends StatelessWidget {
  const _StructureTile({
    required this.label,
    required this.onTap,
    required this.selected,
    this.subtitle,
    this.wide = false,
    this.tooltip,
  });

  final String label;
  final String? subtitle;
  final bool selected;
  final bool wide;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final child = Material(
      color: selected ? AppTheme.brandLight : AppTheme.card,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: BoxConstraints(minWidth: wide ? 120 : 56, minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? AppTheme.brand : AppTheme.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: wide ? 13 : 12,
                  color: selected ? AppTheme.brandDark : AppTheme.primary,
                ),
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, color: AppTheme.muted),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  return tooltip != null ? Tooltip(message: tooltip!, child: child) : child;
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minWidth: 56, minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.border, style: BorderStyle.solid),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.add, size: 16, color: AppTheme.brand),
              const SizedBox(width: 2),
              Flexible(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.brand),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}