import '../../../core/network/api_client.dart';
import '../../../core/network/api_helpers.dart';

class QualityApi {
  QualityApi(this._client);

  final ApiClient _client;

  String _projectBase(String projectId) => '/projects/$projectId/quality';

  Future<PaginatedResult> templates([Map<String, dynamic>? params]) async {
    final res = await _client.get<Map<String, dynamic>>(
      '/quality/checklist-templates',
      queryParameters: cleanQuery(params),
    );
    final data = unwrapDataMap(res.data);
    final list = data['templates'];
    return PaginatedResult(
      items: list is List ? asMapList(list) : asMapList(unwrapDataList(res.data)),
      pagination: unwrapPagination(res.data),
    );
  }

  Future<Map<String, dynamic>> getTemplate(String id) async {
    final res = await _client.get<Map<String, dynamic>>('/quality/checklist-templates/$id');
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> createTemplate(Map<String, dynamic> data) async {
    final res = await _client.post<Map<String, dynamic>>(
      '/quality/checklist-templates',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> updateTemplate(String id, Map<String, dynamic> data) async {
    final res = await _client.patch<Map<String, dynamic>>(
      '/quality/checklist-templates/$id',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> copyTemplate(String id, Map<String, dynamic> data) async {
    final res = await _client.post<Map<String, dynamic>>(
      '/quality/checklist-templates/$id/copy',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> applyChecklist(String projectId, Map<String, dynamic> data) async {
    final res = await _client.post<Map<String, dynamic>>(
      '${_projectBase(projectId)}/checklists/apply',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<PaginatedResult> inspections(
    String projectId, [
    Map<String, dynamic>? params,
  ]) async {
    final res = await _client.get<Map<String, dynamic>>(
      '${_projectBase(projectId)}/inspections',
      queryParameters: cleanQuery(params),
    );
    final data = unwrapDataMap(res.data);
    final list = data['inspections'];
    return PaginatedResult(
      items: list is List ? asMapList(list) : asMapList(unwrapDataList(res.data)),
      pagination: unwrapPagination(res.data),
    );
  }

  Future<Map<String, dynamic>> updateInspectionItem(
    String projectId,
    String inspectionId,
    String itemId,
    Map<String, dynamic> data,
  ) async {
    final res = await _client.patch<Map<String, dynamic>>(
      '${_projectBase(projectId)}/inspections/$inspectionId/items/$itemId',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<List<Map<String, dynamic>>> unitStates(String projectId) async {
    final res = await _client.get<Map<String, dynamic>>(
      '${_projectBase(projectId)}/unit-states',
    );
    final data = unwrapDataMap(res.data);
    final list = data['units'] ?? data['unit_states'];
    return list is List ? asMapList(list) : asMapList(unwrapDataList(res.data));
  }

  Future<Map<String, dynamic>> snagCounts(String projectId) async {
    final res = await _client.get<Map<String, dynamic>>(
      '${_projectBase(projectId)}/snags/counts',
    );
    return unwrapDataMap(res.data);
  }

  Future<PaginatedResult> snags(
    String projectId, [
    Map<String, dynamic>? params,
  ]) async {
    final res = await _client.get<Map<String, dynamic>>(
      '${_projectBase(projectId)}/snags',
      queryParameters: cleanQuery(params),
    );
    final data = unwrapDataMap(res.data);
    final list = data['snags'];
    return PaginatedResult(
      items: list is List ? asMapList(list) : asMapList(unwrapDataList(res.data)),
      pagination: unwrapPagination(res.data),
    );
  }

  Future<Map<String, dynamic>> getSnag(String projectId, String snagId) async {
    final res = await _client.get<Map<String, dynamic>>(
      '${_projectBase(projectId)}/snags/$snagId',
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> createSnag(String projectId, Map<String, dynamic> data) async {
    final res = await _client.post<Map<String, dynamic>>(
      '${_projectBase(projectId)}/snags',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> updateSnag(
    String projectId,
    String snagId,
    Map<String, dynamic> data,
  ) async {
    final res = await _client.patch<Map<String, dynamic>>(
      '${_projectBase(projectId)}/snags/$snagId',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> markSnagFixed(
    String projectId,
    String snagId, {
    Map<String, dynamic> data = const {},
  }) async {
    final res = await _client.post<Map<String, dynamic>>(
      '${_projectBase(projectId)}/snags/$snagId/mark-fixed',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> approveSnag(
    String projectId,
    String snagId, {
    Map<String, dynamic> data = const {},
  }) async {
    final res = await _client.post<Map<String, dynamic>>(
      '${_projectBase(projectId)}/snags/$snagId/approve',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> declineSnag(
    String projectId,
    String snagId,
    Map<String, dynamic> data,
  ) async {
    final res = await _client.post<Map<String, dynamic>>(
      '${_projectBase(projectId)}/snags/$snagId/decline',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> colours(
    String projectId, [
    Map<String, dynamic>? params,
  ]) async {
    final res = await _client.get<Map<String, dynamic>>(
      '/projects/$projectId/structure/progress',
      queryParameters: cleanQuery({
        ...?params,
        'mode': 'quality',
      }),
    );
    return unwrapDataMap(res.data);
  }
}