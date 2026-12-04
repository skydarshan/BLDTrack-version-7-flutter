import 'dart:math' as math;

import '../../../core/network/api_helpers.dart';

const double modelPartGap = 0.15;

/// One pickable box from `GET .../structure/progress` → `model` (web `buildModel`).
class ModelBoxPart {
  const ModelBoxPart({
    required this.nodeId,
    required this.type,
    required this.minX,
    required this.minY,
    required this.minZ,
    required this.width,
    required this.height,
    required this.depth,
    this.level,
    this.fromLevel,
    this.isCore = false,
    this.isExternal = false,
    this.buildingId = '',
    this.floorId = '',
  });

  final String nodeId;
  final String type;
  final double minX;
  final double minY;
  final double minZ;
  final double width;
  final double height;
  final double depth;
  final num? level;
  final num? fromLevel;
  final bool isCore;
  final bool isExternal;
  final String buildingId;
  final String floorId;

  double get centerX => minX + width / 2;
  double get centerY => minY + height / 2;
  double get centerZ => minZ + depth / 2;
}

(double, double, double) _rotateY(double x, double y, double z, double radians) {
  final c = math.cos(radians);
  final s = math.sin(radians);
  return (x * c - z * s, y, x * s + z * c);
}

void _addPart(
  List<ModelBoxPart> out,
  Map<String, dynamic> part, {
  required double originX,
  required double originZ,
  required double rotationDeg,
  String buildingId = '',
  String floorId = '',
  num? level,
  bool isCore = false,
  bool isExternal = false,
  num? fromLevel,
}) {
  final box = part['box'];
  if (box is! Map) return;
  final m = Map<String, dynamic>.from(box);
  final type = part['type']?.toString() ?? '';
  var w = math.max(0.1, (asNum(m['width']) ?? 0).toDouble());
  var h = math.max(0.05, (asNum(m['height']) ?? 0).toDouble());
  var d = math.max(0.1, (asNum(m['depth']) ?? 0).toDouble());
  final inset = type == 'unit' || type == 'common_area' ? modelPartGap : 0.0;
  w = math.max(0.1, w - inset);
  h = math.max(0.05, h * 0.96);
  d = math.max(0.1, d - inset);
  final lx = (asNum(m['x']) ?? 0).toDouble();
  final ly = (asNum(m['y']) ?? 0).toDouble();
  final lz = (asNum(m['z']) ?? 0).toDouble();
  final rot = rotationDeg * math.pi / 180;
  final corners = <(double, double, double)>[
    (lx, ly, lz),
    (lx + w, ly, lz),
    (lx + w, ly + h, lz),
    (lx, ly + h, lz),
    (lx, ly, lz + d),
    (lx + w, ly, lz + d),
    (lx + w, ly + h, lz + d),
    (lx, ly + h, lz + d),
  ];
  var minX = double.infinity;
  var minY = double.infinity;
  var minZ = double.infinity;
  var maxX = -double.infinity;
  var maxY = -double.infinity;
  var maxZ = -double.infinity;
  for (final (x, y, z) in corners) {
    final (rx, ry, rz) = _rotateY(x, y, z, rot);
    final wx = rx + originX;
    final wy = ry;
    final wz = rz + originZ;
    minX = math.min(minX, wx);
    minY = math.min(minY, wy);
    minZ = math.min(minZ, wz);
    maxX = math.max(maxX, wx);
    maxY = math.max(maxY, wy);
    maxZ = math.max(maxZ, wz);
  }
  final id = part['node_id']?.toString() ?? '';
  if (id.isEmpty) return;
  out.add(ModelBoxPart(
    nodeId: id,
    type: type,
    minX: minX,
    minY: minY,
    minZ: minZ,
    width: maxX - minX,
    height: maxY - minY,
    depth: maxZ - minZ,
    level: level,
    fromLevel: fromLevel,
    isCore: isCore,
    isExternal: isExternal,
    buildingId: buildingId,
    floorId: floorId,
  ));
}

