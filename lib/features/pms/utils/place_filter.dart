/// Location + work type filters for timeline / board (web `TaskPlaceFilters`).
class TaskPlaceFilter {
  const TaskPlaceFilter({this.structureNode = '', this.workType = ''});

  final String structureNode;
  final String workType;

  static const empty = TaskPlaceFilter();

  TaskPlaceFilter copyWith({String? structureNode, String? workType}) {
    return TaskPlaceFilter(
      structureNode: structureNode ?? this.structureNode,
      workType: workType ?? this.workType,
    );
  }

  bool get isActive => structureNode.isNotEmpty || workType.isNotEmpty;
}

Map<String, dynamic> placeFilterQuery(TaskPlaceFilter filter) {
  return {
    if (filter.structureNode.isNotEmpty) 'structure_node': filter.structureNode,
    if (filter.workType.isNotEmpty) 'work_type': filter.workType,
  };
}