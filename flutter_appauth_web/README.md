# flutter_appauth_web

The web implementation of [`flutter_appauth`](https://pub.dev/packages/flutter_appauth).

This package wraps the official [AppAuth-JS](https://github.com/openid/AppAuth-JS)
(`@openid/appauth`) SDK to perform the OAuth 2.0 authorization code flow with
PKCE on the web.

## Usage

This package is
[endorsed](https://docs.flutter.dev/packages-and-plugins/developing-packages#endorsed-federated-plugin),
which means you can use `flutter_appauth` as normal, this package is pulled in
automatically when you build for the web. You should not need to depend on it
directly.

The bundled AppAuth-JS build is shipped with the package and loaded at runtime,
so **no changes to your `web/index.html` are required**.

## How it works

The web flow uses a full-page redirect (popups are not supported):

1. Calling `authorize` or `authorizeAndExchangeCode` starts a new authorization
   request and navigates the browser to the authorization server. The returned
   future does not complete because the page is unloading. It only completes
   with an error: when the redirect could not be started, or with a
   `FlutterAppAuthUserCancelledException` when the user navigates back from the
   authorization server and the browser restores the page, or when another
   authorization is started before the page has unloaded.
2. After the user authenticates, the authorization server redirects back to your
   `redirectUrl` with a `code` (or an `error`) in the URL.
3. Calling `resumePendingAuthorization` (for example on startup) completes the
   pending request. For a flow started with `authorize` it returns the
   authorization code, for one started with `authorizeAndExchangeCode` it also
   exchanges the code and returns the tokens. An error from the authorization
   server, `access_denied` included, is thrown as a
   `FlutterAppAuthPlatformException`, as on the other platforms. It returns
   `null` when there is nothing to complete, so it can be called
   unconditionally.

A minimal example for handling the redirect on startup:

```dart
@override
void initState() {
  super.initState();
  _resumePendingAuthorization();
}

Future<void> _resumePendingAuthorization() async {
  final AuthorizationResumeResponse? result =
      await _appAuth.resumePendingAuthorization();
  switch (result) {
    case null:
      // nothing was pending
      break;
    case AuthorizationResumeResponseAuthorize(:final response):
      // ... use response.authorizationCode with token()
      break;
    case AuthorizationResumeResponseToken(:final response):
      // ... use the tokens
      break;
  }
}
```

This is the same call that picks up a result after Activity recreation on
Android, so one code path covers both platforms.

If the original request used a `clientSecret`, pass the same value to
`resumePendingAuthorization`. It is not stored across the redirect.

### Things to be aware of

* PKCE needs the Web Crypto API, which browsers only provide in a secure
  context (HTTPS or `localhost`). On other origins `authorize` and
  `authorizeAndExchangeCode` throw rather than continue without PKCE.
* The pending request is kept in session storage, so the redirect has to come
  back to the tab that started it. Each tab can have one sign in under way.
* Discovery and token requests are made by the browser, so the authorization
  server must allow them with CORS.
* A `clientSecret` is sent in the request body (`client_secret_post`), not with
  HTTP Basic as on Android and iOS, because an `Authorization` header would
  need a CORS preflight. The server has to accept that method for the client.
* AppAuth-JS does not validate ID tokens. A `nonce` you pass is sent and
  returned to you, but unlike on Android and iOS none is generated and the ID
  token is not checked against it.
* `responseMode` can only be `query` or `fragment`, because the response is read
  from the URL.
* `authorizationAdditionalParameters` and `tokenAdditionalParameters` are not
  populated.
* `endSession` navigates to the end session endpoint and returns right away,
  without waiting for the authorization server.

### Redirect URL

On the web the `redirectUrl` must be a URL served by your app (for example
`http://localhost:8080/` during development, or your deployed origin), and it
must be registered with your identity provider as an allowed redirect URI.

## Configuration

You can configure endpoints in the same way as on the other platforms:

* `issuer`: endpoints are discovered from
  `<issuer>/.well-known/openid-configuration`.
* `discoveryUrl`: the discovery document URL directly.
* `serviceConfiguration`: explicit `authorizationEndpoint`, `tokenEndpoint` and
  optional `endSessionEndpoint`.

## Rebuilding the AppAuth-JS bundle

The vendored `assets/appauth.bundle.js` is built from `js/`. To regenerate it
(e.g. when bumping the pinned `@openid/appauth` version in `js/package.json`):

```sh
cd js
./build.sh
```

The output is committed to the repository so that consumers never need a
JavaScript toolchain.
