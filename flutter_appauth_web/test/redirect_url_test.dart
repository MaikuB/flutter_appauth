import 'package:flutter_appauth_web/src/redirect_url.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('isSupportedResponseMode only accepts modes that use the URL', () {
    expect(isSupportedResponseMode(null), isTrue);
    expect(isSupportedResponseMode('query'), isTrue);
    expect(isSupportedResponseMode('fragment'), isTrue);
    expect(isSupportedResponseMode('form_post'), isFalse);
    expect(isSupportedResponseMode('jwt'), isFalse);
  });

  group('authorizationResponseState', () {
    test('reads the state of a query response', () {
      expect(
        authorizationResponseState(Uri.parse('https://app/?code=abc&state=s')),
        's',
      );
    });

    test('reads the state of a fragment response', () {
      expect(
        authorizationResponseState(Uri.parse('https://app/#error=e&state=s')),
        's',
      );
    });

    test('prefers the query, like the response parser', () {
      expect(
        authorizationResponseState(
          Uri.parse('https://app/?code=abc&state=q#code=def&state=f'),
        ),
        'q',
      );
    });

    test('is null without a response or without a state', () {
      expect(
        authorizationResponseState(Uri.parse('https://app/?state=s')),
        isNull,
      );
      expect(
        authorizationResponseState(Uri.parse('https://app/?code=abc')),
        isNull,
      );
      expect(authorizationResponseState(Uri.parse('https://app/')), isNull);
    });
  });

  group('hasAuthorizationResponse', () {
    test('detects code in the query', () {
      expect(
        hasAuthorizationResponse(Uri.parse('https://app/?code=abc')),
        isTrue,
      );
    });

    test('detects error in the query', () {
      expect(
        hasAuthorizationResponse(Uri.parse('https://app/?error=access_denied')),
        isTrue,
      );
    });

    test('detects a response in the fragment', () {
      expect(
        hasAuthorizationResponse(Uri.parse('https://app/#code=abc&state=s')),
        isTrue,
      );
    });

    test('ignores correlation metadata on its own', () {
      expect(
        hasAuthorizationResponse(Uri.parse('https://app/?state=s&iss=i')),
        isFalse,
      );
    });

    test('is false for a plain app URL', () {
      expect(
        hasAuthorizationResponse(Uri.parse('https://app/?tab=a')),
        isFalse,
      );
    });
  });

  group('redirectUrlWithoutResponse', () {
    test('strips all response parameters to the root path', () {
      expect(
        redirectUrlWithoutResponse(Uri.parse('https://app/?code=a&state=s')),
        '/',
      );
    });

    test('preserves application-owned parameters', () {
      expect(
        redirectUrlWithoutResponse(Uri.parse('https://app/page?code=a&foo=b')),
        '/page?foo=b',
      );
    });

    test('preserves repeated application-owned keys', () {
      expect(
        redirectUrlWithoutResponse(
          Uri.parse('https://app/?tab=a&tab=b&code=c&state=s'),
        ),
        '/?tab=a&tab=b',
      );
    });

    test('strips every standard response parameter', () {
      expect(
        redirectUrlWithoutResponse(
          Uri.parse('https://app/cb?code=c&state=s&session_state=x&iss=i'),
        ),
        '/cb',
      );
    });

    test('strips response parameters from the fragment', () {
      expect(
        redirectUrlWithoutResponse(Uri.parse('https://app/cb#code=a&state=s')),
        '/cb',
      );
    });

    test('leaves a non-response fragment untouched', () {
      expect(
        redirectUrlWithoutResponse(Uri.parse('https://app/cb#section')),
        '/cb#section',
      );
    });

    test('leaves the fragment alone when the query carries the response', () {
      expect(
        redirectUrlWithoutResponse(
          Uri.parse('https://app/?code=c&state=s#/route?state=mine'),
        ),
        '/#/route?state=mine',
      );
    });

    test('leaves the query alone when the fragment carries the response', () {
      expect(
        redirectUrlWithoutResponse(
          Uri.parse('https://app/cb?state=mine&x=%2F#code=c&state=s'),
        ),
        '/cb?state=mine&x=%2F',
      );
    });

    test('re-encodes preserved values', () {
      expect(
        redirectUrlWithoutResponse(
          Uri.parse('https://app/?next=%2Fhome&code=c'),
        ),
        '/?next=%2Fhome',
      );
    });
  });
}
