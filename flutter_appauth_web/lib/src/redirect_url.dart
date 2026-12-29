// Pure helpers for the authorization response carried in the redirect URL,
// kept separate from the platform implementation so they are unit-testable
// without a browser.

// `code`/`error` identify a response to complete; the wider set is stripped
// from the address bar once a response is consumed. `state`, `iss` and
// `session_state` are correlation metadata that may legitimately sit on an app
// URL, so they never identify a response on their own.
const Set<String> _indicators = <String>{'code', 'error'};
const Set<String> _parameters = <String>{
  'code',
  'state',
  'session_state',
  'iss',
  'error',
  'error_description',
  'error_uri',
};

/// Whether a response sent with [responseMode] ends up in the redirect URL,
/// the only place it can be read from. `null` is the server's default.
bool isSupportedResponseMode(String? responseMode) {
  return responseMode == null ||
      responseMode == 'query' ||
      responseMode == 'fragment';
}

/// Whether [uri] carries an authorization response (a `code` or `error`) in its
/// query string or fragment.
bool hasAuthorizationResponse(Uri uri) {
  return uri.queryParameters.keys.any(_indicators.contains) ||
      (uri.fragment.isNotEmpty &&
          Uri.splitQueryString(uri.fragment).keys.any(_indicators.contains));
}

/// The `state` of the authorization response in [uri], taken from the same leg
/// (query first, then fragment) the response is read from. `null` when there is
/// no response, or one without a state.
String? authorizationResponseState(Uri uri) {
  if (uri.queryParameters.keys.any(_indicators.contains)) {
    return uri.queryParameters['state'];
  }
  if (uri.fragment.isEmpty) {
    return null;
  }
  final Map<String, String> fragment = Uri.splitQueryString(uri.fragment);
  return fragment.keys.any(_indicators.contains) ? fragment['state'] : null;
}

/// [uri] reduced to a root-relative URL with the authorization response
/// parameters removed and any application-owned parameters preserved.
///
/// Only the leg that carries the response (query first, then fragment) is
/// touched, so a hash route or an app's own `state` in the other leg survives.
///
/// Built by hand because `Uri.replace` treats a null query/fragment as "keep",
/// not "drop"; `queryParametersAll` preserves repeated app-owned keys.
String redirectUrlWithoutResponse(Uri uri) {
  final bool inQuery = uri.queryParameters.keys.any(_indicators.contains);
  final bool inFragment =
      !inQuery &&
      uri.fragment.isNotEmpty &&
      Uri.splitQueryString(uri.fragment).keys.any(_indicators.contains);
  final String query = inQuery
      ? _encodeQuery(
          Map<String, List<String>>.of(uri.queryParametersAll)
            ..removeWhere((String key, _) => _parameters.contains(key)),
        )
      : uri.query;
  final String fragment = inFragment
      ? _strippedFragment(uri.fragment)
      : uri.fragment;
  final StringBuffer buffer = StringBuffer(uri.path.isEmpty ? '/' : uri.path);
  if (query.isNotEmpty) {
    buffer.write('?$query');
  }
  if (fragment.isNotEmpty) {
    buffer.write('#$fragment');
  }
  return buffer.toString();
}

String _strippedFragment(String fragment) {
  final Map<String, String> parsed = Uri.splitQueryString(fragment);
  parsed.removeWhere((String key, _) => _parameters.contains(key));
  return _encodeQuery(<String, List<String>>{
    for (final MapEntry<String, String> e in parsed.entries)
      e.key: <String>[e.value],
  });
}

String _encodeQuery(Map<String, List<String>> parameters) {
  final List<String> pairs = <String>[];
  parameters.forEach((String key, List<String> values) {
    for (final String value in values) {
      pairs.add(
        '${Uri.encodeQueryComponent(key)}=${Uri.encodeQueryComponent(value)}',
      );
    }
  });
  return pairs.join('&');
}
