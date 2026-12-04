import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../network/api_client.dart';
import '../network/api_helpers.dart';

class UploadsApi {
  UploadsApi(this._client);

  final ApiClient _client;

  Future<Map<String, dynamic>> presign(Map<String, dynamic> body) async {
    final res = await _client.post<Map<String, dynamic>>('/uploads/presign', data: body);
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> confirm(Map<String, dynamic> body) async {
    final res = await _client.post<Map<String, dynamic>>('/uploads/confirm', data: body);
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> metadata(String uploadId) async {
    final res = await _client.get<Map<String, dynamic>>('/uploads/$uploadId');
    return unwrapDataMap(res.data);
  }

  Future<Map<String, dynamic>> downloadUrl(
    String uploadId, {
    String disposition = 'inline',
  }) async {
    final res = await _client.get<Map<String, dynamic>>(
      '/uploads/$uploadId/download',
      queryParameters: {'disposition': disposition},
    );
    return unwrapDataMap(res.data);
  }

  /// PUT bytes to S3 presigned URL (no Authorization header).
  Future<void> putPresigned({
    required String uploadUrl,
    required Uint8List bytes,
    required String contentType,
  }) async {
    final bare = Dio(
      BaseOptions(
        connectTimeout: const Duration(minutes: 5),
        receiveTimeout: const Duration(minutes: 5),
        sendTimeout: const Duration(minutes: 5),
      ),
    );
    try {
      await bare.put<void>(
        uploadUrl,
        data: bytes,
        options: Options(
          headers: {
            'Content-Type': contentType,
          },
          responseType: ResponseType.plain,
        ),
      );
    } on DioException catch (e) {
      throw StateError(
        e.response?.statusMessage ?? e.message ?? 'Upload to storage failed',
      );
    }
  }
}