import '../../../core/network/api_client.dart';
import '../../../core/network/api_helpers.dart';
import '../../pms/services/projects_api.dart';
import '../utils/module_catalog.dart';

/// Generic REST CRUD for `/api/v1/{resource}` masters.
class MasterResourceApi {
  MasterResourceApi(this._client, this.resourcePath);

  final ApiClient _client;
  final String resourcePath;

  Future<PaginatedResult> list([Map<String, dynamic>? params]) async {
    final res = await _client.get<Map<String, dynamic>>(
      resourcePath,
      queryParameters: _clean(params),
    );
    return PaginatedResult(
      items: unwrapDataList(res.data)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(),
      pagination: unwrapPagination(res.data),
    );
  }

  /// Loads every page so pickers show the full master list, including newly added rows.
  Future<List<Map<String, dynamic>>> listAll([Map<String, dynamic>? params]) async {
    final all = <Map<String, dynamic>>[];
    var page = 1;
    while (page <= 50) {
      final res = await list({
        ...?params,
        'page': page,
        'limit': 100,
      });
      all.addAll(res.items);
      final totalPages = (res.pagination?['totalPages'] as num?)?.toInt() ?? 1;
      if (page >= totalPages || res.items.isEmpty) break;
      page += 1;
    }
    return all;
  }

  Future<Map<String, dynamic>> getById(String id) async {
    final res = await _client.get<Map<String, dynamic>>('$resourcePath/$id');
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> data) async {
    final res = await _client.post<Map<String, dynamic>>(resourcePath, data: data);
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> update(String id, Map<String, dynamic> data) async {
    final res = await _client.put<Map<String, dynamic>>('$resourcePath/$id', data: data);
    return unwrapDataMap(res.data);
  }

  Future<void> delete(String id) =>
      _client.delete<Map<String, dynamic>>('$resourcePath/$id');

  Map<String, dynamic>? _clean(Map<String, dynamic>? params) {
    if (params == null) return null;
    final out = <String, dynamic>{};
    params.forEach((k, v) {
      if (v == null) return;
      if (v is String && v.isEmpty) return;
      out[k] = v;
    });
    return out.isEmpty ? null : out;
  }
}

class SettingsApis {
  SettingsApis(ApiClient client)
      : users = MasterResourceApi(client, '/users'),
        roles = MasterResourceApi(client, '/roles'),
        locations = MasterResourceApi(client, '/locations'),
        companies = MasterResourceApi(client, '/companies'),
        sites = MasterResourceApi(client, '/sites'),
        siteStaff = MasterResourceApi(client, '/site-staff'),
        contractors = MasterResourceApi(client, '/contractors'),
        activities = MasterResourceApi(client, '/activities'),
        subActivities = MasterResourceApi(client, '/sub-activities'),
        uoms = MasterResourceApi(client, '/uoms'),
        gsts = MasterResourceApi(client, '/gsts'),
        brands = MasterResourceApi(client, '/brands'),
        categories = MasterResourceApi(client, '/categories'),
        subCategories = MasterResourceApi(client, '/sub-categories'),
        vendors = MasterResourceApi(client, '/vendors'),
        items = MasterResourceApi(client, '/items'),
        miscConfigs = MasterResourceApi(client, '/miscellaneous-configs'),
        auditLogs = MasterResourceApi(client, '/audit-logs'),
        modules = MasterResourceApi(client, '/modules'),
        _client = client;

  final ApiClient _client;
  final MasterResourceApi users;
  final MasterResourceApi roles;
  final MasterResourceApi locations;
  final MasterResourceApi companies;
  final MasterResourceApi sites;
  final MasterResourceApi siteStaff;
  final MasterResourceApi contractors;
  final MasterResourceApi activities;
  final MasterResourceApi subActivities;
  final MasterResourceApi uoms;
  final MasterResourceApi gsts;
  final MasterResourceApi brands;
  final MasterResourceApi categories;
  final MasterResourceApi subCategories;
  final MasterResourceApi vendors;
  final MasterResourceApi items;
  final MasterResourceApi miscConfigs;
  final MasterResourceApi auditLogs;
  final MasterResourceApi modules;

  Future<Map<String, dynamic>?> getOrganization() async {
    final res = await _client.get<Map<String, dynamic>>('/organizations/current');
    final data = unwrapDataMap(res.data);
    return data.isEmpty ? null : data;
  }

