import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/data/api_client.dart';

void main() {
  test('raw ApiException never reaches the user', () {
    final msg = friendlyAuthError(
      const ApiException(statusCode: 400, message: 'invalid_request'),
    );
    expect(msg, isNot(contains('ApiException')));
    expect(msg, isNot(contains('invalid_request')));
    expect(msg, contains('không đúng'));
  });

  test('rate limit and server errors are plain language', () {
    expect(
      friendlyAuthError(const ApiException(statusCode: 429, message: 'x')),
      contains('chờ'),
    );
    expect(
      friendlyAuthError(const ApiException(statusCode: 503, message: 'x')),
      contains('Máy chủ'),
    );
  });
}
