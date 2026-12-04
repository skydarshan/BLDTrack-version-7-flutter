import 'dart:typed_data';

import 'uploads_api.dart';

class DirectUploadResult {
  const DirectUploadResult({required this.uploadId, this.record});

  final String uploadId;
  final Map<String, dynamic>? record;
}

/// presign → PUT → confirm (§5.1).
class DirectUploadService {
  DirectUploadService(this._api);

  final UploadsApi _api;

  Future<DirectUploadResult> uploadBytes({
    required String purpose,
    required Uint8List bytes,
    required String fileName,
    required String contentType,
    Map<String, dynamic>? links,
    Map<String, dynamic>? confirmLinks,
  }) async {
    final presign = await _api.presign({
      'purpose': purpose,
      'file_name': fileName,
      'content_type': contentType,
      'size': bytes.length,
      if (links != null && links.isNotEmpty) 'links': links,
    });

    final upload = presign['upload'];
    final uploadMap = upload is Map ? Map<String, dynamic>.from(upload) : presign;
    final url = uploadMap['url']?.toString() ?? presign['url']?.toString();
    final uploadId = presign['upload_id']?.toString() ??
        presign['uploadId']?.toString() ??
        uploadMap['upload_id']?.toString();
    if (url == null || url.isEmpty) {
      throw StateError('Presign did not return an upload URL.');
    }
    if (uploadId == null || uploadId.isEmpty) {
      throw StateError('Presign did not return upload_id.');
    }

    await _api.putPresigned(
      uploadUrl: url,
      bytes: bytes,
      contentType: contentType,
    );

    final confirmed = await _api.confirm({
      'upload_id': uploadId,
      if (confirmLinks != null && confirmLinks.isNotEmpty) 'links': confirmLinks,
    });

    return DirectUploadResult(
      uploadId: uploadId,
      record: confirmed,
    );
  }
}