/// Builds the same mesh list as web `ProgressModelViewer` / `buildModel`.
List<ModelBoxPart> modelBoxParts(
  Map<String, dynamic>? model, {
  String buildingFilter = '',
  num? maxLevel,
}) {
  if (model == null) return const [];
  final out = <ModelBoxPart>[];
  final rawBuildings = model['buildings'];
  if (rawBuildings is List) {
    for (final raw in rawBuildings) {
      if (raw is! Map) continue;
      final b = Map<String, dynamic>.from(raw);
      final buildingId = b['node_id']?.toString() ?? '';
      if (buildingFilter.isNotEmpty && buildingId != buildingFilter) continue;
      final pos = b['position'];
      final ox = pos is Map ? (asNum(pos['x']) ?? 0).toDouble() : 0.0;
      final oz = pos is Map ? (asNum(pos['z']) ?? 0).toDouble() : 0.0;
      final rot = (asNum(b['rotation']) ?? 0).toDouble();
      final floors = b['floors'];
      if (floors is List) {
        for (final floor in floors) {
          if (floor is! Map) continue;
          final fm = Map<String, dynamic>.from(floor);
          final level = asNum(fm['level_number']);
          if (maxLevel != null && level != null && level > maxLevel) continue;
          final floorId = fm['node_id']?.toString() ?? '';
          final inner = <Map<String, dynamic>>[];
          for (final key in ['units', 'common_areas']) {
            final list = fm[key];
            if (list is! List) continue;
            for (final p in list) {
              if (p is Map) inner.add(Map<String, dynamic>.from(p));
            }
          }
          final parts = inner.isNotEmpty ? inner : [fm];
          for (final p in parts) {
            _addPart(
              out,
              p,
              originX: ox,
              originZ: oz,
              rotationDeg: rot,
              buildingId: buildingId,
              floorId: floorId,
              level: level,
            );
          }
        }
      }
      final cores = b['cores'];
      if (cores is List) {
        for (final core in cores) {
          if (core is! Map) continue;
          final cm = Map<String, dynamic>.from(core);
          final from = asNum(cm['from_level']);
          if (maxLevel != null && from != null && from > maxLevel) continue;
          _addPart(
            out,
            cm,
            originX: ox,
            originZ: oz,
            rotationDeg: rot,
            buildingId: buildingId,
            isCore: true,
            fromLevel: from,
          );
        }
      }
    }
  }
  if (buildingFilter.isEmpty) {
    final external = model['external_areas'];
    if (external is List) {
      for (final ext in external) {
        if (ext is! Map) continue;
        final e = Map<String, dynamic>.from(ext);
        final pos = e['position'];
        final ox = pos is Map ? (asNum(pos['x']) ?? 0).toDouble() : 0.0;
        final oz = pos is Map ? (asNum(pos['z']) ?? 0).toDouble() : 0.0;
        final rot = (asNum(e['rotation']) ?? 0).toDouble();
        _addPart(
          out,
          e,
          originX: ox,
          originZ: oz,
          rotationDeg: rot,
          isExternal: true,
        );
      }
    }
  }
  return out;
}

/// Scene bounds for camera framing (`fitCamera` on web).
({double minX, double minY, double minZ, double maxX, double maxY, double maxZ})? modelBounds(
  List<ModelBoxPart> parts,
) {
  if (parts.isEmpty) return null;
  var minX = double.infinity;
  var minY = double.infinity;
  var minZ = double.infinity;
  var maxX = -double.infinity;
  var maxY = -double.infinity;
  var maxZ = -double.infinity;
  for (final p in parts) {
    minX = math.min(minX, p.minX);
    minY = math.min(minY, p.minY);
    minZ = math.min(minZ, p.minZ);
    maxX = math.max(maxX, p.minX + p.width);
    maxY = math.max(maxY, p.minY + p.height);
    maxZ = math.max(maxZ, p.minZ + p.depth);
  }
  return (minX: minX, minY: minY, minZ: minZ, maxX: maxX, maxY: maxY, maxZ: maxZ);
}