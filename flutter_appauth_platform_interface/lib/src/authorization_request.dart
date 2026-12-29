import 'android_browser.dart';
import 'authorization_parameters.dart';
import 'authorization_service_configuration.dart';
import 'common_request_details.dart';
import 'external_user_agent.dart';
import 'safari_view_controller_presentation_style.dart';

/// The details of an authorization request to get an authorization code.
class AuthorizationRequest extends CommonRequestDetails
    with AuthorizationParameters {
  AuthorizationRequest(
    String clientId,
    String redirectUrl, {
    String? issuer,
    String? discoveryUrl,
    AuthorizationServiceConfiguration? serviceConfiguration,
    String? loginHint,
    List<String>? scopes,
    Map<String, String>? additionalParameters,
    List<String>? promptValues,
    bool allowInsecureConnections = false,
    ExternalUserAgent externalUserAgent =
        ExternalUserAgent.asWebAuthenticationSession,
    SafariViewControllerPresentationStyle
        safariViewControllerPresentationStyle =
        SafariViewControllerPresentationStyle.formSheet,
    String? nonce,
    String? responseMode,
    List<AndroidBrowser>? androidAllowedBrowsers,
  }) {
    this.clientId = clientId;
    this.redirectUrl = redirectUrl;
    this.scopes = scopes;
    this.serviceConfiguration = serviceConfiguration;
    this.additionalParameters = additionalParameters;
    this.issuer = issuer;
    this.discoveryUrl = discoveryUrl;
    this.loginHint = loginHint;
    this.promptValues = promptValues;
    this.allowInsecureConnections = allowInsecureConnections;
    this.externalUserAgent = externalUserAgent;
    this.safariViewControllerPresentationStyle =
        safariViewControllerPresentationStyle;
    this.nonce = nonce;
    this.responseMode = responseMode;
    this.androidAllowedBrowsers = androidAllowedBrowsers;
    assertConfigurationInfo();
  }
}
