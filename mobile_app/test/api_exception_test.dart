import 'package:attend_alert/core/exceptions/api_exception.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('HTTP 400 exposes field validation errors', () {
    final requestOptions = RequestOptions(path: '/health/');
    final error = DioException(
      requestOptions: requestOptions,
      response: Response(
        requestOptions: requestOptions,
        statusCode: 400,
        data: {
          'email': ['This field is required.'],
        },
      ),
    );

    expect(
      ApiException.fromDio(error).message,
      'email: This field is required.',
    );
  });

  test('HTTP 500 uses a server error, not a connection error', () {
    final requestOptions = RequestOptions(path: '/health/');
    final error = DioException(
      requestOptions: requestOptions,
      response: Response(
        requestOptions: requestOptions,
        statusCode: 500,
        data: {'detail': 'Internal server error'},
      ),
    );

    expect(
      ApiException.fromDio(error).message,
      'AttendAlert encountered a server error. Please try again later.',
    );
    expect(
      ApiException.fromDio(error).message,
      isNot(
        'Unable to reach AttendAlert. Check your connection and try again.',
      ),
    );
  });

  test('HTTP 401 preserves the API detail without implying a user session', () {
    final requestOptions = RequestOptions(path: '/health/');
    final error = DioException(
      requestOptions: requestOptions,
      response: Response(
        requestOptions: requestOptions,
        statusCode: 401,
        data: {'detail': 'Authentication required.'},
      ),
    );

    expect(ApiException.fromDio(error).message, 'Authentication required.');
  });
}
