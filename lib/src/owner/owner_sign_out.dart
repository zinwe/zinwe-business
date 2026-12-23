import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zinwe_api/zinwe_api.dart';
import 'package:zinwe_core/zinwe_core.dart';

import '../platform/web_data.dart';

/// Set while the in-app web view may still hold the owner's dashboard
/// session: a sign-out whose wipe failed (or MB29's hand-off, which marks
/// it). Checked on every start while signed out.
const String webWipeKey = 'zinwe.zinwe_business.web_wipe';

/// Sign-out rules of specs/v20.md V15, on top of zinwe_core's session.
///
/// * **Sign out** (this phone): `DELETE /api/push/device/` for this install
///   (zinwe_core `serverSignOutProvider`), then the token is forgotten and
///   the web view's storage and cookies are cleared. Never
///   `POST /api/auth/logout/`: the owner shares one token with the web
///   dashboard, which would sign out every browser (L54).
/// * **Sign out everywhere**: `POST /api/auth/logout/` (deletes the shared
///   token, every browser and every phone push row, core §4.4), then the
///   same local sign-out.
final class OwnerSignOut {
  const OwnerSignOut(this._ref);

  final Ref _ref;

  /// This phone only. Works offline and with a dead token.
  Future<void> here() =>
      _ref.read(sessionControllerProvider.notifier).signOut();

  /// Every phone and browser. Offline or a server error: nothing changes
  /// here and the error is thrown, so Settings can say so. A token that is
  /// already dead signs this phone out anyway.
  Future<void> everywhere() async {
    final live = _ref.read(liveRuntimeProvider.notifier)
      // The server closes this phone's live channel as it deletes the
      // token; with the channel paused first, that close cannot end the
      // session as "signed out by the server".
      ..paused();
    try {
      await _ref.read(ownerAuthApiProvider).logout();
    } on UnauthorizedError {
      // Already gone on the server.
    } on Object {
      live.resumed();
      rethrow;
    }
    await here();
    // Signed out now, so this starts nothing; it only lifts the pause, so
    // the channel runs again after the next sign-in.
    live.resumed();
  }
}

final ownerSignOutProvider = Provider<OwnerSignOut>(OwnerSignOut.new);

/// Clears the web view whenever the session ends, whatever ended it (the
/// owner, a 401, a revoked live ticket), and again on a start while signed
/// out if an earlier clear did not finish. Kept alive by the app.
final webDataCleanupProvider = Provider<void>((ref) {
  final wiper = ref.watch(webDataWiperProvider);
  final store = ref.watch(keyValueStoreProvider);
  var running = Future<void>.value();

  Future<void> wipe() async {
    try {
      await wiper.wipe();
      await store.delete(webWipeKey);
    } on Object catch (e) {
      debugPrint('web data wipe failed: ${e.runtimeType}');
      try {
        await store.write(webWipeKey, '1');
      } on Object {
        // Storage blocked too: nothing more this run can do.
      }
    }
  }

  Future<void> wipeIfMarked() async {
    try {
      if (await store.read(webWipeKey) != '1') return;
    } on Object {
      return;
    }
    await wipe();
  }

  ref.listen<AsyncValue<SessionState>>(sessionControllerProvider, (
    previous,
    next,
  ) {
    if (next.value is! SessionSignedOut) return;
    final was = previous?.value;
    running = running.then(
      (_) => was is SessionSignedIn ? wipe() : wipeIfMarked(),
    );
  }, fireImmediately: true);
});
