import '../../../core/network/api_helpers.dart';

/// Same fallback the web 3D meshes use (`progressModelGrid.js`).
const String gridFallbackColor = '#E5E7EB';

class GridPart {
  const GridPart({
    required this.id,
    required this.name,
    required this.code,
    required this.type,
  });

  final String id;
  final String name;
  final String code;
  final String type;
}

class GridFloor {
  const GridFloor({
    required this.id,
    required this.level,
    required this.name,
    required this.cells,
  });

  final String id;
  final num? level;
  final String name;
  final List<GridPart> cells;
}

class GridBuilding {
  const GridBuilding({
    required this.id,
    required this.name,
    required this.floors,
    required this.cores,
  });

  final String id;
  final String name;
  final List<GridFloor> floors;
  final List<GridPart> cores;
}

class GridSections {
  const GridSections({
    required this.buildings,
    required this.external,
  });

  final List<GridBuilding> buildings;
  final List<GridPart> external;
}

GridPart _partOf(Map<String, dynamic> part) {
  return GridPart(
    id: part['node_id']?.toString() ?? '',
    name: part['name']?.toString() ?? '',
    code: part['code']?.toString() ?? '',
    type: part['type']?.toString() ?? '',
  );
}

/// Tower × floor tiles from the same `model` the 3D viewer draws (web `gridSections`).
GridSections gridSections(
  Map<String, dynamic>? model, {
  String buildingId = '',
  num? maxLevel,
}) {
  if (model == null) {
    return const GridSections(buildings: [], external: []);
  }
  final buildings = <GridBuilding>[];
  final rawBuildings = model['buildings'];
  if (rawBuildings is List) {
    for (final raw in rawBuildings) {
      if (raw is! Map) continue;
      final b = Map<String, dynamic>.from(raw);
      final bid = b['node_id']?.toString() ?? '';
      if (buildingId.isNotEmpty && bid != buildingId) continue;
      final floors = <GridFloor>[];
      final rawFloors = b['floors'];
      if (rawFloors is List) {
        final sorted = rawFloors.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          ..sort((a, c) => (asNum(c['level_number']) ?? 0).compareTo(asNum(a['level_number']) ?? 0));
        for (final floor in sorted) {
          final level = asNum(floor['level_number']);
          if (maxLevel != null && level != null && level > maxLevel) continue;
          final cells = <GridPart>[];
          for (final key in ['units', 'common_areas']) {
            final list = floor[key];
            if (list is! List) continue;
            for (final e in list) {
              if (e is Map) cells.add(_partOf(Map<String, dynamic>.from(e)));
            }
          }
          final floorCells = cells.isNotEmpty
              ? cells
              : [_partOf(Map<String, dynamic>.from(floor))];
          floors.add(GridFloor(
            id: floor['node_id']?.toString() ?? '',
            level: level,
            name: floor['name']?.toString() ?? '',
            cells: floorCells,
          ));
        }
      }
      final cores = <GridPart>[];
      final rawCores = b['cores'];
      if (rawCores is List) {
        for (final core in rawCores) {
          if (core is! Map) continue;
          final cm = Map<String, dynamic>.from(core);
          final from = asNum(cm['from_level']);
          if (maxLevel != null && from != null && from > maxLevel) continue;
          cores.add(_partOf(cm));
        }
      }
      buildings.add(GridBuilding(
        id: bid,
        name: b['name']?.toString() ?? 'Building',
        floors: floors,
        cores: cores,
      ));
    }
  }
  final external = buildingId.isNotEmpty
      ? <GridPart>[]
      : (model['external_areas'] is List)
          ? (model['external_areas'] as List)
              .whereType<Map>()
              .map((e) => _partOf(Map<String, dynamic>.from(e)))
              .toList()
          : <GridPart>[];
  return GridSections(buildings: buildings, external: external);
}

/// Legible label colour on a progress tile background (web `textOnColor`).
String textOnColor(String? hex) {
  var h = (hex ?? '').replaceAll('#', '');
  if (h.length != 6 || int.tryParse(h, radix: 16) == null) return '#1e293b';
  final r = int.parse(h.substring(0, 2), radix: 16);
  final g = int.parse(h.substring(2, 4), radix: 16);
  final b = int.parse(h.substring(4, 6), radix: 16);
  final lum = (r * 299 + g * 587 + b * 114) / 1000;
  return lum > 160 ? '#1e293b' : '#ffffff';
}