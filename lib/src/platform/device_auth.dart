import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

/// How one fingerprint (or phone PIN) check ended.
enum DeviceAuthResult {
  /// The phone said it is the owner.
  passed,

  /// The person closed the prompt, or it timed out.
  cancelled,

  /// The phone has no fingerprint, face or screen lock set up.
  notSetUp,

  /// Too many tries: the phone locked its fingerprint reader for a while.
  lockedOut,

  /// Anything else (no prompt could be shown, a plugin error).
  failed,
}

/// The phone's own unlock (fingerprint, face, PIN, pattern) for the app
/// lock (Settings board "Unlock with fingerprint"). Swapped in tests.
abstract interface class DeviceAuth {
  /// True when the phone can check its owner at all (a fingerprint or a
  /// screen lock is set up).
  Future<bool> available();

  /// Shows the phone's unlock prompt with [reason].
  Future<DeviceAuthResult> check(String reason);
}

/// [DeviceAuth] over local_auth (Android BiometricPrompt). The phone's PIN,
/// pattern or password is accepted as well as a fingerprint, so a cut
/// finger never locks the owner out.
final class LocalDeviceAuth implements DeviceAuth {
  LocalDeviceAuth([LocalAuthentication? auth])
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<bool> available() async {
    try {
      return await _auth.isDeviceSupported();
    } on PlatformException {
      return false;
    } on LocalAuthException {
      return false;
    }
  }

  @override
  Future<DeviceAuthResult> check(String reason) async {
    try {
      final ok = await _auth.authenticate(localizedReason: reason);
      return ok ? DeviceAuthResult.passed : DeviceAuthResult.cancelled;
    } on LocalAuthException catch (e) {
      return switch (e.code) {
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.timeout ||
        LocalAuthExceptionCode.systemCanceled ||
        LocalAuthExceptionCode.userRequestedFallback =>
          DeviceAuthResult.cancelled,
        LocalAuthExceptionCode.noCredentialsSet ||
        LocalAuthExceptionCode.noBiometricsEnrolled ||
        LocalAuthExceptionCode.noBiometricHardware => DeviceAuthResult.notSetUp,
        LocalAuthExceptionCode.temporaryLockout ||
        LocalAuthExceptionCode.biometricLockout => DeviceAuthResult.lockedOut,
        _ => DeviceAuthResult.failed,
      };
    } on PlatformException {
      return DeviceAuthResult.failed;
    }
  }
}

final deviceAuthProvider = Provider<DeviceAuth>((ref) => LocalDeviceAuth());
