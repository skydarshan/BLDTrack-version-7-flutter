import '../../../core/network/api_client.dart';
import '../../../core/network/api_helpers.dart';

class LabourApi {
  LabourApi(this._client);

  final ApiClient _client;
  static const _trades = '/labour-trades';
  static const _attendance = '/labour-attendance';

  Future<PaginatedResult> listTrades([Map<String, dynamic>? params]) async {
    final res = await _client.get<Map<String, dynamic>>(
      _trades,
      queryParameters: cleanQuery(params),
    );
    final data = unwrapDataMap(res.data);
    final list = data['trades'];
    return PaginatedResult(
      items: list is List ? asMapList(list) : asMapList(unwrapDataList(res.data)),
      pagination: unwrapPagination(res.data),
    );
  }

  Future<Map<String, dynamic>> getTrade(String id) async {
    final res = await _client.get<Map<String, dynamic>>('$_trades/$id');
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> createTrade(Map<String, dynamic> data) async {
    final res = await _client.post<Map<String, dynamic>>(_trades, data: data);
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> updateTrade(String id, Map<String, dynamic> data) async {
    final res = await _client.patch<Map<String, dynamic>>('$_trades/$id', data: data);
    return unwrapDataMap(res.data);
  }

  Future<void> deleteTrade(String id) =>
      _client.delete<Map<String, dynamic>>('$_trades/$id');

  Future<PaginatedResult> listAttendance([Map<String, dynamic>? params]) async {
    final res = await _client.get<Map<String, dynamic>>(
      _attendance,
      queryParameters: cleanQuery(params),
    );
    final data = unwrapDataMap(res.data);
    final nested = data['attendance'] ?? data['sheets'];
    final items = nested is List
        ? asMapList(nested)
        : asMapList(unwrapDataList(res.data));
    return PaginatedResult(
      items: items,
      pagination: unwrapPagination(res.data),
    );
  }

  Future<Map<String, dynamic>> getAttendance(String id) async {
    final res = await _client.get<Map<String, dynamic>>('$_attendance/$id');
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> forDate({
    required String siteId,
    String? date,
  }) async {
    final res = await _client.get<Map<String, dynamic>>(
      '$_attendance/for-date',
      queryParameters: cleanQuery({
        'site': siteId,
        if (date != null && date.isNotEmpty) 'date': date,
      }),
    );
    return unwrapDataMap(res.data);
  }

  Future<List<Map<String, dynamic>>> dprPreview({
    required String siteId,
    String? date,
  }) async {
    final bundle = await dprPreviewBundle(siteId: siteId, date: date);
    final rows = bundle['rows'] ?? bundle['labour'];
    return rows is List ? asMapList(rows) : const [];
  }

  Future<Map<String, dynamic>> dprPreviewBundle({
    required String siteId,
    String? date,
  }) async {
    final res = await _client.get<Map<String, dynamic>>(
      '$_attendance/dpr-preview',
      queryParameters: cleanQuery({
        'site': siteId,
        if (date != null && date.isNotEmpty) 'date': date,
      }),
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> createAttendance(Map<String, dynamic> data) async {
    final res = await _client.post<Map<String, dynamic>>(_attendance, data: data);
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> updateAttendance(
    String id,
    Map<String, dynamic> data,
  ) async {
    final res = await _client.patch<Map<String, dynamic>>('$_attendance/$id', data: data);
    return unwrapDataMap(res.data);
  }

  Future<void> deleteAttendance(String id) =>
      _client.delete<Map<String, dynamic>>('$_attendance/$id');

  Future<Map<String, dynamic>> submitAttendance(
    String id, {
    Map<String, dynamic> data = const {},
  }) async {
    final res = await _client.post<Map<String, dynamic>>(
      '$_attendance/$id/submit',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> approveAttendance(
    String id, {
    Map<String, dynamic> data = const {},
  }) async {
    final res = await _client.post<Map<String, dynamic>>(
      '$_attendance/$id/approve',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> declineAttendance(
    String id,
    Map<String, dynamic> data,
  ) async {
    final res = await _client.post<Map<String, dynamic>>(
      '$_attendance/$id/decline',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<PaginatedResult> pendingApprovals([Map<String, dynamic>? params]) async {
    final res = await _client.get<Map<String, dynamic>>(
      '$_attendance/approvals/pending',
      queryParameters: cleanQuery(params),
    );
    final data = unwrapDataMap(res.data);
    final nested = data['attendance'] ?? data['sheets'];
    final items = nested is List
        ? asMapList(nested)
        : asMapList(unwrapDataList(res.data));
    return PaginatedResult(
      items: items,
      pagination: unwrapPagination(res.data),
    );
  }
}