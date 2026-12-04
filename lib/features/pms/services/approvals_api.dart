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

  /// Pending approvals total for tab badges (`GET /approvals/inbox/count`).
  Future<int> inboxCount({String? types, String? siteId}) async {
    final data = await count({
      if (types != null && types.isNotEmpty) 'type': types,
      if (siteId != null && siteId.isNotEmpty) 'site': siteId,
    });
    return totalFromInboxCountPayload(data);
  }

  static int totalFromInboxCountPayload(Map<String, dynamic> data) {
    final total = data['total'] ?? data['pending'] ?? data['count'];
    if (total is num) return total.toInt();
    final counts = data['counts'];
    if (counts is Map) {
      var sum = 0;
      for (final value in counts.values) {
        if (value is num) sum += value.toInt();
      }
      return sum;
    }
    return 0;
  }
}