import 'dart:async';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter_appauth_platform_interface/flutter_appauth_platform_interface.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:web/web.dart' as web;

import 'src/appauth_interop.dart' as js;
import 'src/pending_authorization.dart';
import 'src/redirect_url.dart';

/// Web implementation of [FlutterAppAuthPlatform], wrapping the AppAuth-JS
/// (`@openid/appauth`) SDK that is bundled with this package.
///
/// The authorization code flow with PKCE uses a full-page redirect (popups are
/// not supported), so it spans two page loads: [authorize] and
/// [authorizeAndExchangeCode] navigate away, and their futures only complete
/// when the redirect could not be started or the user comes back without
/// signing in. Once the authorization server has redirected back, the result is
/// picked up with [resumePendingAuthorization], which applications should call
/// on startup.
class FlutterAppAuthWeb extends FlutterAppAuthPlatform {
  static void registerWith(Registrar registrar) {
    final FlutterAppAuthWeb instance = FlutterAppAuthWeb();
    FlutterAppAuthPlatform.instance = instance;
    // Load eagerly so the SDK can complete a redirect on the first frame. A
    // failure here is reported by the call that needs the SDK, which retries.
    instance._ensureSdkLoaded().ignore();
    web.window.addEventListener(
      'pageshow',
      (web.PageTransitionEvent event) {
        if (event.persisted) {
          _cancelRedirect('The user navigated back without signing in.');
        }
      }.toJS,
    );
  }

  // Resolved through the asset manager so a custom asset base is respected.
  static final String _bundleUrl = ui_web.assetManager.getAssetUrl(
    'packages/flutter_appauth_web/assets/appauth.bundle.js',
  );

  static const String _pendingKey = 'flutter_appauth_web_pending_authorization';

  static const String _authorizeErrorCode = 'authorize_failed';
  static const String _authorizeAndExchangeCodeErrorCode =
      'authorize_and_exchange_code_failed';
  static const String _tokenErrorCode = 'token_failed';

  static Future<void>? _loadingFuture;

  // Starting and resuming both read and write the pending record and the SDK's
  // request, so they take turns.
  static Future<void>? _queue;

  // The call that is waiting for the browser to navigate away, if any.
  static Completer<Never>? _redirect;
  static String? _redirectErrorCode;

  // A second start would replace the pending record while the SDK still
  // stores and redirects the first request.
  static bool _starting = false;

  @override
  Future<AuthorizationResponse> authorize(AuthorizationRequest request) async {
    // Awaited so the caller does not get a Future<Never>, whose catchError and
    // timeout cannot return a fallback response.
    return await _guardStart(_authorizeErrorCode, () async {
      return _redirectToAuthorizationServer(
        exchangeCode: false,
        configuration: await _resolveConfiguration(
          request.serviceConfiguration,
          request.issuer,
          request.discoveryUrl,
        ),
        clientId: request.clientId,
        redirectUrl: request.redirectUrl,
        scopes: request.scopes,
        nonce: request.nonce,
        loginHint: request.loginHint,
        promptValues: request.promptValues,
        responseMode: request.responseMode,
        additionalParameters: request.additionalParameters,
      );
    });
  }

  @override
  Future<AuthorizationTokenResponse> authorizeAndExchangeCode(
    AuthorizationTokenRequest request,
  ) async {
    return await _guardStart(_authorizeAndExchangeCodeErrorCode, () async {
      return _redirectToAuthorizationServer(
        exchangeCode: true,
        configuration: await _resolveConfiguration(
          request.serviceConfiguration,
          request.issuer,
          request.discoveryUrl,
        ),
        clientId: request.clientId,
        redirectUrl: request.redirectUrl,
        scopes: request.scopes,
        nonce: request.nonce,
        loginHint: request.loginHint,
        promptValues: request.promptValues,
        responseMode: request.responseMode,
        additionalParameters: request.additionalParameters,
      );
    });
  }

