import 'package:avidus_product/core/network/api_exception.dart';
import 'package:avidus_product/core/network/unsupported_backend.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('humanizeApiMessage keeps backend user errors unchanged', () {
    const raw =
        'User with email "hiimanisharma@gmail.com" already exists in this organization';
    expect(humanizeApiMessage(raw), raw);
  });

  test('humanizeApiMessage maps Route not found to unsupported copy', () {
    expect(
      humanizeApiMessage(
        'Route PUT /api/v1/imperest-dmr-entries/abc not found',
        statusCode: 404,
      ),
      kUnsupportedBackendMessage,
    );
  });

  test('ApiException.fromDio rewrites missing-route 404', () {
    final err = DioException(
      requestOptions: RequestOptions(path: '/imperest-dmr-entries/x'),
      response: Response(
        requestOptions: RequestOptions(path: '/imperest-dmr-entries/x'),
        statusCode: 404,
        data: {
          'message': 'Route PUT /api/v1/imperest-dmr-entries/x not found',
        },
      ),
      type: DioExceptionType.badResponse,
    );
    final ex = ApiException.fromDio(err);
    expect(ex.message, kUnsupportedBackendMessage);
    expect(ex.statusCode, 404);
  });

  test('ensureBackendSupported throws ApiException', () {
    expect(
      () => ensureBackendSupported(false, actionLabel: 'Delete PO'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          contains(kUnsupportedBackendMessage),
        ),
      ),
    );
  });
}