// Source for the vendored ../assets/appauth.bundle.js (built by js/build.sh).
// esbuild bundles this as an IIFE; the global is assigned explicitly at the
// bottom rather than via --global-name, because a star re-export shadows local
// named exports. AppAuth-JS' Node-only deps (follow-redirects, form-data,
// opener) are unreferenced here and tree-shaken out of the browser build.
import * as appauth from '@openid/appauth';

// On by default, and it prints the PKCE verifier and the authorization code.
appauth.setFlag('IS_LOG', false);

// The stock RedirectRequestHandler reads the response from the URL fragment,
// but the code flow (response_mode=query) returns it in the query string.
// Return whichever leg actually carries a response, preferring the query.
class QueryFirstStringUtils extends appauth.BasicQueryStringUtils {
  parse(input, _useHash) {
    const fromQuery = this.parseQueryString(input.search);
    if (hasAuthorizationResponse(fromQuery)) {
      return fromQuery;
    }
    const fromFragment = this.parseQueryString(input.hash);
    return hasAuthorizationResponse(fromFragment) ? fromFragment : fromQuery;
  }

  // The SDK only calls decodeURIComponent, which leaves form-encoded `+` as is.
  parseQueryString(query) {
    return super.parseQueryString(query.replace(/\+/g, '%20'));
  }
}

// `state` is correlation data, not a response on its own.
function hasAuthorizationResponse(params) {
  return !!(params && (params.code || params.error));
}

// FetchRequestor rejects every non-2xx with just the status, discarding the
// body, but token errors (invalid_grant, ...) arrive as an HTTP 400 JSON body.
// Return that body so BaseTokenRequestHandler can build a structured TokenError.
class BodyPreservingRequestor extends appauth.FetchRequestor {
  async xhr(settings) {
    const isJson =
        settings.dataType && settings.dataType.toLowerCase() === 'json';
    const headers = Object.assign({}, settings.headers);
    if (isJson && !headers['Accept']) {
      headers['Accept'] = 'application/json, text/javascript, */*; q=0.01';
    }
    const response = await fetch(settings.url, {
      method: settings.method,
      body: settings.data,
      headers,
    });
    const contentType = response.headers.get('content-type');
    const wantsJson =
        isJson ||
        (contentType && contentType.indexOf('application/json') !== -1);
    const text = await response.text();
    let parsed = null;
    if (wantsJson && text) {
      try {
        parsed = JSON.parse(text);
      } catch (_) {
        parsed = null;
      }
    }
    if (response.status >= 200 && response.status < 300) {
      // The handler treats anything without an `error` as a token response, so
      // a body that is not a JSON object (an HTML page, say) must fail here.
      if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
        throw new appauth.AppAuthError(
          'invalid_response',
          'The token endpoint did not return a JSON object.',
        );
      }
      return parsed;
    }
    // Only surface a non-2xx body that is an OAuth error; otherwise a non-error
    // body (e.g. a 500 without `error`) would masquerade as a success.
    if (parsed && typeof parsed === 'object' && parsed.error) {
      return parsed;
    }
    throw new appauth.AppAuthError(
      response.status.toString(),
      text || response.statusText,
    );
  }
}

// Flattens a rejection for the Dart boundary. An AppAuthError either carries a
// Token/Authorization error in `extras`, or a code in `message` with the
// description as a string `extras` (ours, and the SDK's HTTP status errors).
function normalizeError(e, fallbackCode) {
  const extras = e && e.extras;
  if (extras && typeof extras === 'object' && extras.error) {
    return {
      error: extras.error,
      errorDescription: extras.errorDescription,
      errorUri: extras.errorUri,
    };
  }
  if (typeof extras === 'string') {
    return { error: e.message || fallbackCode, errorDescription: extras };
  }
  return {
    error: fallbackCode || 'unknown_error',
    errorDescription: String((e && e.message) || e || ''),
  };
}