  // The check runs before the first await, so a second call is refused while
  // the first one is being stored. After that a new call takes over: the page
  // may never unload (the user pressed Stop, or the server sent no page), and
  // nothing tells us so.
  Future<Never> _guardStart(
    String errorCode,
    Future<void> Function() start,
  ) async {
    if (_starting) {
      throw _exception(errorCode, 'Another authorization is already started.');
    }
    _starting = true;
    _cancelRedirect('Another authorization was started.');
    try {
      await _serialized(start);
    } finally {
      _starting = false;
    }
    _redirectErrorCode = errorCode;
    return (_redirect = Completer<Never>()).future;
  }

  static Future<T> _serialized<T>(Future<T> Function() action) async {
    final Future<void>? previous = _queue;
    final Completer<void> done = Completer<void>();
    _queue = done.future;
    try {
      await previous;
      return await action();
    } finally {
      done.complete();
    }
  }

  /// Completes the flow that [authorize] or [authorizeAndExchangeCode] started
  /// in this tab before the redirect. Returns `null`, leaving the URL alone,
  /// when the current URL carries no authorization response or one that does
  /// not belong to that flow.
  ///
  /// [allowInsecureConnections] has no effect on the web.
  @override
  Future<AuthorizationResumeResponse?> resumePendingAuthorization({
    String? clientSecret,
    bool allowInsecureConnections = false,
  }) async {
    // Read now: a router may rewrite the URL while the SDK is loading. The
    // response can only be consumed once, so a second call made while one is
    // in flight finds the pending record gone.
    final Uri location = Uri.base;
    return _serialized(() => _resume(location, clientSecret));
  }

  @override
  Future<TokenResponse> token(TokenRequest request) async {
    final js.AuthorizationServiceConfiguration configuration =
        await _resolveConfiguration(
          request.serviceConfiguration,
          request.issuer,
          request.discoveryUrl,
        );
    final js.TokenResponse token = await _performTokenRequest(
      errorCode: _tokenErrorCode,
      configuration: configuration,
      clientId: request.clientId,
      redirectUrl: request.redirectUrl,
      clientSecret: request.clientSecret,
      grantType: _inferGrantType(request),
      authorizationCode: request.authorizationCode,
      codeVerifier: request.codeVerifier,
      refreshToken: request.refreshToken,
      scopes: request.scopes,
      additionalParameters: request.additionalParameters,
    );
    return TokenResponse(
      token.accessToken,
      token.refreshToken,
      _expiration(token),
      token.idToken,
      token.tokenType,
      _scopes(token),
      null,
    );
  }

  @override
  Future<EndSessionResponse> endSession(EndSessionRequest request) async {
    final js.AuthorizationServiceConfiguration configuration =
        await _resolveConfiguration(
          request.serviceConfiguration,
          request.issuer,
          request.discoveryUrl,
        );
    final String? endSessionEndpoint = configuration.endSessionEndpoint;
    if (endSessionEndpoint == null) {
      throw _exception(
        'end_session_failed',
        'The configuration has no end session endpoint.',
      );
    }
    // AppAuth-JS has no RP-initiated logout primitive, so redirect manually.
    final Uri endpoint = Uri.parse(endSessionEndpoint);
    final Uri uri = endpoint.replace(
      queryParameters: <String, String>{
        ...endpoint.queryParameters,
        ...?request.additionalParameters,
        if (request.idTokenHint != null) 'id_token_hint': request.idTokenHint!,
        if (request.postLogoutRedirectUrl != null)
          'post_logout_redirect_uri': request.postLogoutRedirectUrl!,
        if (request.state != null) 'state': request.state!,
      },
    );
    web.window.location.assign(uri.toString());
    return EndSessionResponse(request.state);
  }

