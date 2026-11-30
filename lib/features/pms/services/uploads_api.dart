import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

import '../../../core/network/api_client.dart';
import '../../../core/network/api_helpers.dart';

class UploadsApi {
  UploadsApi(this._client);

  final ApiClient _client;

  Future<List<Map<String, dynamic>>> purposes() async {
    final res = await _client.get<Map<String, dynamic>>('/uploads/purposes');
    final data = unwrapDataMap(res.data);
    final list = data['purposes'] ?? data['items'];
    if (list is List) return asMapList(list);
    return asMapList(unwrapDataList(res.data));
  }

  Future<Map<String, dynamic>> presign(Map<String, dynamic> data) async {
    final res = await _client.post<Map<String, dynamic>>('/uploads/presign', data: data);
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> confirm(Map<String, dynamic> data) async {
    final res = await _client.post<Map<String, dynamic>>('/uploads/confirm', data: data);
    return unwrapDataMap(res.data);
  }

  /// Presign → PUT bytes to storage → confirm. Same flow as web `uploadFileDirect`.
  Future<Map<String, dynamic>> uploadBytes({
    required String purpose,
    required String fileName,
    required Uint8List bytes,
    String? contentType,
    Map<String, dynamic>? links,
  }) async {
    final type = (contentType == null || contentType.isEmpty)
        ? _guessContentType(fileName)
        : contentType;
    final pre = await presign({
      'purpose': purpose,
      'file_name': fileName,
      'content_type': type,
      'size': bytes.length,
      'links': ?links,
    });
    final upload = pre['upload'];
    final url = upload is Map ? upload['url']?.toString() : null;
    final uploadId = pre['upload_id']?.toString();
    if (url == null || url.isEmpty || uploadId == null || uploadId.isEmpty) {
      throw StateError('Presign response missing upload URL');
    }
    final headers = <String, dynamic>{};
    if (upload is Map && upload['headers'] is Map) {
      (upload['headers'] as Map).forEach((k, v) {
        if (v != null) headers[k.toString()] = v.toString();
      });
    }
    if (!headers.keys.any((k) => k.toLowerCase() == 'content-type')) {
      headers['Content-Type'] = type;
    }

    final put = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(seconds: 60),
        sendTimeout: const Duration(seconds: 120),
      ),
    );
    await put.put<void>(
      url,
      data: bytes,
      options: Options(
        headers: headers,
        contentType: type,
        responseType: ResponseType.bytes,
      ),
    );

    return confirm({'upload_id': uploadId});
  }

  static String _guessContentType(String fileName) {
    switch (p.extension(fileName).toLowerCase()) {
      case '.pdf':
        return 'application/pdf';
      case '.png':
        return 'image/png';
      case '.jpg':
      case '.jpeg':
        return 'image/jpeg';
      case '.gif':
        return 'image/gif';
      case '.webp':
        return 'image/webp';
      case '.heic':
        return 'image/heic';
      case '.dwg':
        return 'image/vnd.dwg';
      case '.dxf':
        return 'image/vnd.dxf';
      case '.csv':
        return 'text/csv';
      case '.doc':
        return 'application/msword';
      case '.docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case '.xls':
        return 'application/vnd.ms-excel';
      case '.xlsx':
        return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      default:
        return 'application/octet-stream';
    }
  }
}
