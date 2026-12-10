import 'android_browser.dart';
import 'authorization_parameters.dart';
import 'authorization_request.dart';
import 'authorization_response.dart';
import 'authorization_service_configuration.dart';
import 'authorization_token_request.dart';
import 'authorization_token_response.dart';
import 'common_request_details.dart';
import 'end_session_request.dart';
import 'grant_type.dart';
import 'token_request.dart';

Map<String, Object?> _convertCommonRequestDetailsToMap(
  CommonRequestDetails commonRequestDetails,
) {
  return <String, Object?>{
    'clientId': commonRequestDetails.clientId,
    'issuer': commonRequestDetails.issuer,
    'nonce': commonRequestDetails.nonce,
    'discoveryUrl': commonRequestDetails.discoveryUrl,
    'redirectUrl': commonRequestDetails.redirectUrl,
    'scopes': commonRequestDetails.scopes,
    'serviceConfiguration': commonRequestDetails.serviceConfiguration?.toMap(),
    'additionalParameters': commonRequestDetails.additionalParameters,
    'allowInsecureConnections': commonRequestDetails.allowInsecureConnections,
  };
}

extension EndSessionRequestMapper on EndSessionRequest {
  Map<String, Object?> toMap() {
    return <String, Object?>{
      'idTokenHint': idTokenHint,
      'postLogoutRedirectUrl': postLogoutRedirectUrl,
      'state': state,
      'allowInsecureConnections': allowInsecureConnections,
      'additionalParameters': additionalParameters,
      'issuer': issuer,
      'discoveryUrl': discoveryUrl,
      'serviceConfiguration': serviceConfiguration?.toMap(),
      'externalUserAgent': externalUserAgent?.index,
      'safariViewControllerPresentationStyle':
          safariViewControllerPresentationStyle.index,
      'androidAllowedBrowsers': androidAllowedBrowsers
          ?.map((AndroidBrowser browser) => browser.toMap())
          .toList(),
    };
  }
}

extension AuthorizationRequestParameters on AuthorizationRequest {
  Map<String, Object?> toMap() {
    return _convertAuthorizationParametersToMap(this)
      ..addAll(_convertCommonRequestDetailsToMap(this));
  }
}

extension AuthorizationServiceConfigurationMapper
    on AuthorizationServiceConfiguration {
  Map<String, Object?> toMap() {
    return <String, Object?>{
      'tokenEndpoint': tokenEndpoint,
      'authorizationEndpoint': authorizationEndpoint,
      'endSessionEndpoint': endSessionEndpoint,
    };
  }
}

extension TokenRequestMapper on TokenRequest {
  Map<String, Object?> toMap() {
    return _convertTokenRequestToMap(this);
  }
}

extension AuthorizationTokenRequestMapper on AuthorizationTokenRequest {
  Map<String, Object?> toMap() {
    return _convertTokenRequestToMap(this)
      ..addAll(_convertAuthorizationParametersToMap(this));
  }
}

Map<String, Object?> _convertTokenRequestToMap(TokenRequest tokenRequest) {
  return <String, Object?>{
    'clientSecret': tokenRequest.clientSecret,
    'refreshToken': tokenRequest.refreshToken,
    'authorizationCode': tokenRequest.authorizationCode,
    'grantType': _inferGrantType(tokenRequest),
    'codeVerifier': tokenRequest.codeVerifier,
  }..addAll(_convertCommonRequestDetailsToMap(tokenRequest));
}

String? _inferGrantType(TokenRequest tokenRequest) {
  if (tokenRequest.grantType != null) {
    return tokenRequest.grantType;
  }
  if (tokenRequest.refreshToken != null) {
    return GrantType.refreshToken;
  }
  if (tokenRequest.authorizationCode != null) {
    return GrantType.authorizationCode;
  }

  throw ArgumentError.value(
    null,
    'grantType',
    'Grant type not specified and cannot be inferred',
  );
}

Map<String, Object?> _convertAuthorizationParametersToMap(
  AuthorizationParameters authorizationParameters,
) {
  return <String, Object?>{
    'loginHint': authorizationParameters.loginHint,
    'promptValues': authorizationParameters.promptValues,
    'externalUserAgent': authorizationParameters.externalUserAgent?.index,
    'safariViewControllerPresentationStyle':
        authorizationParameters.safariViewControllerPresentationStyle?.index,
    'responseMode': authorizationParameters.responseMode,
    'androidAllowedBrowsers': authorizationParameters.androidAllowedBrowsers
        ?.map((AndroidBrowser browser) => browser.toMap())
        .toList(),
  };
}

/// Builds an [AuthorizationResponse] from the raw method channel result of an
/// `authorize` call.
AuthorizationResponse authorizationResponseFromResultMap(
  Map<dynamic, dynamic> result,
) {
  return AuthorizationResponse(
    authorizationCode: result['authorizationCode'],
    codeVerifier: result['codeVerifier'],
    nonce: result['nonce'],
    authorizationAdditionalParameters:
        result['authorizationAdditionalParameters']?.cast<String, dynamic>(),
  );
}

/// Builds an [AuthorizationTokenResponse] from the raw method channel result
/// of an `authorizeAndExchangeCode` call.
AuthorizationTokenResponse authorizationTokenResponseFromResultMap(
  Map<dynamic, dynamic> result,
) {
  return AuthorizationTokenResponse(
    result['accessToken'],
    result['refreshToken'],
    result['accessTokenExpirationTime'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(
            result['accessTokenExpirationTime'].toInt(),
          ),
    result['idToken'],
    result['tokenType'],
    result['scopes']?.cast<String>(),
    result['authorizationAdditionalParameters']?.cast<String, dynamic>(),
    result['tokenAdditionalParameters']?.cast<String, dynamic>(),
  );
}
