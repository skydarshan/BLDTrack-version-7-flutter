import 'dart:math' as math;
import 'dart:ui';

import '../../../core/network/api_helpers.dart';
import 'progress_model_view.dart';

class PlanPart {
  const PlanPart({
    required this.id,
    required this.x,
    required this.z,
    required this.width,
    required this.depth,
    this.label = '',
  });

  final String id;
  final double x;
  final double z;
  final double width;
  final double depth;
  final String label;
}

class PlanFloor {
  const PlanFloor({
    required this.id,
    required this.name,
    required this.level,
    required this.parts,
    required this.cores,
    required this.minX,
    required this.minZ,
    required this.spanW,
    required this.spanD,
    this.footprintW,
    this.footprintD,
  });

  final String id;
  final String name;
  final num? level;
  final List<PlanPart> parts;
  final List<PlanPart> cores;
  final double minX;
  final double minZ;
  final double spanW;
  final double spanD;
  final double? footprintW;
  final double? footprintD;
}

class PlanBuilding {
  const PlanBuilding({
    required this.id,
    required this.name,
    required this.floors,
  });

  final String id;
  final String name;
  final List<PlanFloor> floors;
}

class PlanLayout {
  const PlanLayout({
    required this.buildings,
    required this.external,
  });

  final List<PlanBuilding> buildings;
  final List<PlanPart> external;
}

const _pad = 0.5;

PlanPart _partOf(Map<String, dynamic> raw) {
  final id = raw['node_id']?.toString() ?? '';
  final box = raw['box'];
  final m = box is Map ? Map<String, dynamic>.from(box) : <String, dynamic>{};
  final label = raw['code']?.toString() ?? raw['name']?.toString() ?? '';
  return PlanPart(
    id: id,
    x: (asNum(m['x']) ?? 0).toDouble(),
    z: (asNum(m['z']) ?? 0).toDouble(),
    width: math.max(0.15, (asNum(m['width']) ?? 0).toDouble()),
    depth: math.max(0.15, (asNum(m['depth']) ?? 0).toDouble()),
    label: label,
  );
}

bool _coreOnFloor(Map<String, dynamic> core, num? level) {
  if (level == null) return false;
  final from = asNum(core['from_level']) ?? 0;
  final to = asNum(core['to_level']) ?? from;
  return level >= from && level <= to;
}

(double minX, double minZ, double w, double d) _bounds(
  List<PlanPart> items, {
  double? footprintW,
  double? footprintD,
}) {
  var minX = 0.0;
  var minZ = 0.0;
  var maxX = 0.0;
  var maxZ = 0.0;
  void add(PlanPart p) {
    minX = math.min(minX, p.x);
    minZ = math.min(minZ, p.z);
    maxX = math.max(maxX, p.x + p.width);
    maxZ = math.max(maxZ, p.z + p.depth);
  }

  for (final p in items) {
    add(p);
  }
  if (footprintW != null && footprintD != null) {
    add(PlanPart(id: '', x: 0, z: 0, width: footprintW, depth: footprintD));
  }
  minX -= _pad;
  minZ -= _pad;
  return (
    minX,
    minZ,
    math.max(maxX - minX + _pad, 1),
    math.max(maxZ - minZ + _pad, 1),
  );
}

/// Same floor layout as web Drawing view (`progressModelPlan.js`).
PlanLayout planLayoutFromModel(
  Map<String, dynamic>? model, {
  String? buildingId,
  num? maxLevel,
}) {
  if (model == null) {
    return const PlanLayout(buildings: [], external: []);
  }
  final buildings = <PlanBuilding>[];
  final rawBuildings = model['buildings'];
  if (rawBuildings is List) {
    for (final raw in rawBuildings) {
      if (raw is! Map) continue;
      final b = Map<String, dynamic>.from(raw);
      final bid = b['node_id']?.toString() ?? '';
      if (buildingId != null &&
          buildingId.isNotEmpty &&
          bid != buildingId) {
        continue;
      }
      final footprint = b['footprint'];
      double? fpW;
      double? fpD;
      if (footprint is Map) {
        fpW = (asNum(footprint['width']) ?? 0).toDouble();
        fpD = (asNum(footprint['depth']) ?? 0).toDouble();
      }
      final floors = <PlanFloor>[];
      final rawFloors = b['floors'];
      if (rawFloors is List) {
        final sorted = rawFloors.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          ..sort((a, c) => (asNum(c['level_number']) ?? 0).compareTo(asNum(a['level_number']) ?? 0));
        for (final floor in sorted) {
          final level = asNum(floor['level_number']);
          if (maxLevel != null && level != null && level > maxLevel) continue;
          final inner = <PlanPart>[];
          for (final key in ['units', 'common_areas']) {
            final list = floor[key];
            if (list is! List) continue;
            for (final e in list) {
              if (e is Map) inner.add(_partOf(Map<String, dynamic>.from(e)));
            }
          }
          final parts = inner.isNotEmpty
              ? inner
              : [_partOf(Map<String, dynamic>.from(floor))];
          final cores = <PlanPart>[];
          final rawCores = b['cores'];
          if (rawCores is List) {
            for (final core in rawCores) {
              if (core is! Map) continue;
              final cm = Map<String, dynamic>.from(core);
              if (_coreOnFloor(cm, level)) cores.add(_partOf(cm));
            }
          }
          final (minX, minZ, spanW, spanD) = _bounds(
            [...parts, ...cores],
            footprintW: fpW,
            footprintD: fpD,
          );
          floors.add(PlanFloor(
            id: floor['node_id']?.toString() ?? '',
            name: floor['name']?.toString() ?? '',
            level: level,
            parts: parts,
            cores: cores,
            minX: minX,
            minZ: minZ,
            spanW: spanW,
            spanD: spanD,
            footprintW: fpW,
            footprintD: fpD,
          ));
        }
      }
      buildings.add(PlanBuilding(
        id: bid,
        name: b['name']?.toString() ?? 'Building',
        floors: floors,
      ));
    }
  }

  final external = <PlanPart>[];
  if (buildingId == null || buildingId.isEmpty) {
    final rawExt = model['external_areas'];
    if (rawExt is List) {
      for (final ext in rawExt) {
        if (ext is! Map) continue;
        final e = Map<String, dynamic>.from(ext);
        final pos = e['position'];
        final px = pos is Map ? (asNum(pos['x']) ?? 0).toDouble() : 0.0;
        final pz = pos is Map ? (asNum(pos['z']) ?? 0).toDouble() : 0.0;
        final box = e['box'];
        final m = box is Map ? Map<String, dynamic>.from(box) : <String, dynamic>{};
        external.add(PlanPart(
          id: e['node_id']?.toString() ?? '',
          x: (asNum(m['x']) ?? 0).toDouble() + px,
          z: (asNum(m['z']) ?? 0).toDouble() + pz,
          width: math.max(0.15, (asNum(m['width']) ?? 0).toDouble()),
          depth: math.max(0.15, (asNum(m['depth']) ?? 0).toDouble()),
          label: e['name']?.toString() ?? '',
        ));
      }
    }
  }
  return PlanLayout(buildings: buildings, external: external);
}

Color paintNodeColor(
  String id,
  Map<String, Map<String, dynamic>> nodes,
  List<Map<String, dynamic>> legend,
) {
  final node = nodes[id];
  final hex = node?['color']?.toString() ?? legendColor(legend, node?['status']?.toString() ?? '');
  return Color(colorValueFromHex(hex) ?? 0xFFE5E7EB);
}