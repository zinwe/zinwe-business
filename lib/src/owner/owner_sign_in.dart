import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zinwe_api/zinwe_api.dart';
import 'package:zinwe_core/zinwe_core.dart';

import 'owner_account.dart';
import 'owner_api.dart';

/// The two ways in on the SignIn board: email + password (as on the web),
/// or a one-time code emailed to the owner.
enum OwnerSignInMode { password, code }

/// Where the owner is in sign-in (MB3). The password and the token never
/// live here.
@immutable
final class OwnerSignInFlow {
  const OwnerSignInFlow({
    this.mode = OwnerSignInMode.password,
    this.email = '',
    this.busy = false,
    this.banner,
    this.emailError,
    this.passwordError,
    this.codeError,
    this.resendAt,
  });

  final OwnerSignInMode mode;
  final String email;
  final bool busy;

  /// The red box above the form (SignIn board `error`): wrong email or
  /// password, a paused account, too many tries, no connection.
  final String? banner;
  final String? emailError;

  /// Non-null (possibly empty) draws the password field red. Empty = the
  /// banner already says why.
  final String? passwordError;
  final String? codeError;

  /// When "Send again" may be used.
  final DateTime? resendAt;
}

/// Default wait before "Send again" when the server names none
/// (`otp.RESEND_COOLDOWN_SECONDS`).
const Duration ownerResendWait = Duration(seconds: 60);

/// The SignIn board's error line for a wrong email or password.
const String wrongPasswordMessage =
    'That email or password isn’t right. Check them, or reset your password.';

const String _offline = 'No connection. Check your internet and try again.';

final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

final ownerSignInProvider = NotifierProvider<OwnerSignIn, OwnerSignInFlow>(
  OwnerSignIn.new,
);

/// Owner sign-in over the dashboard's own routes (`/api/auth/login/`,
/// `/api/auth/login/otp/*`). No Google sign-in in v2.0 (specs/v20.md §1.3).
class OwnerSignIn extends Notifier<OwnerSignInFlow> {
  @override
  OwnerSignInFlow build() => const OwnerSignInFlow();

  DateTime _now() => ref.read(clockProvider)();

  String? _emailProblem(String email) => _emailPattern.hasMatch(email)
      ? null
      : 'Enter your work email, like name@company.com';

  /// "Sign in" with email + password.
  Future<void> signInWithPassword(String rawEmail, String password) async {
    if (state.busy) return;
    final email = rawEmail.trim();
    final emailError = _emailProblem(email);
    final passwordError = password.isEmpty ? 'Enter your password.' : null;
    if (emailError != null || passwordError != null) {
      state = OwnerSignInFlow(
        email: email,
        emailError: emailError,
        passwordError: passwordError,
      );
      return;
    }
    state = OwnerSignInFlow(email: email, busy: true);
    try {
      final signedIn = await ref.read(ownerApiProvider).login(email, password);
      await _finish(signedIn);
    } on ApiError catch (e) {
      if (!ref.mounted) return;
      final wrong =
          e is HttpStatusError &&
          e.statusCode == 400 &&
          e.fieldError('non_field_errors') != null;
      state = OwnerSignInFlow(
        email: email,
        banner: wrong ? wrongPasswordMessage : _message(e),
        emailError: wrong ? null : e.fieldError('email'),
        passwordError: wrong ? '' : null,
      );
    }
  }

  /// "Email me a one-time code" (also "Send again").
  Future<void> sendCode(String rawEmail) async {
    if (state.busy) return;
    final email = rawEmail.trim();
    final emailError = _emailProblem(email);
    if (emailError != null) {
      state = OwnerSignInFlow(email: email, emailError: emailError);
      return;
    }
    state = OwnerSignInFlow(mode: state.mode, email: email, busy: true);
    try {
      final wait = await ref.read(ownerApiProvider).requestCode(email);
      if (!ref.mounted) return;
      state = OwnerSignInFlow(
        mode: OwnerSignInMode.code,
        email: email,
        resendAt: _now().add(
          wait == null ? ownerResendWait : Duration(seconds: wait),
        ),
      );
    } on ApiError catch (e) {
      if (!ref.mounted) return;
      final retry = e is ThrottledError ? e.retryAfter : null;
      state = OwnerSignInFlow(
        mode: state.mode,
        email: email,
        banner: state.mode == OwnerSignInMode.password ? _message(e) : null,
        codeError: state.mode == OwnerSignInMode.code ? _message(e) : null,
        emailError: e.fieldError('email'),
        resendAt: retry == null ? state.resendAt : _now().add(retry),
      );
    }
  }

  /// "Sign in" with the emailed code.
  Future<void> verify(String rawCode) async {
    if (state.busy) return;
    final code = rawCode.replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      state = _withCodeError('Enter the 6-digit code from the email.');
      return;
    }
    state = OwnerSignInFlow(
      mode: OwnerSignInMode.code,
      email: state.email,
      busy: true,
      resendAt: state.resendAt,
    );
    try {
      final signedIn = await ref
          .read(ownerApiProvider)
          .verifyCode(state.email, code);
      await _finish(signedIn);
    } on ApiError catch (e) {
      if (!ref.mounted) return;
      state = _withCodeError(e.fieldError('code') ?? _message(e));
    }
  }

  /// "Use my password": back to the password form, email kept.
  void usePassword() => state = OwnerSignInFlow(email: state.email);

  OwnerSignInFlow _withCodeError(String message) => OwnerSignInFlow(
    mode: OwnerSignInMode.code,
    email: state.email,
    codeError: message,
    resendAt: state.resendAt,
  );

  Future<void> _finish(OwnerSignedIn signedIn) async {
    if (!ref.mounted) return;
    // The account first, so the Terms step (if any) shows before Home.
    ref.read(ownerAccountProvider.notifier).fromSignIn(signedIn.account);
    try {
      await ref.read(sessionControllerProvider.notifier).signIn(signedIn.token);
    } on Object {
      if (!ref.mounted) return;
      state = OwnerSignInFlow(
        mode: state.mode,
        email: state.email,
        banner: phoneTroubleMessage,
        resendAt: state.resendAt,
      );
      return;
    }
    if (!ref.mounted) return;
    state = const OwnerSignInFlow();
  }

  static String _message(ApiError e) => switch (e) {
    ThrottledError(:final retryAfter) => _tooMany(retryAfter),
    _ => switch (e.problem) {
      ApiProblem.offline => _offline,
      ApiProblem.forbidden => e.detailOr(
        'This account can’t sign in here. Write to hello@zinwe.io and we’ll '
        'help.',
      ),
      ApiProblem.server || ApiProblem.badAnswer =>
        'Zinwe is not answering right now. Try again in '
            'a minute.',
      _ => e.detailOr('Something went wrong. Try again in a minute.'),
    },
  };

  static String _tooMany(Duration? wait) {
    if (wait == null || wait.inSeconds < 60) {
      return 'Too many tries. Wait a minute, then try again.';
    }
    final minutes = (wait.inSeconds / 60).ceil();
    return 'Too many tries. Try again in $minutes minutes.';
  }
}