  Future<Map<String, dynamic>> updateOrganization(Map<String, dynamic> data) async {
    final res = await _client.put<Map<String, dynamic>>(
      '/organizations/current',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  /// Every catalog page, so role permissions see modules beyond the first page.
  Future<List<Map<String, dynamic>>> listModules() => modules.listAll({
        'sortBy': 'displayName',
        'sortOrder': 'asc',
      });

  Future<List<Map<String, dynamic>>> listPermissionDefs() async {
    final res = await _client.get<Map<String, dynamic>>('/permissions');
    final parsed = permissionDefsFromResponse(res.data);
    if (parsed.isNotEmpty) return parsed;
    return unwrapDataList(res.data)
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>?> getNotificationEmail() async {
    final res = await _client.get<Map<String, dynamic>>(
      '/organizations/current/notification-email',
    );
    final data = unwrapDataMap(res.data);
    return data.isEmpty ? null : data;
  }

  Future<Map<String, dynamic>> updateNotificationEmail(
    Map<String, dynamic> data,
  ) async {
    final res = await _client.put<Map<String, dynamic>>(
      '/organizations/current/notification-email',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> verifyNotificationEmail(
    Map<String, dynamic> data,
  ) async {
    final res = await _client.post<Map<String, dynamic>>(
      '/organizations/current/notification-email/verify',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> testNotificationEmail({
    String? recipientEmail,
  }) async {
    final body = <String, dynamic>{};
    final recipient = recipientEmail?.trim();
    if (recipient != null && recipient.isNotEmpty) {
      body['recipientEmail'] = recipient.toLowerCase();
    }
    final res = await _client.post<Map<String, dynamic>>(
      '/organizations/current/notification-email/test',
      data: body,
    );
    return unwrapDataMap(res.data);
  }

  /// GET /email-templates?module=procurement|inventory|project_management
  Future<List<Map<String, dynamic>>> listEmailTemplates(String module) async {
    final res = await _client.get<Map<String, dynamic>>(
      '/email-templates',
      queryParameters: {'module': module},
    );
    final data = res.data?['data'];
    if (data is List) return asMapList(data);
    if (data is! Map) return const [];
    final map = Map<String, dynamic>.from(data);
    final direct = map['templates'];
    if (direct is List && direct.isNotEmpty) return asMapList(direct);
    final groups = map['modules'];
    if (groups is! List) {
      return direct is List ? asMapList(direct) : const [];
    }
    final rows = <Map<String, dynamic>>[];
    for (final section in groups) {
      if (section is! Map) continue;
      final templates = section['templates'];
      if (templates is List) rows.addAll(asMapList(templates));
    }
    return rows;
  }

  Future<Map<String, dynamic>> getEmailTemplate(String key) async {
    final res = await _client.get<Map<String, dynamic>>(
      '/email-templates/${Uri.encodeComponent(key)}',
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> updateEmailTemplate(
    String key,
    Map<String, dynamic> data,
  ) async {
    final res = await _client.put<Map<String, dynamic>>(
      '/email-templates/${Uri.encodeComponent(key)}',
      data: data,
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> resetEmailTemplate(String key) async {
    final res = await _client.post<Map<String, dynamic>>(
      '/email-templates/${Uri.encodeComponent(key)}/reset',
      data: const {},
    );
    return unwrapDataMap(res.data);
  }

  /// GET /items/:id/uom-options — allowed UOMs for procurement lines.
  Future<List<Map<String, dynamic>>> getItemUomOptions(String itemId) async {
    final res = await _client.get<Map<String, dynamic>>('/items/$itemId/uom-options');
    return asMapList(unwrapDataList(res.data));
  }

  /// POST /items/:id/convert-uom — backend conversion math.
  Future<Map<String, dynamic>> convertItemUom(
    String itemId, {
    required String fromUom,
    required String toUom,
    required num qty,
    num? rate,
  }) async {
    final res = await _client.post<Map<String, dynamic>>(
      '/items/$itemId/convert-uom',
      data: {
        'from_uom': fromUom,
        'to_uom': toUom,
        'qty': qty,
        'rate': ?rate,
      },
    );
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> auditLogStats([Map<String, dynamic>? params]) async {
    final res = await _client.get<Map<String, dynamic>>(
      '/audit-logs/stats',
      queryParameters: cleanQuery(params),
    );
    return unwrapDataMap(res.data);
  }
}
