import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Open new task form scoped to a project (web project detail “+ Add Task”).
Future<bool?> openNewProjectTask(BuildContext context, String projectId) {
  if (projectId.isEmpty) return Future.value(null);
  final query = Uri(queryParameters: {'project': projectId}).query;
  return context.push<bool>(
    '/pms/tasks/new${query.isEmpty ? '' : '?$query'}',
  );
}