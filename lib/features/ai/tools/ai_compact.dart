import '../../../core/network/api_helpers.dart';

/// Shrinks API payloads so a tool result fits a 4k-token context window.
///
/// The model only needs identifiers, names, statuses, dates and amounts;
/// nested arrays (line items, histories, media) are summarised as counts.
abstract final class AiCompact {
  static const _maxString = 80;
  static const _maxKeys = 14;
  static final _idKey = RegExp(r'(^_?id$|_id$|Id$)');

  static const _dropKeys = {
    '__v',
    'password',
    'token',
    'accessToken',
    'refreshToken',
    'organisation',
    'organization',
    'organization_id',
    'organisation_id',
    'createdBy',
    'updatedBy',
    'created_by',
    'updated_by',
    'media',
    'attachments',
    'files',
    'documents',
    'images',
    'history',
    'histories',
    'comments',
    'audit',
    'permissions',
  };

  /// One record: scalars kept (trimmed), nested maps flattened to a label,
  /// lists reduced to their length.
  static Map<String, dynamic> record(
    Map<String, dynamic> row, {
    Set<String>? only,
  }) {
    final out = <String, dynamic>{};
    row.forEach((key, value) {
      if (out.length >= _maxKeys) return;
      if (only != null && !only.contains(key)) return;
      if (_dropKeys.contains(key) || value == null) return;
      var name = key;
      if (_idKey.hasMatch(key)) {
        if (value is! Map) return;
        name = key.replaceFirst(_idKey, '');
        if (name.isEmpty) return;
      }
      final v = _value(value);
      if (v == null) return;
      if (value is List) {
        if (value.isNotEmpty) out['${name}_count'] = value.length;
        return;
      }
      out[name] = v;
    });
    return out;
  }

  static List<Map<String, dynamic>> records(
    Iterable<Map<String, dynamic>> rows, {
    int limit = 8,
    Set<String>? only,
  }) =>
      rows.take(limit).map((r) => record(r, only: only)).toList();

  /// Totals from a `{counts: {...}}` or flat `{status: n}` map.
  static Map<String, dynamic> counts(Map<String, dynamic>? raw) {
    if (raw == null) return const {};
    final source = raw['counts'] is Map
        ? Map<String, dynamic>.from(raw['counts'] as Map)
        : raw;
    final out = <String, dynamic>{};
    source.forEach((key, value) {
      if (value is num) {
        out[key] = value;
      } else if (value is Map) {
        final nested = counts(Map<String, dynamic>.from(value));
        if (nested.isNotEmpty) out[key] = nested;
      }
    });
    return out;
  }

  /// Fuller view of one record for "tell me about X": more fields, and lists
  /// of linked records keep their names instead of collapsing to a count.
  static Map<String, dynamic> detail(Map<String, dynamic> row) {
    final out = <String, dynamic>{};
    row.forEach((key, value) {
      if (out.length >= 30) return;
      if (_dropKeys.contains(key) || value == null) return;
      var name = key;
      if (_idKey.hasMatch(key)) {
        if (value is! Map) return;
        name = key.replaceFirst(_idKey, '');
        if (name.isEmpty) return;
      }
      if (value is List) {
        final names = labels(value);
        if (names.isNotEmpty) {
          out[name] = names.length > 12 ? [...names.take(12), '+${names.length - 12} more'] : names;
        } else if (value.isNotEmpty) {
          out['${name}_count'] = value.length;
        }
        return;
      }
      if (value is Map) {
        final map = Map<String, dynamic>.from(value);
        final named = _label(map);
        if (named != null) {
          out[name] = named;
        } else {
          final nested = record(map);
          nested.removeWhere((_, v) => v is Map || v is List);
          if (nested.isNotEmpty) out[name] = nested.length > 8 ? Map.fromEntries(nested.entries.take(8)) : nested;
        }
        return;
      }
      final v = _value(value);
      if (v != null) out[name] = v;
    });
    return out;
  }

  /// Human label for a populated reference, a plain string or a list of them.
  static String? label(Object? value) {
    if (value is Map) return _label(Map<String, dynamic>.from(value));
    if (value is List) {
      final names = labels(value);
      return names.isEmpty ? null : names.join(', ');
    }
    if (value is String) {
      final text = value.trim();
      if (text.isEmpty || looksLikeObjectId(text)) return null;
      return _cut(text);
    }
    if (value is num || value is bool) return '$value';
    return null;
  }

  static List<String> labels(List<dynamic> values) => [
        for (final v in values)
          if (v is! List) ?label(v),
      ];

  static int? total(Map<String, dynamic>? pagination) {
    final value = pagination?['total'] ?? pagination?['totalItems'] ?? pagination?['totalDocs'];
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}');
  }

  static Object? _value(Object? value) {
    if (value == null) return null;
    if (value is num || value is bool) return value;
    if (value is String) {
      final text = value.trim();
      if (text.isEmpty || looksLikeObjectId(text)) return null;
      return _trimDate(text);
    }
    if (value is Map) return _label(Map<String, dynamic>.from(value));
    if (value is List) return value.length;
    return value.toString();
  }

  static String? _label(Map<String, dynamic> map) {
    for (final key in const [
      'name',
      'title',
      'site_name',
      'project_name',
      'vendor_name',
      'item_name',
      'full_name',
      'location_name',
      'category_name',
      'displayName',
      'companyName',
      'email',
      'code',
      'label',
    ]) {
      final value = map[key];
      if (value is String && value.trim().isNotEmpty) {
        return _cut(value.trim());
      }
    }
    return null;
  }

  static String _trimDate(String text) {
    final iso = RegExp(r'^(\d{4}-\d{2}-\d{2})T\d{2}:\d{2}');
    final match = iso.firstMatch(text);
    if (match != null) return match.group(1)!;
    return _cut(text);
  }

  static String _cut(String text) =>
      text.length <= _maxString ? text : '${text.substring(0, _maxString)}…';
}
