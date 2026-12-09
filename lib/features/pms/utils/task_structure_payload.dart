import '../../../core/network/api_helpers.dart';

/// One structure link on a task (node + optional core floor level).
class TaskStructureLink {
  const TaskStructureLink({required this.nodeId, this.floorLevel});

  final String nodeId;
  final int? floorLevel;

  Map<String, dynamic> toJson() => {
        'node': nodeId,
        if (floorLevel != null) 'floor_level': floorLevel,
      };
}

class InheritedTaskStructure {
  const InheritedTaskStructure({this.links = const [], this.workType});

  final List<TaskStructureLink> links;
  final Map<String, dynamic>? workType;
}

List<TaskStructureLink> parseTaskStructureLinks(dynamic raw) {
  final out = <TaskStructureLink>[];
  if (raw is! List) return out;
  for (final entry in raw) {
    if (entry is Map) {
      final nodeId = idOf(entry['node'] ?? entry);
      if (nodeId == null || nodeId.isEmpty) continue;
      final level = entry['floor_level'];
      out.add(TaskStructureLink(
        nodeId: nodeId,
        floorLevel: level is num ? level.toInt() : int.tryParse('$level'),
      ));
    } else if (entry != null && entry.toString().trim().isNotEmpty) {
      out.add(TaskStructureLink(nodeId: entry.toString().trim()));
    }
  }
  return out;
}

bool sameStructureLinks(List<TaskStructureLink> a, List<TaskStructureLink> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].nodeId != b[i].nodeId || a[i].floorLevel != b[i].floorLevel) {
      return false;
    }
  }
  return true;
}

/// Mirrors web `taskStructurePayload`.
Map<String, dynamic> taskStructurePayload({
  required List<TaskStructureLink> links,
  required String? workTypeId,
  required InheritedTaskStructure? inherited,
  bool editing = false,
}) {
  final inheritedLinks = inherited?.links ?? const [];
  final inheritedTypeId = idOf(inherited?.workType);
  final ownLinks = inheritedLinks.isNotEmpty &&
          sameStructureLinks(links, inheritedLinks)
      ? <TaskStructureLink>[]
      : links;
  final workType = workTypeId != null &&
          workTypeId.isNotEmpty &&
          workTypeId != inheritedTypeId
      ? workTypeId
      : null;

  if (editing) {
    return {
      'structure_nodes': ownLinks.map((l) => l.toJson()).toList(),
      'work_type': workType,
    };
  }
  final out = <String, dynamic>{};
  if (ownLinks.isNotEmpty) {
    out['structure_nodes'] = ownLinks.map((l) => l.toJson()).toList();
  }
  if (workType != null) out['work_type'] = workType;
  return out;
}

/// Ensures task create/update bodies always send `structure_nodes` as objects.
Map<String, dynamic> normalizeTaskWriteBody(Map<String, dynamic> data) {
  if (!data.containsKey('structure_nodes')) return data;
  final out = Map<String, dynamic>.from(data);
  out['structure_nodes'] = parseTaskStructureLinks(data['structure_nodes'])
      .map((l) => l.toJson())
      .toList();
  return out;
}