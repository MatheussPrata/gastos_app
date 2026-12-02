import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/core/api/endpoints.dart';

void main() {
  test('baseUrl ja inclui /api e os endpoints sao relativos', () {
    expect(ApiEndpoints.baseUrl, endsWith('/api'));

    final endpoints = [
      ApiEndpoints.authLogin,
      ApiEndpoints.authRegister,
      ApiEndpoints.authRefresh,
      ApiEndpoints.authResetPassword,
      ApiEndpoints.sync,
      ApiEndpoints.syncDeletions,
      ApiEndpoints.syncStatus,
      ApiEndpoints.syncPartner,
      ApiEndpoints.connections,
      ApiEndpoints.health,
    ];

    for (final endpoint in endpoints) {
      expect(
        endpoint.startsWith('/api/'),
        isFalse,
        reason: '$endpoint duplicaria o prefixo /api do baseUrl',
      );
    }
  });
}
