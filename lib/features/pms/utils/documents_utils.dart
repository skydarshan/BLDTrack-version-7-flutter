/// Document scopes, labels, and list queries — aligned with web `documents.js`.
class DocumentScope {
  const DocumentScope({required this.type, this.id});

  final String type;
  final String? id;

  bool get isOrganisation => type == 'organisation';
  bool get isSite => type == 'site' && (id ?? '').isNotEmpty;
  bool get isProject => type == 'project' && (id ?? '').isNotEmpty;
}

const documentKindLabels = {
  'document': 'Document',
  'drawing': 'Drawing',
};

const documentStatusLabels = {
  'draft': 'Draft',
  'for_review': 'For review',
  'approved': 'Approved',
  'issued_for_construction': 'Issued for construction',
};

DocumentScope parseDocumentScope(String? value) {
  final raw = value?.trim();
  if (raw == null || raw.isEmpty || raw == 'organisation') {
    return const DocumentScope(type: 'organisation');
  }
  final parts = raw.split(':');
  final type = parts.first;
  final id = parts.length > 1 ? parts[1] : null;
  if ((type == 'site' || type == 'project') && id != null && id.isNotEmpty) {
    return DocumentScope(type: type, id: id);
  }
  return const DocumentScope(type: 'organisation');
}

String documentScopeValue(DocumentScope scope) {
  if (scope.isSite && scope.id != null) return 'site:${scope.id}';
  if (scope.isProject && scope.id != null) return 'project:${scope.id}';
  return 'organisation';
}

Map<String, dynamic> documentFolderQuery(DocumentScope scope) {
  if (scope.isProject) return {'project': scope.id};
  if (scope.isSite) return {'site': scope.id, 'scope': 'site'};
  return {'scope': 'organisation'};
}

Map<String, dynamic> documentTemplateTarget(DocumentScope scope) {
  if (scope.isProject) return {'project': scope.id};
  if (scope.isSite) return {'site': scope.id};
  return {};
}

Map<String, dynamic> documentFolderPlacement(DocumentScope scope) {
  if (scope.isProject) return {'project': scope.id};
  if (scope.isSite) return {'site': scope.id, 'scope': 'site'};
  return {'scope': 'organisation'};
}

/// `folder` is id, `all`, or `none`.
Map<String, dynamic> documentListQuery(
  DocumentScope scope,
  String folder, {
  String q = '',
  String kind = '',
  String status = '',
  int page = 1,
  int limit = 20,
  bool expired = false,
  int? expiringWithinDays,
}) {
  final query = <String, dynamic>{'page': page, 'limit': limit};
  if (folder != 'all' && folder != 'none' && folder.isNotEmpty) {
    query['folder'] = folder;
    query['include_subfolders'] = 1;
  } else {
    query.addAll(documentFolderQuery(scope));
    if (folder == 'none') query['unfoldered'] = 1;
  }
  final trimmed = q.trim();
  if (trimmed.isNotEmpty) query['q'] = trimmed;
  if (kind.isNotEmpty) query['kind'] = kind;
  if (status.isNotEmpty) query['status'] = status;
  if (expired) {
    query['expired'] = 1;
  } else if (expiringWithinDays != null) {
    query['expiring_within'] = expiringWithinDays;
  }
  return query;
}

String formatDocumentBytes(num? bytes) {
  if (bytes == null || bytes <= 0) return '—';
  const units = ['B', 'KB', 'MB', 'GB'];
  var value = bytes.toDouble();
  var i = 0;
  while (value >= 1024 && i < units.length - 1) {
    value /= 1024;
    i++;
  }
  final decimals = i == 0 ? 0 : 1;
  return '${value.toStringAsFixed(decimals)} ${units[i]}';
}