import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openvault_app/core/data/api_client.dart';

void main() {
  test('refresh awaits token persistence before returning', () async {
    var persisted = false;
    final client = OpenVaultApiClient(
      baseUrl: 'https://example.invalid',
      httpClient: MockClient(
        (_) async => http.Response(
          jsonEncode({'access_token': 'a2', 'refresh_token': 'r2'}),
          200,
        ),
      ),
    );
    client.setRefreshToken('r1');
    client.onTokensRotated = () async {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      persisted = client.refreshToken == 'r2';
    };
    expect(await client.refreshSession(), isTrue);
    expect(persisted, isTrue);
  });

  test('rejected refresh reports dead session, 5xx does not', () async {
    for (final (status, rejected) in [(401, true), (400, true), (503, false)]) {
      var calls = 0;
      final client = OpenVaultApiClient(
        baseUrl: 'https://example.invalid',
        httpClient: MockClient(
          (_) async => http.Response('{"error":"invalid_grant"}', status),
        ),
      );
      client.setRefreshToken('r1');
      client.onSessionRejected = () => calls++;
      expect(await client.refreshSession(), isFalse);
      expect(calls, rejected ? 1 : 0, reason: 'status $status');
    }
  });
}
