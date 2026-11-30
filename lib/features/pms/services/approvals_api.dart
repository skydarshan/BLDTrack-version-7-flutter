import '../../../core/network/api_client.dart';
import '../../../core/network/api_helpers.dart';

class ApprovalsInboxResult {
  const ApprovalsInboxResult({
    required this.items,
    this.counts = const {},
    this.pagination,
  });

  final List<Map<String, dynamic>> items;
  final Map<String, dynamic> counts;
  final Map<String, dynamic>? pagination;
}

class ApprovalsApi {
  ApprovalsApi(this._client);

  final ApiClient _client;
  static const _base = '/approvals/inbox';

  Future<ApprovalsInboxResult> inbox([Map<String, dynamic>? params]) async {
    final res = await _client.get<Map<String, dynamic>>(
      _base,
      queryParameters: cleanQuery(params),
    );
    final data = unwrapDataMap(res.data);
    final items = data['items'];
    final countsRaw = data['counts'];
    return ApprovalsInboxResult(
      items: items is List ? asMapList(items) : const [],
      counts: countsRaw is Map ? Map<String, dynamic>.from(countsRaw) : const {},
      pagination: unwrapPagination(res.data),
    );
  }

  Future<Map<String, dynamic>> count([Map<String, dynamic>? params]) async {
    final res = await _client.get<Map<String, dynamic>>(
      '$_base/count',
      queryParameters: cleanQuery(params),
    );
    return unwrapDataMap(res.data);
  }
}