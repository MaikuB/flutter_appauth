import 'dart:convert';

/// What has to survive the full-page redirect for
/// `resumePendingAuthorization()` to finish a flow: which method started it,
/// and the endpoints for the code exchange. AppAuth-JS keeps the request itself
/// (including the PKCE verifier).
///
/// The client secret is deliberately left out, it is passed to
/// `resumePendingAuthorization()` instead.
class PendingAuthorization {
  const PendingAuthorization({
    required this.state,
    required this.exchangeCode,
    required this.authorizationEndpoint,
    required this.tokenEndpoint,
  });

  /// The `state` of the authorization request this belongs to.
  final String state;

  /// Whether the flow was started with `authorizeAndExchangeCode()` rather
  /// than `authorize()`.
  final bool exchangeCode;

  final String authorizationEndpoint;
  final String tokenEndpoint;

  String encode() => jsonEncode(<String, Object?>{
    'state': state,
    'exchangeCode': exchangeCode,
    'authorizationEndpoint': authorizationEndpoint,
    'tokenEndpoint': tokenEndpoint,
  });

  /// Returns `null` when [source] is not something [encode] produced.
  static PendingAuthorization? tryDecode(String? source) {
    if (source == null) {
      return null;
    }
    try {
      final Object? json = jsonDecode(source);
      if (json is! Map<String, dynamic>) {
        return null;
      }
      return PendingAuthorization(
        state: json['state'] as String,
        exchangeCode: json['exchangeCode'] as bool,
        authorizationEndpoint: json['authorizationEndpoint'] as String,
        tokenEndpoint: json['tokenEndpoint'] as String,
      );
    } on Object {
      return null;
    }
  }
}
