import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zinwe_api/zinwe_api.dart';
import 'package:zinwe_core/zinwe_core.dart';

import 'owner_api.dart';

/// The last known "Terms to accept" on this phone: `first` (never accepted
/// any version) or `update` (accepted an older one); absent = none due.
/// Kept until the accept succeeds, so a cold start offline (or with `me`
/// failing) still shows the step (review wave 16 #6 #16). Forgotten on
/// sign-out.
const String termsDueKey = 'zinwe.zinwe_business.terms_due';

/// How long the cached value may take to read before the app goes on
/// without it (a stuck Keystore, L84(5)).
const Duration termsReadTimeout = Duration(seconds: 3);

/// The signed-in owner as far as the app knows: from the sign-in answer
/// first, then `GET /api/auth/me/` (which adds the company name).
@immutable
final class OwnerAccountState {
  const OwnerAccountState({
    this.account,
    this.loading = false,
    this.termsBusy = false,
    this.termsError,
    this.cachedDue,
    this.cacheRead = true,
  });

  final OwnerAccount? account;

  /// [termsDueKey]'s value while no account answer is here yet.
  final String? cachedDue;

  /// False on a cold start until [cachedDue] was read: the app stays
  /// covered meanwhile, so Home never flashes before the Terms step.
  final bool cacheRead;
  final bool loading;
  final bool termsBusy;
  final String? termsError;

  /// MB3 terms re-accept: the owner signed up before the current Terms
  /// (or before the checkbox) and must accept them, as on the web
  /// dashboard (`UpdatedTermsDialog`).
  /// Until an answer names the account, the cached value decides.
  bool get needsTerms => account?.terms.needsAcceptance ?? (cachedDue != null);

  /// They never accepted any version (the web's "first time" wording).
  bool get termsFirstTime =>
      account == null ? cachedDue != 'update' : account!.terms.version == null;

  /// Whether the Terms gate can be decided now.
  bool get termsKnown => account != null || cacheRead;

  OwnerAccountState _with({
    OwnerAccount? account,
    bool loading = false,
    bool termsBusy = false,
    String? termsError,
  }) => OwnerAccountState(
    account: account,
    loading: loading,
    termsBusy: termsBusy,
    termsError: termsError,
    cachedDue: cachedDue,
    cacheRead: cacheRead,
  );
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
        _cacheSeq++;
        state = const OwnerAccountState();
        unawaited(_forgetDue());
      } else if (now is SessionSignedIn &&
          previous?.value is! SessionSignedIn) {
        // A cold start (not a fresh sign-in, whose answer is already
        // here): the last known Terms state covers the wait for `me`.
        if (state.account == null) unawaited(_readDue());
        unawaited(load());
      }
    }, fireImmediately: true);
    return const OwnerAccountState();
  }

  int _cacheSeq = 0;

  KeyValueStore get _store => ref.read(keyValueStoreProvider);

  Future<void> _readDue() async {
    final seq = ++_cacheSeq;
    state = OwnerAccountState(account: state.account, cacheRead: false);
    String? due;
    try {
      due = await _store.read(termsDueKey).timeout(termsReadTimeout);
    } on Object {
      // Unreadable: `me` alone decides, as before the cache.
    }
    if (!ref.mounted || seq != _cacheSeq) return;
    state = OwnerAccountState(
      account: state.account,
      loading: state.loading,
      termsBusy: state.termsBusy,
      termsError: state.termsError,
      cachedDue: due == 'first' || due == 'update' ? due : null,
    );
  }

  /// Keeps what the server just said about the Terms for the next start.
  Future<void> _keepDue(OwnerTerms terms) async {
    try {
      if (terms.needsAcceptance) {
        await _store.write(
          termsDueKey,
          terms.version == null ? 'first' : 'update',
        );
      } else {
        await _store.delete(termsDueKey);
      }
    } on Object {
      // Storage blocked: the next start asks `me` again anyway.
    }
  }

  Future<void> _forgetDue() async {
    try {
      await _store.delete(termsDueKey);
    } on Object {
      // Storage blocked: the next sign-in's answer overwrites it.
    }
  }

  /// An answer that names the account wins over the cached value.
  void _set(OwnerAccountState next) {
    _cacheSeq++;
    state = next;
  }

  /// From the sign-in answer, before the token is stored, so the Terms
  /// step shows before anything else.
  void fromSignIn(OwnerAccount account) {
    _loadSeq++;
    _set(OwnerAccountState(account: account));
    unawaited(_keepDue(account.terms));
  }

  /// Reads `me` again. Offline or a server error keeps what is shown; a
  /// 401 signs out through the HTTP client.
  Future<void> load() async {
    final seq = ++_loadSeq;
    state = state._with(
      account: state.account,
      loading: true,
      termsBusy: state.termsBusy,
      termsError: state.termsError,
    );
    try {
      final me = await ref.read(ownerApiProvider).me();
      if (!ref.mounted || seq != _loadSeq) return;
      _set(OwnerAccountState(account: me));
      unawaited(_keepDue(me.terms));
    } on ApiError {
      if (!ref.mounted || seq != _loadSeq) return;
      state = state._with(
        account: state.account,
        termsBusy: state.termsBusy,
        termsError: state.termsError,
      );
    }
  }

  /// "Accept and continue". True when the server recorded it.
  Future<bool> acceptTerms() async {
    if (state.termsBusy) return false;
    final before = state.account;
    state = state._with(account: before, termsBusy: true);
    try {
      final user = await ref.read(ownerApiProvider).acceptTerms();
      if (!ref.mounted) return false;
      _loadSeq++;
      _set(
        OwnerAccountState(
          account: user.copyWith(companyName: before?.companyName),
        ),
      );
      unawaited(_keepDue(user.terms));
      return true;
    } on ApiError catch (e) {
      if (!ref.mounted) return false;
      state = state._with(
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
