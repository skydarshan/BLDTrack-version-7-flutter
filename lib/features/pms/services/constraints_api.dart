import '../../../core/network/api_client.dart';
import '../../../core/network/api_helpers.dart';

class ConstraintListResult {
  const ConstraintListResult({
    required this.constraints,
    required this.counts,
    this.pagination,
  });

  final List<Map<String, dynamic>> constraints;
  final Map<String, int> counts;
  final Map<String, dynamic>? pagination;
}

class ConstraintsApi {
  ConstraintsApi(this._client);

  final ApiClient _client;

  /// Filters: status (comma list), type, owner, task, structure_node, overdue, page, limit.
  Future<ConstraintListResult> list(
    String projectId, [
    Map<String, dynamic>? params,
  ]) async {
    final res = await _client.get<Map<String, dynamic>>(
      '/projects/$projectId/constraints',
      queryParameters: cleanQuery(params),
    );
    final data = unwrapDataMap(res.data);
    final raw = data['constraints'];
    final countsRaw = data['counts'];
    final counts = <String, int>{};
    if (countsRaw is Map) {
      countsRaw.forEach((key, value) {
        if (value is num) counts[key.toString()] = value.toInt();
      });
    }
    return ConstraintListResult(
      constraints: raw is List ? asMapList(raw) : const [],
      counts: counts,
      pagination: unwrapPagination(res.data),
    );
  }

  Future<Map<String, dynamic>> getById(String projectId, String constraintId) async {
    final res = await _client.get<Map<String, dynamic>>(
      '/projects/$projectId/constraints/$constraintId',
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> create(
    String projectId,
    Map<String, dynamic> body,
  ) async {
    final res = await _client.post<Map<String, dynamic>>(
      '/projects/$projectId/constraints',
      data: body,
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> update(
    String projectId,
    String constraintId,
    Map<String, dynamic> body,
  ) async {
    final res = await _client.patch<Map<String, dynamic>>(
      '/projects/$projectId/constraints/$constraintId',
      data: body,
    );
    return unwrapDataMap(res.data);
  }

  Future<void> delete(String projectId, String constraintId) async {
    await _client.delete<Map<String, dynamic>>(
      '/projects/$projectId/constraints/$constraintId',
    );
  }

  /// Task assignees: description, optional title, type, due date. Owner is the coordinator.
  Future<Map<String, dynamic>> raiseFromTask(
    String taskId,
    Map<String, dynamic> body,
  ) async {
    final res = await _client.post<Map<String, dynamic>>(
      '/tasks/$taskId/constraints',
      data: body,
    );
    return unwrapDataMap(res.data);
  }
}