  Future<AuthorizationResumeResponse?> _resume(
    Uri location,
    String? clientSecret,
  ) async {
    final PendingAuthorization? pending = PendingAuthorization.tryDecode(
      web.window.sessionStorage.getItem(_pendingKey),
    );
    // A response with another state (or none) is not the answer to the pending
    // request. It may be the app's own `code` parameter, so leave it be.
    if (pending == null ||
        !hasAuthorizationResponse(location) ||
        authorizationResponseState(location) != pending.state) {
      return null;
    }
    final String errorCode = pending.exchangeCode
        ? _authorizeAndExchangeCodeErrorCode
        : _authorizeErrorCode;
    await _ensureSdkLoaded();

    final js.RedirectRequestHandler handler = js.createRedirectRequestHandler(
      location.toString(),
    );
    final js.AuthorizationNotifier notifier = js.AuthorizationNotifier();
    handler.setAuthorizationNotifier(notifier);

    js.AuthorizationRequest? request;
    js.AuthorizationResponse? response;
    js.OAuthError? error;
    notifier.setAuthorizationListener(
      (
            js.AuthorizationRequest completedRequest,
            js.AuthorizationResponse? completedResponse,
            js.OAuthError? completedError,
          ) {
            request = completedRequest;
            response = completedResponse;
            error = completedError;
          }
          .toJS,
    );

    // Completion reads the response from the URL; capture a storage failure so
    // it surfaces as the cause rather than as a generic "not handled".
    Object? completionError;
    try {
      await handler.completeAuthorizationRequestIfPossible().toDart;
    } catch (e) {
      completionError = e;
    }
    web.window.sessionStorage.removeItem(_pendingKey);
    // A router may have moved on to a route with its own `code` by now.
    if (authorizationResponseState(Uri.base) == pending.state) {
      _cleanUpRedirectUrl();
    }

    final js.AuthorizationRequest? completed = request;
    if (completed == null || completed.state != pending.state) {
      throw _exception(
        errorCode,
        completionError != null
            ? 'Failed to complete the authorization response: $completionError'
            : 'An authorization response was present but could not be '
                  'completed, the pending request is missing from storage.',
      );
    }
    if (error != null) {
      throw _oauthException(errorCode, error);
    }
    final String? code = response?.code;
    if (code == null) {
      throw _exception(
        errorCode,
        'The authorization response has no authorization code.',
      );
    }

    final String? codeVerifier = completed.internal?.getStringProperty(
      'code_verifier',
    );
    final String? nonce = completed.extras?.getStringProperty('nonce');
    if (!pending.exchangeCode) {
      return AuthorizationResumeResponse.authorize(
        AuthorizationResponse(
          authorizationCode: code,
          codeVerifier: codeVerifier,
          nonce: nonce,
        ),
      );
    }
    // Like the other platforms, the exchange carries nothing from the
    // authorization request besides what the grant itself requires.
    final js.TokenResponse token = await _performTokenRequest(
      errorCode: errorCode,
      configuration: js.createServiceConfiguration(
        authorizationEndpoint: pending.authorizationEndpoint,
        tokenEndpoint: pending.tokenEndpoint,
      ),
      clientId: completed.clientId,
      redirectUrl: completed.redirectUri,
      clientSecret: clientSecret,
      grantType: GrantType.authorizationCode,
      authorizationCode: code,
      codeVerifier: codeVerifier,
    );
    return AuthorizationResumeResponse.token(
      AuthorizationTokenResponse(
        token.accessToken,
        token.refreshToken,
        _expiration(token),
        token.idToken,
        token.tokenType,
        _scopes(token),
        null,
        null,
      ),
    );
  }