// The stock performAuthorizationRequest returns nothing and navigates from a
// promise nobody can observe, so a storage failure or an invalid endpoint is
// lost. This does the same work but returns the promise. The storage keys are
// the ones completeAuthorizationRequest in the pinned SDK version reads.
class AwaitableRedirectRequestHandler extends appauth.RedirectRequestHandler {
  async performAuthorizationRequest(configuration, request) {
    const handle = this.crypto.generateRandom(10);
    // toJson() sets up PKCE, but carries on without it when Web Crypto is
    // missing (a non-secure origin). Refuse rather than downgrade silently.
    const json = await request.toJson();
    if (!json.internal || !json.internal.code_verifier) {
      throw new appauth.AppAuthError(
        'pkce_unavailable',
        'PKCE could not be set up. It needs a secure context (HTTPS or ' +
            'localhost).',
      );
    }
    await Promise.all([
      this.storageBackend.setItem(
        'appauth_current_authorization_request', handle),
      this.storageBackend.setItem(
        `${handle}_appauth_authorization_request`, JSON.stringify(json)),
      this.storageBackend.setItem(
        `${handle}_appauth_authorization_service_configuration`,
        JSON.stringify(configuration.toJson())),
    ]);
    this.locationLike.assign(this.buildRequestUrl(configuration, request));
  }

  // The stock version appends `?` to the endpoint unconditionally, which breaks
  // an endpoint that already has a query (Azure AD B2C's `?p=<policy>`). Build
  // it without that query, then put the endpoint's own parameters first.
  buildRequestUrl(configuration, request) {
    const endpoint = new URL(configuration.authorizationEndpoint);
    const base = endpoint.origin + endpoint.pathname;
    const built = new URL(super.buildRequestUrl(
      new appauth.AuthorizationServiceConfiguration({
        ...configuration.toJson(),
        authorization_endpoint: base,
      }),
      request,
    ));
    const url = new URL(base);
    endpoint.searchParams.forEach((value, key) => {
      if (!built.searchParams.has(key)) url.searchParams.append(key, value);
    });
    built.searchParams.forEach((value, key) => url.searchParams.append(key, value));
    return url.toString();
  }
}

// Session storage is per tab, and the redirect comes back to the same tab. With
// local storage two tabs signing in would overwrite each other's request.
//
// `href` is the URL the response was seen in. The SDK reads the location only
// after the bundle has loaded, and by then a router may have rewritten it.
function createRedirectRequestHandler(href) {
  return new AwaitableRedirectRequestHandler(
    new appauth.LocalStorageBackend(window.sessionStorage),
    new QueryFirstStringUtils(),
    href ? snapshotLocation(href) : window.location,
    new appauth.DefaultCrypto(),
  );
}

function snapshotLocation(href) {
  const url = new URL(href);
  return {
    hash: url.hash,
    host: url.host,
    origin: url.origin,
    hostname: url.hostname,
    pathname: url.pathname,
    port: url.port,
    protocol: url.protocol,
    search: url.search,
    assign: (target) => window.location.assign(target),
  };
}

async function startAuthorization(configuration, request) {
  try {
    await createRedirectRequestHandler().performAuthorizationRequest(
      configuration, request);
    return { ok: true };
  } catch (e) {
    return { ok: false, error: normalizeError(e, 'authorize_failed') };
  }
}

// A discovery URL is fetched directly; an issuer has the well-known path
// appended. Both return an envelope so structured errors cross into Dart.
async function fetchServiceConfiguration(issuer, discoveryUrl, requestor) {
  const req = requestor || new appauth.FetchRequestor();
  try {
    const configuration = discoveryUrl
        ? new appauth.AuthorizationServiceConfiguration(
            await req.xhr({ url: discoveryUrl, method: 'GET', dataType: 'json' }))
        : await appauth.AuthorizationServiceConfiguration.fetchFromIssuer(
            // The SDK appends `/.well-known/...` as is, so `https://idp/`
            // would become `https://idp//.well-known/...`.
            issuer.replace(/\/+$/, ''), req);
    return { ok: true, configuration };
  } catch (e) {
    return { ok: false, error: normalizeError(e, 'discovery_failed') };
  }
}

async function performTokenRequest(config, request, requestor) {
  const handler = new appauth.BaseTokenRequestHandler(
    requestor || new BodyPreservingRequestor());
  try {
    const response = await handler.performTokenRequest(config, request);
    if (!response.accessToken) {
      throw new appauth.AppAuthError(
        'invalid_response',
        'The token response has no access token.',
      );
    }
    return { ok: true, response };
  } catch (e) {
    return { ok: false, error: normalizeError(e, 'token_request_failed') };
  }
}

globalThis.AppAuth = Object.assign({}, appauth, {
  createRedirectRequestHandler,
  startAuthorization,
  fetchServiceConfiguration,
  performTokenRequest,
});
