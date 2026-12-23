import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zinwe_core/zinwe_core.dart';

/// The live subject of the signed-in owner (`o<owner id>`), learned from
/// the live channel's `ready` frame (core §3.4, §3.6; DECISIONS L84(2)).
///
/// Zinwe Business has no route that names the owner's subject, so push's
/// [PushAudience] starts with the token-only check (a data-only approval is
/// drawn with names and actions when this app holds a token). Once the
/// channel says who it serves, the subject is kept for push, and from then
/// on a data-only push for any other subject is drawn hidden ("Sign in to
/// see this", a1c #13). Sign-out forgets it (push's own `_forget`).
final ownerSubjectProvider = NotifierProvider<OwnerSubject, String?>(
  OwnerSubject.new,
);

class OwnerSubject extends Notifier<String?> {
  @override
  String? build() {
    ref
      ..listen<LiveStatus>(
        liveRuntimeProvider,
        (_, status) => _onStatus(status),
        fireImmediately: true,
      )
      ..listen<AsyncValue<SessionState>>(sessionControllerProvider, (_, next) {
        if (next.value is SessionSignedOut) state = null;
      });
    return null;
  }

  PushAudience get _audience => PushAudience(
    app: AppKind.business,
    tokens: ref.read(tokenStoreProvider),
    store: ref.read(keyValueStoreProvider),
  );

  void _onStatus(LiveStatus status) {
    // Only a subject a `ready` frame confirmed: the socket phases after
    // the handshake. A ticket answer alone (connecting, polling) is not it.
    if (status.phase != LivePhase.replaying &&
        status.phase != LivePhase.synced) {
      return;
    }
    final subject = status.subject;
    if (subject == null || appForSubject(subject) != AppKind.business) return;
    if (ref.read(sessionControllerProvider).value is! SessionSignedIn) return;
    if (subject == state) return;
    state = subject;
    unawaited(
      _audience.remember(subject).catchError((Object e) {
        // Storage blocked: the token-only check stays for this run.
        debugPrint('owner subject not kept: ${e.runtimeType}');
      }),
    );
  }
}
