import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zinwe_core/zinwe_core.dart';

import '../platform/device_auth.dart';

/// Where "Unlock with fingerprint" is kept on this phone (Keystore-backed,
/// next to the token). Removed on sign-out.
const String appLockKey = 'zinwe.zinwe_business.app_lock';

/// Away for this long (or longer) and the app asks again when it comes
/// back; a quick look at another app (a file picker, a call) does not.
const Duration relockAfter = Duration(seconds: 30);

/// A lock setting that cannot be read in this long counts as a failed read
/// (a stuck Keystore, L84(5)): the app does not stay blank behind it.
const Duration lockReadTimeout = Duration(seconds: 3);

/// Time since this app started on a clock the owner cannot set
/// ([Stopwatch], monotonic). The background gap is timed on it as well as on
/// the wall clock, so setting the phone's clock back never skips the lock
/// (review wave 16 #4 #9). A monotonic clock may stop while the phone
/// sleeps, so the wall clock still counts too: either one past
/// [relockAfter], or a wall clock that went backwards, locks the app.
final monotonicClockProvider = Provider<Duration Function()>((ref) {
  final uptime = Stopwatch()..start();
  return () => uptime.elapsed;
});

/// The app lock (Settings board "Unlock with fingerprint · Ask each time the
/// app opens"). Local only: it guards this phone's screens, the token stays
/// as it is (V15).
@immutable
final class AppLockState {
  const AppLockState({
    this.loaded = false,
    this.enabled = false,
    this.locked = false,
    this.checking = false,
    this.message,
  });

  /// False until the setting was read from storage: the app stays covered
  /// meanwhile, so a locked app never flashes its screens.
  final bool loaded;
  final bool enabled;
  final bool locked;

  /// The phone's unlock prompt is open.
  final bool checking;

  /// One line for the lock screen or Settings, or null.
  final String? message;

  /// Whether the app's screens are covered now.
  bool get covering => !loaded || (enabled && locked);

  AppLockState copyWith({
    bool? loaded,
    bool? enabled,
    bool? locked,
    bool? checking,
    String? message,
    bool clearMessage = false,
  }) => AppLockState(
    loaded: loaded ?? this.loaded,
    enabled: enabled ?? this.enabled,
    locked: locked ?? this.locked,
    checking: checking ?? this.checking,
    message: clearMessage ? null : (message ?? this.message),
  );
}

const String notSetUpMessage =
    'Set up a fingerprint or a screen lock in your phone’s settings first.';

final appLockProvider = NotifierProvider<AppLock, AppLockState>(AppLock.new);

class AppLock extends Notifier<AppLockState> {
  DateTime? _hiddenAt;
  Duration? _hiddenTick;
  int _readSeq = 0;

  /// The last read failed, so the app was locked without knowing the
  /// setting: after an unlock it is read again.
  bool _unsure = false;

  @override
  AppLockState build() {
    ref.listen<AsyncValue<SessionState>>(sessionControllerProvider, (
      previous,
      next,
    ) {
      final now = next.value;
      if (now is SessionSignedOut) {
        _readSeq++;
        _hiddenAt = null;
        _hiddenTick = null;
        _unsure = false;
        state = const AppLockState(loaded: true);
        // The setting belongs to the owner who turned it on.
        unawaited(_forget());
      } else if (now is SessionSignedIn &&
          previous?.value is! SessionSignedIn) {
        // Opened signed in (cold start) or just signed in: read the setting;
        // when it is on, the app starts locked.
        final fresh = previous?.value is SessionSignedOut;
        unawaited(_read(lockNow: !fresh));
      }
    }, fireImmediately: true);
    return const AppLockState();
  }

  DateTime _now() => ref.read(clockProvider)();

  Duration _tick() => ref.read(monotonicClockProvider)();

  /// The stored setting; null when it could not be read (an error, or no
  /// answer within [lockReadTimeout]).
  Future<bool?> _stored() async {
    try {
      final value = await ref
          .read(keyValueStoreProvider)
          .read(appLockKey)
          .timeout(lockReadTimeout);
      return value == '1';
    } on Object {
      return null;
    }
  }

