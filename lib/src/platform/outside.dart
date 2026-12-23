import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Play Store page of the Zinwe (member) app, for "Team member? Use the
/// Zinwe app" on sign-in.
final Uri memberAppStoreUrl = Uri.parse(
  'https://play.google.com/store/apps/details?id=io.zinwe.app',
);

/// Opens a web page or a store page outside the app. Swapped in tests.
abstract interface class LinkOpener {
  /// False when nothing on the phone can open it.
  Future<bool> open(Uri url);
}

final class UrlLauncherOpener implements LinkOpener {
  const UrlLauncherOpener();

  @override
  Future<bool> open(Uri url) async {
    try {
      return await launchUrl(url, mode: LaunchMode.externalApplication);
    } on PlatformException {
      return false;
    }
  }
}

final linkOpenerProvider = Provider<LinkOpener>(
  (ref) => const UrlLauncherOpener(),
);
