import '../../../core/network/api_client.dart';
import '../../../core/network/api_helpers.dart';

class LinksApi {
  LinksApi(this._client);

  final ApiClient _client;

  Future<Map<String, dynamic>> fetch(
    String type,
    String id, {
    String types = 'tasks,files,documents,drawings,constraints',
    int limit = 10,
  }) async {
    final res = await _client.get<Map<String, dynamic>>(
      '/links/$type/$id',
      queryParameters: {
        'types': types,
        'limit': limit,
      },
    );
    return unwrapDataMap(res.data);
  }
}