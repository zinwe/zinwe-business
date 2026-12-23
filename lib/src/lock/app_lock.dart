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
  int _readSeq = 0;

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

  Future<void> _read({required bool lockNow}) async {
    final seq = ++_readSeq;
    var on = false;
    try {
      on = await ref.read(keyValueStoreProvider).read(appLockKey) == '1';
    } on Object {
      // Storage blocked: the lock cannot be read, so it stays off this run.
    }
    if (!ref.mounted || seq != _readSeq) return;
    state = AppLockState(loaded: true, enabled: on, locked: on && lockNow);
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
    if (state.checking) return;
    _hiddenAt ??= _now();
  }

  /// The app is in front again.
  void shown() {
    final at = _hiddenAt;
    _hiddenAt = null;
    if (at == null || !state.enabled || state.locked) return;
    if (_now().difference(at) >= relockAfter) {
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
