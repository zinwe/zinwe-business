import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Clears what the in-app web view keeps on the phone: cookies, local
/// storage (the portal keeps the owner token in `localStorage`) and the
/// cache. Sign-out runs it (specs/v20.md V15), so the next person on this
/// phone never opens the last owner's dashboard. Swapped in tests.
abstract interface class WebDataWiper {
  Future<void> wipe();
}

/// [WebDataWiper] over webview_flutter. Android keeps one cookie store,
/// one web storage and one cache per app, so a throwaway controller clears
/// what every web view of the app used.
final class WebViewDataWiper implements WebDataWiper {
  const WebViewDataWiper();

  @override
  Future<void> wipe() async {
    try {
      await WebViewCookieManager().clearCookies();
      final controller = WebViewController();
      await controller.clearLocalStorage();
      await controller.clearCache();
    } on MissingPluginException {
      // No web view on this platform (tests, desktop): nothing to clear.
    }
  }
}

final webDataWiperProvider = Provider<WebDataWiper>(
  (ref) => const WebViewDataWiper(),
);
