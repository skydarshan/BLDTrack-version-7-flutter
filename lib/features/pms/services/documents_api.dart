import '../../../core/network/api_client.dart';
import '../../../core/network/api_helpers.dart';

class DocumentsApi {
  DocumentsApi(this._client);

  final ApiClient _client;

  Future<({List<Map<String, dynamic>> folders, List<Map<String, dynamic>> tree})> folders(
    Map<String, dynamic> params,
  ) async {
    final res = await _client.get<Map<String, dynamic>>(
      '/documents/folders',
      queryParameters: cleanQuery(params),
    );
    final data = unwrapDataMap(res.data);
    final treeRaw = data['tree'] ?? data['roots'];
    final foldersRaw = data['folders'];
    return (
      folders: foldersRaw is List ? asMapList(foldersRaw) : <Map<String, dynamic>>[],
      tree: treeRaw is List ? asMapList(treeRaw) : <Map<String, dynamic>>[],
    );
  }

  Future<Map<String, dynamic>> createFolder(Map<String, dynamic> data) async {
    final res = await _client.post<Map<String, dynamic>>('/documents/folders', data: data);
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> updateFolder(String id, Map<String, dynamic> data) async {
    final res = await _client.patch<Map<String, dynamic>>('/documents/folders/$id', data: data);
    return unwrapDataMap(res.data);
  }

  Future<void> removeFolder(String id) =>
      _client.delete<Map<String, dynamic>>('/documents/folders/$id');

  Future<List<Map<String, dynamic>>> folderTemplates() async {
    final res = await _client.get<Map<String, dynamic>>('/documents/folder-templates');
    final data = unwrapDataMap(res.data);
    final list = data['templates'] ?? data['folder_templates'];
    return list is List ? asMapList(list) : asMapList(unwrapDataList(res.data));
  }

  Future<Map<String, dynamic>> applyFolderTemplate(Map<String, dynamic> data) async {
    final res = await _client.post<Map<String, dynamic>>(
      '/documents/folder-templates/apply',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<PaginatedResult> list([Map<String, dynamic>? params]) async {
    final res = await _client.get<Map<String, dynamic>>(
      '/documents',
      queryParameters: cleanQuery(params),
    );
    final data = unwrapDataMap(res.data);
    final docs = data['documents'];
    final items = docs is List
        ? asMapList(docs)
        : asMapList(unwrapDataList(res.data));
    return PaginatedResult(
      items: items,
      pagination: unwrapPagination(res.data),
    );
  }

  Future<Map<String, dynamic>> getById(String id) async {
    final res = await _client.get<Map<String, dynamic>>('/documents/$id');
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> data) async {
    final res = await _client.post<Map<String, dynamic>>('/documents', data: data);
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> update(String id, Map<String, dynamic> data) async {
    final res = await _client.patch<Map<String, dynamic>>('/documents/$id', data: data);
    return unwrapDataMap(res.data);
  }

  Future<void> remove(String id) =>
      _client.delete<Map<String, dynamic>>('/documents/$id');

  Future<List<Map<String, dynamic>>> revisions(String id) async {
    final res = await _client.get<Map<String, dynamic>>('/documents/$id/revisions');
    final data = unwrapDataMap(res.data);
    final list = data['revisions'];
    return list is List ? asMapList(list) : asMapList(unwrapDataList(res.data));
  }

  Future<Map<String, dynamic>> addRevision(String id, Map<String, dynamic> data) async {
    final res = await _client.post<Map<String, dynamic>>(
      '/documents/$id/revisions',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> revisionDownload(
    String id,
    String revisionId, {
    Map<String, dynamic>? params,
  }) async {
    final res = await _client.get<Map<String, dynamic>>(
      '/documents/$id/revisions/$revisionId/download',
      queryParameters: cleanQuery(params),
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> latestRevision(
    String id, {
    Map<String, dynamic>? params,
  }) async {
    final res = await _client.get<Map<String, dynamic>>(
      '/documents/$id/latest-revision',
      queryParameters: cleanQuery(params),
    );
    return unwrapDataMap(res.data);
  }

  Future<PaginatedResult> unfiled([Map<String, dynamic>? params]) async {
    final res = await _client.get<Map<String, dynamic>>(
      '/documents/unfiled',
      queryParameters: cleanQuery(params),
    );
    return PaginatedResult(
      items: asMapList(unwrapDataList(res.data)),
      pagination: unwrapPagination(res.data),
    );
  }

  Future<PaginatedResult> search([Map<String, dynamic>? params]) async {
    final res = await _client.get<Map<String, dynamic>>(
      '/documents/search',
      queryParameters: cleanQuery(params),
    );
    final data = unwrapDataMap(res.data);
    final hits = data['documents'] ?? data['results'];
    final items = hits is List
        ? asMapList(hits)
        : asMapList(unwrapDataList(res.data));
    return PaginatedResult(
      items: items,
      pagination: unwrapPagination(res.data),
    );
  }

  Future<Map<String, dynamic>> setStatus(String id, Map<String, dynamic> data) async {
    final res = await _client.post<Map<String, dynamic>>('/documents/$id/status', data: data);
    return unwrapDataMap(res.data);
  }

  Future<List<Map<String, dynamic>>> pins(String id, String revisionId) async {
    final res = await _client.get<Map<String, dynamic>>(
      '/documents/$id/revisions/$revisionId/pins',
    );
    final data = unwrapDataMap(res.data);
    final list = data['pins'];
    return list is List ? asMapList(list) : asMapList(unwrapDataList(res.data));
  }

  Future<Map<String, dynamic>> createPin(
    String id,
    String revisionId,
    Map<String, dynamic> data,
  ) async {
    final res = await _client.post<Map<String, dynamic>>(
      '/documents/$id/revisions/$revisionId/pins',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> updatePin(
    String id,
    String revisionId,
    String pinId,
    Map<String, dynamic> data,
  ) async {
    final res = await _client.patch<Map<String, dynamic>>(
      '/documents/$id/revisions/$revisionId/pins/$pinId',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<void> removePin(String id, String revisionId, String pinId) async {
    await _client.delete<Map<String, dynamic>>(
      '/documents/$id/revisions/$revisionId/pins/$pinId',
    );
  }
}