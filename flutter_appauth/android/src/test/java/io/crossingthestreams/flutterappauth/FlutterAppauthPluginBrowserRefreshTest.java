package io.crossingthestreams.flutterappauth;

import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import net.openid.appauth.browser.BrowserDescriptor;

import org.junit.Test;

import java.util.Collections;
import java.util.Set;

public class FlutterAppauthPluginBrowserRefreshTest {

  private static final Set<String> CHROME_SIG = Collections.singleton("chrome-sig");
  private static final Set<String> EDGE_SIG = Collections.singleton("edge-sig");

  @Test
  public void shouldRefresh_whenBrowserEnabledAfterStartingWithoutBrowser() {
    BrowserDescriptor chrome =
        new BrowserDescriptor("com.android.chrome", CHROME_SIG, "137.0", true);
    BrowserDescriptor edge = new BrowserDescriptor("com.microsoft.emmx", EDGE_SIG, "137.0", true);

    assertTrue(FlutterAppauthPlugin.shouldRefreshAuthorizationService(null, chrome));
    assertTrue(FlutterAppauthPlugin.shouldRefreshAuthorizationService(null, edge));
  }

  @Test
  public void shouldNotRefresh_whenStillNoBrowserAvailable() {
    assertFalse(FlutterAppauthPlugin.shouldRefreshAuthorizationService(null, null));
  }

  @Test
  public void shouldNotRefresh_whenSameBrowserRemainsSelected() {
    BrowserDescriptor cached =
        new BrowserDescriptor("com.android.chrome", CHROME_SIG, "137.0", true);
    BrowserDescriptor current =
        new BrowserDescriptor("com.android.chrome", CHROME_SIG, "137.0", true);

    assertFalse(FlutterAppauthPlugin.shouldRefreshAuthorizationService(cached, current));
  }

  @Test
  public void shouldRefresh_whenCachedBrowserDisabledAtRuntime() {
    BrowserDescriptor cached =
        new BrowserDescriptor("com.android.chrome", CHROME_SIG, "137.0", true);

    assertTrue(FlutterAppauthPlugin.shouldRefreshAuthorizationService(cached, null));
  }

  @Test
  public void shouldRefresh_whenActiveBrowserSwitchesFromChromeToEdge() {
    BrowserDescriptor cachedChrome =
        new BrowserDescriptor("com.android.chrome", CHROME_SIG, "137.0", true);
    BrowserDescriptor currentEdge =
        new BrowserDescriptor("com.microsoft.emmx", EDGE_SIG, "137.0", true);

    assertTrue(FlutterAppauthPlugin.shouldRefreshAuthorizationService(cachedChrome, currentEdge));
  }

  @Test
  public void shouldRefresh_whenCustomTabCapabilityChanges() {
    BrowserDescriptor standaloneChrome =
        new BrowserDescriptor("com.android.chrome", CHROME_SIG, "137.0", false);
    BrowserDescriptor customTabChrome =
        new BrowserDescriptor("com.android.chrome", CHROME_SIG, "137.0", true);

    assertTrue(
        FlutterAppauthPlugin.shouldRefreshAuthorizationService(standaloneChrome, customTabChrome));
  }
}
