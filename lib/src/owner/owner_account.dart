import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zinwe_api/zinwe_api.dart';
import 'package:zinwe_core/zinwe_core.dart';

import 'owner_api.dart';

/// The signed-in owner as far as the app knows: from the sign-in answer
/// first, then `GET /api/auth/me/` (which adds the company name).
@immutable
final class OwnerAccountState {
  const OwnerAccountState({
    this.account,
    this.loading = false,
    this.termsBusy = false,
    this.termsError,
  });

  final OwnerAccount? account;
  final bool loading;
  final bool termsBusy;
  final String? termsError;

  /// MB3 terms re-accept: the owner signed up before the current Terms
  /// (or before the checkbox) and must accept them, as on the web
  /// dashboard (`UpdatedTermsDialog`).
  bool get needsTerms => account?.terms.needsAcceptance ?? false;

  /// They never accepted any version (the web's "first time" wording).
  bool get termsFirstTime => account?.terms.version == null;
}

final ownerAccountProvider =
    NotifierProvider<OwnerAccountController, OwnerAccountState>(
      OwnerAccountController.new,
    );

class OwnerAccountController extends Notifier<OwnerAccountState> {
  int _loadSeq = 0;

  @override
  OwnerAccountState build() {
    ref.listen<AsyncValue<SessionState>>(sessionControllerProvider, (
      previous,
      next,
    ) {
      final now = next.value;
      if (now is SessionSignedOut) {
        _loadSeq++;
        state = const OwnerAccountState();
      } else if (now is SessionSignedIn &&
          previous?.value is! SessionSignedIn) {
        unawaited(load());
      }
    }, fireImmediately: true);
    return const OwnerAccountState();
  }

  /// From the sign-in answer, before the token is stored, so the Terms
  /// step shows before anything else.
  void fromSignIn(OwnerAccount account) {
    _loadSeq++;
    state = OwnerAccountState(account: account);
  }

  /// Reads `me` again. Offline or a server error keeps what is shown; a
  /// 401 signs out through the HTTP client.
  Future<void> load() async {
    final seq = ++_loadSeq;
    state = OwnerAccountState(
      account: state.account,
      loading: true,
      termsBusy: state.termsBusy,
      termsError: state.termsError,
    );
    try {
      final me = await ref.read(ownerApiProvider).me();
      if (!ref.mounted || seq != _loadSeq) return;
      state = OwnerAccountState(account: me);
    } on ApiError {
      if (!ref.mounted || seq != _loadSeq) return;
      state = OwnerAccountState(account: state.account);
    }
  }

  /// "Accept and continue". True when the server recorded it.
  Future<bool> acceptTerms() async {
    if (state.termsBusy) return false;
    final before = state.account;
    state = OwnerAccountState(account: before, termsBusy: true);
    try {
      final user = await ref.read(ownerApiProvider).acceptTerms();
      if (!ref.mounted) return false;
      _loadSeq++;
      state = OwnerAccountState(
        account: user.copyWith(companyName: before?.companyName),
      );
      return true;
    } on ApiError catch (e) {
      if (!ref.mounted) return false;
      state = OwnerAccountState(
        account: before,
        termsError: switch (e.problem) {
          ApiProblem.offline =>
            "We couldn't save that just now. Check your connection and try "
                'again.',
          ApiProblem.invalid =>
            e.fieldError('accept_terms') ??
                'Tick the box to accept the Terms and continue.',
          _ => e.detailOr(
            "We couldn't save that just now. Try again in a minute.",
          ),
        },
      );
      return false;
    }
  }
}
