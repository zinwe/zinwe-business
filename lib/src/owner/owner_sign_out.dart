import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zinwe_api/zinwe_api.dart';
import 'package:zinwe_core/zinwe_core.dart';

import '../platform/web_data.dart';

/// Set while the in-app web view may still hold the owner's dashboard
/// session: written before every wipe and removed after it worked, so a
/// wipe that failed or never finished is redone (MB29's hand-off must mark
/// it too). Checked on every start while signed out.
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
  ///
  /// While `/api/auth/logout/` runs, the server may end this phone's
  /// session another way first (a 401 on another call, the live ticket):
  /// [ownSignOutProvider] marks the end as the owner's own, so the sign-in
  /// screen shows no "signed out by the server" line (review wave 16 #14).
  Future<void> everywhere() async {
    final own = _ref.read(ownSignOutProvider.notifier)..set(true);
    final live = _ref.read(liveRuntimeProvider.notifier)
      // The server closes this phone's live channel as it deletes the
      // token; with the channel paused first, that close does not start a
      // new ticket meanwhile.
      ..paused();
    try {
      await _ref.read(ownerAuthApiProvider).logout();
    } on UnauthorizedError {
      // Already gone on the server.
    } on Object {
      if (_signedOut) {
        // The server ended the session while the answer was lost: the
        // token is dead, which is what the owner asked for.
        _resumeIfInFront(live);
        return;
      }
      own.set(false);
      _resumeIfInFront(live);
      rethrow;
    }
    await here();
    // Signed out now, so this starts nothing; it only lifts the pause, so
    // the channel runs again after the next sign-in.
    _resumeIfInFront(live);
  }

  bool get _signedOut =>
      _ref.read(sessionControllerProvider).value is SessionSignedOut;

  /// Lifts this sign-out's pause only while the app is in front: in the
  /// background the app's own pause holds, and `LiveLifecycle` resumes the
  /// channel when the owner comes back (review wave 16 #3).
  void _resumeIfInFront(LiveRuntime live) {
    if (_ref.read(appInFrontProvider)()) live.resumed();
  }
}

/// Whether the app is in front now. Unknown (before the first lifecycle
/// report, in tests) counts as in front.
final appInFrontProvider = Provider<bool Function()>(
  (ref) => () {
    final now = WidgetsBinding.instance.lifecycleState;
    return now == null || now == AppLifecycleState.resumed;
  },
);

/// True from "Sign out everywhere" until the next sign-in: the session's
/// end is the owner's own, whatever the server's last word was.
final ownSignOutProvider = NotifierProvider<OwnSignOut, bool>(OwnSignOut.new);

class OwnSignOut extends Notifier<bool> {
  @override
  bool build() {
    ref.listen<AsyncValue<SessionState>>(sessionControllerProvider, (
      previous,
      next,
    ) {
      if (next.value is SessionSignedIn &&
          previous?.value is! SessionSignedIn) {
        state = false;
      }
    });
    return false;
  }

  void set(bool value) => state = value;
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
    // Marked first and cleared after: an app killed mid-wipe (swiped away
    // right after Sign out) still clears at the next start (review wave
    // 16 #5 #13).
    try {
      await store.write(webWipeKey, '1');
    } on Object {
      // Storage blocked: the wipe still runs in this run.
    }
    try {
      await wiper.wipe();
    } on Object catch (e) {
      debugPrint('web data wipe failed: ${e.runtimeType}');
      return;
    }
    try {
      await store.delete(webWipeKey);
    } on Object {
      // Storage blocked: the next start wipes once more; harmless.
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