  Future<void> _read({required bool lockNow}) async {
    final seq = ++_readSeq;
    final on = await _stored();
    if (!ref.mounted || seq != _readSeq) return;
    if (on == null) {
      // Fails closed (review wave 16 #4 #11): on a start, a lock that may
      // be on is treated as on, with Unlock and Sign out. Right after a
      // sign-in the owner has just proved who they are, and sign-out
      // forgot the setting, so it is off.
      _unsure = lockNow;
      state = AppLockState(loaded: true, enabled: lockNow, locked: lockNow);
      return;
    }
    _unsure = false;
    state = AppLockState(loaded: true, enabled: on, locked: on && lockNow);
  }

  /// After an unlock that followed a failed read: learn the real setting.
  Future<void> _reread() async {
    final seq = _readSeq;
    final on = await _stored();
    if (on == null || !ref.mounted || seq != _readSeq || state.checking) {
      return;
    }
    _unsure = false;
    if (!on) state = state.copyWith(enabled: false, locked: false);
  }

  Future<void> _forget() async {
    try {
      await ref.read(keyValueStoreProvider).delete(appLockKey);
    } on Object {
      // Storage blocked: read again at the next sign-in as off/on; harmless.
    }
  }

  /// The app went to the background.
  void hidden() {
    // The unlock prompt itself can pause the app on some phones.
    if (state.checking || _hiddenAt != null) return;
    _hiddenAt = _now();
    _hiddenTick = _tick();
  }

  /// The app is in front again.
  void shown() {
    final at = _hiddenAt;
    final tick = _hiddenTick;
    _hiddenAt = null;
    _hiddenTick = null;
    if (at == null || tick == null || !state.enabled || state.locked) return;
    final wall = _now().difference(at);
    final away = _tick() - tick;
    if (away >= relockAfter || wall >= relockAfter || wall.isNegative) {
      state = state.copyWith(locked: true, clearMessage: true);
    }
  }

  /// "Unlock" on the lock screen (also called once when it opens).
  Future<void> unlock() async {
    if (state.checking || !state.locked) return;
    state = state.copyWith(checking: true, clearMessage: true);
    final result = await ref
        .read(deviceAuthProvider)
        .check('Unlock Zinwe Business');
    if (!ref.mounted) return;
    if (result == DeviceAuthResult.passed && _unsure) unawaited(_reread());
    state = switch (result) {
      DeviceAuthResult.passed => state.copyWith(
        locked: false,
        checking: false,
        clearMessage: true,
      ),
      DeviceAuthResult.cancelled => state.copyWith(
        checking: false,
        clearMessage: true,
      ),
      DeviceAuthResult.notSetUp => state.copyWith(
        checking: false,
        message:
            'This phone has no fingerprint or screen lock now. Set one up and '
            'try again, or sign out.',
      ),
      DeviceAuthResult.lockedOut => state.copyWith(
        checking: false,
        message:
            'Too many tries. Unlock your phone with its PIN, then try again.',
      ),
      DeviceAuthResult.failed => state.copyWith(
        checking: false,
        message: 'Couldn’t check your fingerprint. Try again.',
      ),
    };
  }

  /// The Settings switch. Turning it on asks for the fingerprint once, so
  /// the owner knows it works before relying on it. True when it changed.
  Future<bool> setEnabled(bool on) async {
    if (state.checking || state.enabled == on) return false;
    if (!on) {
      try {
        await ref.read(keyValueStoreProvider).delete(appLockKey);
      } on Object {
        state = state.copyWith(message: 'Couldn’t save that. Try again.');
        return false;
      }
      if (!ref.mounted) return false;
      state = state.copyWith(enabled: false, locked: false, clearMessage: true);
      return true;
    }
    final auth = ref.read(deviceAuthProvider);
    if (!await auth.available()) {
      if (ref.mounted) state = state.copyWith(message: notSetUpMessage);
      return false;
    }
    if (!ref.mounted) return false;
    state = state.copyWith(checking: true, clearMessage: true);
    final result = await auth.check('Turn on the app lock');
    if (!ref.mounted) return false;
    if (result != DeviceAuthResult.passed) {
      state = state.copyWith(
        checking: false,
        message: result == DeviceAuthResult.notSetUp ? notSetUpMessage : null,
        clearMessage: result != DeviceAuthResult.notSetUp,
      );
      return false;
    }
    try {
      await ref.read(keyValueStoreProvider).write(appLockKey, '1');
    } on Object {
      if (ref.mounted) {
        state = state.copyWith(
          checking: false,
          message: 'Couldn’t save that. Try again.',
        );
      }
      return false;
    }
    if (!ref.mounted) return false;
    state = state.copyWith(enabled: true, checking: false, clearMessage: true);
    return true;
  }
}
