import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'android_browser.dart';
import 'authorization_request.dart';
import 'authorization_resume_response.dart';
import 'authorization_response.dart';
import 'authorization_token_request.dart';
import 'authorization_token_response.dart';
import 'end_session_request.dart';
import 'end_session_response.dart';
import 'method_channel_flutter_appauth.dart';
import 'token_request.dart';
import 'token_response.dart';

/// The platform interface that all implementations of flutter_appauth must
/// implement.
abstract class FlutterAppAuthPlatform extends PlatformInterface {
  FlutterAppAuthPlatform() : super(token: _token);

  /// The default instance of [FlutterAppAuthPlatform] to use.
  ///
  /// Defaults to [MethodChannelFlutterAppAuth].
  static FlutterAppAuthPlatform get instance => _instance;

  static FlutterAppAuthPlatform _instance = MethodChannelFlutterAppAuth();

  static final Object _token = Object();

  /// Platform-specific plugins should set this with their own platform-specific
  /// class that extends [FlutterAppAuthPlatform] when they register themselves.
  static set instance(FlutterAppAuthPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  /// Convenience method for authorizing and then exchanges the authorization
  /// grant code.
  Future<AuthorizationTokenResponse> authorizeAndExchangeCode(
      AuthorizationTokenRequest request) {
    throw UnimplementedError(
        'authorizeAndExchangeCode() has not been implemented');
  }

  /// Sends an authorization request.
  ///
  /// This is done by sending a request to the authorization server's
  /// [authorization endpoint](https://datatracker.ietf.org/doc/html/rfc6749#section-3.1).
  Future<AuthorizationResponse> authorize(AuthorizationRequest request) {
    throw UnimplementedError('authorize() has not been implemented');
  }

  /// For exchanging tokens.
  ///
  /// This is done by sending a request to the authorization server's
  /// [token endpoint](https://datatracker.ietf.org/doc/html/rfc6749#section-3.2).
  Future<TokenResponse> token(TokenRequest request) {
    throw UnimplementedError('token() has not been implemented');
  }

  /// Performs an end session/logout request.
  ///
  /// This is done by sending a request to the authorization server's
  /// end session endpoint per the [RP-initiated logout spec](https://openid.net/specs/openid-connect-rpinitiated-1_0.html).
  Future<EndSessionResponse> endSession(EndSessionRequest request) {
    throw UnimplementedError('endSession() has not been implemented');
  }

  /// On Android, attempts to resume an authorization result that the native
  /// platform received while no Dart call is awaiting it. This can happen
  /// when the host Activity is recreated (e.g. by the OS reclaiming memory)
  /// while the authorization browser is in the foreground.
  /// Call this after the app has reinitialized to
  /// retrieve that result. Returns null if there is nothing pending.
  ///
  /// If the pending flow was started with [authorizeAndExchangeCode], the
  /// code exchange is performed as part of this call. In that case pass the
  /// same [clientSecret] and [allowInsecureConnections] values that were used
  /// for the original request, as the native side no longer has them after
  /// the Activity was recreated.
  ///
  /// On the web, where the authorization flow is a full-page redirect that
  /// reloads the app, this is how the result is retrieved after the
  /// authorization server has redirected back. [allowInsecureConnections] has
  /// no effect there.
  ///
  /// Always returns null on other platforms.
  Future<AuthorizationResumeResponse?> resumePendingAuthorization({
    String? clientSecret,
    bool allowInsecureConnections = false,
  }) {
    throw UnimplementedError(
        'resumePendingAuthorization() has not been implemented');
  }

  /// Lists the browsers installed on an Android device that AppAuth could use.
  ///
  /// This is a development aid for finding the signature hashes of a browser
  /// to pin with [AndroidBrowser.custom]. See [InstalledAndroidBrowser].
  Future<List<InstalledAndroidBrowser>> getInstalledAndroidBrowsers() {
    throw UnimplementedError(
        'getInstalledAndroidBrowsers() has not been implemented');
  }
}