  /// Sends the browser to the authorization server. What is needed to finish
  /// the flow after the redirect back is stored first.
  ///
  /// Throws when the redirect cannot be started.
  Future<void> _redirectToAuthorizationServer({
    required bool exchangeCode,
    required js.AuthorizationServiceConfiguration configuration,
    required String clientId,
    required String redirectUrl,
    required List<String>? scopes,
    required String? nonce,
    required String? loginHint,
    required List<String>? promptValues,
    required String? responseMode,
    required Map<String, String>? additionalParameters,
  }) async {
    final String errorCode = exchangeCode
        ? _authorizeAndExchangeCodeErrorCode
        : _authorizeErrorCode;
    final Map<String, String> extras = <String, String>{
      ...?additionalParameters,
      if (nonce != null) 'nonce': nonce,
      if (loginHint != null) 'login_hint': loginHint,
      if (promptValues != null && promptValues.isNotEmpty)
        'prompt': promptValues.join(' '),
      if (responseMode != null) 'response_mode': responseMode,
    };
    if (!isSupportedResponseMode(extras['response_mode'])) {
      throw _exception(
        errorCode,
        'The response mode "${extras['response_mode']}" is not supported on '
        'the web, use "query" or "fragment".',
      );
    }
    final js.AuthorizationRequest request = js.AuthorizationRequest(
      js.AuthorizationRequestJson(
        response_type: 'code',
        client_id: clientId,
        redirect_uri: redirectUrl,
        // No scope is sent when none is given, as on the other platforms.
        scope: scopes == null || scopes.isEmpty ? null : scopes.join(' '),
        extras: js.jsObjectFrom(extras),
      ),
    );
    // Session storage, like the SDK's own request: per tab, so two tabs signing
    // in at once do not overwrite each other.
    web.window.sessionStorage.setItem(
      _pendingKey,
      PendingAuthorization(
        state: request.state,
        exchangeCode: exchangeCode,
        authorizationEndpoint: configuration.authorizationEndpoint!,
        tokenEndpoint: configuration.tokenEndpoint!,
      ).encode(),
    );
    final js.StartResult result = await js
        .startAuthorization(configuration, request)
        .toDart;
    if (!result.ok) {
      web.window.sessionStorage.removeItem(_pendingKey);
      throw _oauthException(errorCode, result.error);
    }
  }

  // Ends the call that waits for the browser to navigate away: the page was
  // restored from the back/forward cache, or a new authorization takes over.
  // The pending record is kept, after Back the user can go forward again and
  // still sign in.
  static void _cancelRedirect(String message) {
    final Completer<Never>? redirect = _redirect;
    _redirect = null;
    if (redirect == null) {
      return;
    }
    redirect.completeError(
      FlutterAppAuthUserCancelledException(
        code: _redirectErrorCode!,
        message: message,
        platformErrorDetails: FlutterAppAuthPlatformErrorDetails(
          error: 'user_cancelled',
          errorDescription: message,
        ),
      ),
    );
  }

  // AppAuth-JS only serializes client_id/redirect_uri/grant_type/code/
  // refresh_token; client_secret, scope and the PKCE verifier must travel
  // through extras to reach the token endpoint. The additional parameters come
  // first so they cannot replace any of those.
  Future<js.TokenResponse> _performTokenRequest({
    required String errorCode,
    required js.AuthorizationServiceConfiguration configuration,
    required String clientId,
    required String redirectUrl,
    required String grantType,
    String? clientSecret,
    String? authorizationCode,
    String? codeVerifier,
    String? refreshToken,
    List<String>? scopes,
    Map<String, String>? additionalParameters,
  }) async {
    final js.TokenRequest request = js.TokenRequest(
      js.TokenRequestJson(
        client_id: clientId,
        redirect_uri: redirectUrl,
        grant_type: grantType,
        code: authorizationCode,
        refresh_token: refreshToken,
        extras: js.jsObjectFrom(<String, String>{
          ...?additionalParameters,
          if (codeVerifier != null) 'code_verifier': codeVerifier,
          if (clientSecret != null) 'client_secret': clientSecret,
          if (scopes != null && scopes.isNotEmpty) 'scope': scopes.join(' '),
        }),
      ),
    );
    final js.TokenRequestResult result = await js
        .performTokenRequest(configuration, request)
        .toDart;
    if (!result.ok) {
      throw _oauthException(errorCode, result.error);
    }
    return result.response!;
  }

  Future<js.AuthorizationServiceConfiguration> _resolveConfiguration(
    AuthorizationServiceConfiguration? serviceConfiguration,
    String? issuer,
    String? discoveryUrl,
  ) async {
    await _ensureSdkLoaded();
    if (serviceConfiguration != null) {
      return js.createServiceConfiguration(
        authorizationEndpoint: serviceConfiguration.authorizationEndpoint,
        tokenEndpoint: serviceConfiguration.tokenEndpoint,
        endSessionEndpoint: serviceConfiguration.endSessionEndpoint,
      );
    }
    if (issuer == null && discoveryUrl == null) {
      throw _exception(
        'configuration_failed',
        'Either the issuer, discovery URL or service configuration must be '
            'provided.',
      );
    }
    final js.ConfigurationResult result = await js
        .fetchServiceConfiguration(issuer, discoveryUrl)
        .toDart;
    if (!result.ok) {
      throw _oauthException('discovery_failed', result.error);
    }
    final js.AuthorizationServiceConfiguration configuration =
        result.configuration!;
    if (configuration.authorizationEndpoint == null ||
        configuration.tokenEndpoint == null) {
      throw _exception(
        'discovery_failed',
        'The discovery document has no authorization or token endpoint.',
      );
    }
    return configuration;
  }

