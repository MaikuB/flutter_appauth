import 'package:flutter_appauth_web/src/pending_authorization.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('round-trips through encode', () {
    final PendingAuthorization? decoded = PendingAuthorization.tryDecode(
      const PendingAuthorization(
        state: 'abc',
        exchangeCode: true,
        authorizationEndpoint: 'https://idp/authorize',
        tokenEndpoint: 'https://idp/token',
      ).encode(),
    );

    expect(decoded, isNotNull);
    expect(decoded!.state, 'abc');
    expect(decoded.exchangeCode, isTrue);
    expect(decoded.authorizationEndpoint, 'https://idp/authorize');
    expect(decoded.tokenEndpoint, 'https://idp/token');
  });

  test('returns null for anything it did not write', () {
    expect(PendingAuthorization.tryDecode(null), isNull);
    expect(PendingAuthorization.tryDecode(''), isNull);
    expect(PendingAuthorization.tryDecode('not json'), isNull);
    expect(PendingAuthorization.tryDecode('[]'), isNull);
    expect(PendingAuthorization.tryDecode('{"state":1}'), isNull);
    expect(PendingAuthorization.tryDecode('{"state":"abc"}'), isNull);
  });
}