  Future<void> _ensureSdkLoaded() {
    // Clear the cache on failure so a transient first-load error can retry.
    return _loadingFuture ??= _injectBundle().onError((Object error, _) {
      _loadingFuture = null;
      throw error;
    });
  }

  Future<void> _injectBundle() async {
    if (js.isAppAuthLoaded) {
      return;
    }
    // A leftover script while the global is still absent is a finished, failed
    // load (a live one is serialized through `_loadingFuture`); its events will
    // never fire again, so replace it rather than awaiting it forever.
    web.document.querySelector('script[src="$_bundleUrl"]')?.remove();
    final web.HTMLScriptElement script = web.HTMLScriptElement()
      ..type = 'text/javascript'
      ..src = _bundleUrl
      ..async = true;
    web.document.head!.appendChild(script);
    await _awaitScriptLoad(script);
    if (!js.isAppAuthLoaded) {
      throw _exception(
        'sdk_load_failed',
        'The AppAuth-JS bundle loaded without exposing its global.',
      );
    }
  }

  Future<void> _awaitScriptLoad(web.HTMLScriptElement script) {
    final Completer<void> completer = Completer<void>();
    script
      ..addEventListener(
        'load',
        (web.Event _) {
          if (!completer.isCompleted) {
            completer.complete();
          }
        }.toJS,
      )
      ..addEventListener(
        'error',
        (web.Event _) {
          if (!completer.isCompleted) {
            completer.completeError(
              _exception('sdk_load_failed', 'Failed to load $_bundleUrl.'),
            );
          }
        }.toJS,
      );
    return completer.future;
  }

  // Flutter keeps its own entry in the history state, so it is passed through.
  void _cleanUpRedirectUrl() {
    web.window.history.replaceState(
      web.window.history.state,
      '',
      redirectUrlWithoutResponse(Uri.base),
    );
  }

  static DateTime? _expiration(js.TokenResponse response) {
    final num? expiresIn = response.expiresIn;
    return expiresIn == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(
            ((response.issuedAt + expiresIn) * 1000).round(),
          );
  }

  static List<String>? _scopes(js.TokenResponse response) {
    final String? scope = response.scope;
    return scope == null || scope.isEmpty ? null : scope.split(' ');
  }

  // Mirrors the inference in the platform interface's method-channel mapper,
  // including the failure when no grant type is given and none can be inferred.
  static String _inferGrantType(TokenRequest request) {
    if (request.grantType != null) {
      return request.grantType!;
    }
    if (request.refreshToken != null) {
      return GrantType.refreshToken;
    }
    if (request.authorizationCode != null) {
      return GrantType.authorizationCode;
    }
    throw ArgumentError.value(
      null,
      'grantType',
      'Grant type not specified and cannot be inferred',
    );
  }

  // Like the other platforms, an error from the server (`access_denied`
  // included) is not a cancellation; only closing the browser is.
  static FlutterAppAuthPlatformException _oauthException(
    String code,
    js.OAuthError? error,
  ) {
    return FlutterAppAuthPlatformException(
      code: code,
      message: error?.errorDescription ?? error?.error ?? code,
      platformErrorDetails: FlutterAppAuthPlatformErrorDetails(
        error: error?.error ?? code,
        errorDescription: error?.errorDescription,
        errorUri: error?.errorUri,
      ),
    );
  }

  static FlutterAppAuthPlatformException _exception(
    String code,
    String message,
  ) {
    return FlutterAppAuthPlatformException(
      code: code,
      message: message,
      platformErrorDetails: FlutterAppAuthPlatformErrorDetails(
        error: code,
        errorDescription: message,
      ),
    );
  }
}
