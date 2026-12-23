// Review wave 16 (mob-biz-a3a fixer): the app lock and the Terms step fail
// closed, the lock is timed on a clock the owner cannot set, deep links,
// push taps and Back never pass a gate, the app switcher sees a cover, and
// the two sign-outs survive being killed, backgrounded or raced.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Checkbox, FilledButton;
import 'package:zinwe_business/src/app.dart';
import 'package:zinwe_business/src/lock/app_lock.dart';
import 'package:zinwe_business/src/owner/owner_account.dart';
import 'package:zinwe_business/src/owner/owner_sign_out.dart';
import 'package:zinwe_business/src/platform/device_auth.dart';
import 'package:zinwe_business/src/router.dart';
import 'package:zinwe_business/src/routes.dart';
import 'package:zinwe_business/src/ui/parts.dart';
import 'package:zinwe_core/zinwe_core.dart';

import 'support.dart';

const _login = '/api/auth/login/';
const _me = '/api/auth/me/';
const _terms = '/api/auth/terms/accept/';
const _logout = '/api/auth/logout/';

const _locked = 'Zinwe Business is locked';
const _signInTitle = 'Sign in to Zinwe Business';

Finder _title(String text) =>
    find.descendant(of: find.byType(BizTopBar), matching: find.text(text));

Finder get _privateCover => find.byKey(const ValueKey('private'));

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(OwnerGates)));

/// One lifecycle step at a time, as Android reports it, without settling
/// (a held request keeps a spinner running).
Future<void> _steps(WidgetTester tester, List<AppLifecycleState> steps) async {
  for (final s in steps) {
    tester.binding.handleAppLifecycleStateChanged(s);
    await tester.pump();
  }
}

const _away = [
  AppLifecycleState.inactive,
  AppLifecycleState.hidden,
  AppLifecycleState.paused,
];
const _back = [
  AppLifecycleState.hidden,
  AppLifecycleState.inactive,
  AppLifecycleState.resumed,
];

Future<Rig> _lockOn({String? token = 'owner-token'}) async {
  final kv = MemoryKeyValueStore();
  await kv.write(appLockKey, '1');
  return Rig(token: token, kv: kv);
}

Future<void> _openSettings(WidgetTester tester) async {
  await tapText(tester, 'More');
  await tapText(tester, 'Settings');
}

void main() {
  group('#4 #9 relock on a clock the owner cannot set', () {
    testWidgets('the phone clock set back an hour while away: still locked '
        'after 30 s real time', (tester) async {
      final rig = await _lockOn();
      await rig.pump(tester);
      expect(_title('Today'), findsOneWidget);

      rig.auth.answers.add(DeviceAuthResult.cancelled);
      await _steps(tester, _away);
      rig
        ..now = rig.now.subtract(const Duration(hours: 1))
        ..uptime += relockAfter;
      await _steps(tester, _back);
      await tester.pumpAndSettle();
      expect(find.text(_locked), findsOneWidget);
    });

    testWidgets('a wall clock that went backwards locks even on a short gap', (
      tester,
    ) async {
      final rig = await _lockOn();
      await rig.pump(tester);
      rig.auth.answers.add(DeviceAuthResult.cancelled);
      await _steps(tester, _away);
      rig
        ..now = rig.now.subtract(const Duration(minutes: 5))
        ..uptime += const Duration(seconds: 2);
      await _steps(tester, _back);
      await tester.pumpAndSettle();
      expect(find.text(_locked), findsOneWidget);
    });

    testWidgets('a quick look on both clocks stays open', (tester) async {
      final rig = await _lockOn();
      await rig.pump(tester);
      await _steps(tester, _away);
      rig
        ..now = rig.now.add(const Duration(seconds: 5))
        ..uptime += const Duration(seconds: 5);
      await _steps(tester, _back);
      await tester.pumpAndSettle();
      expect(find.text(_locked), findsNothing);
      expect(_title('Today'), findsOneWidget);
    });
  });

  group('#4 #11 the lock fails closed', () {
    testWidgets('an unreadable setting on a start: locked, with Unlock and '
        'Sign out', (tester) async {
      final rig = Rig(token: 'owner-token');
      rig.flaky = FlakyStore(rig.store)..throwOn.add(appLockKey);
      rig.auth.answers.add(DeviceAuthResult.cancelled);
      await rig.pump(tester);
      expect(find.text(_locked), findsOneWidget);
      expect(find.text('Unlock'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
      expect(_title('Today'), findsNothing);

      await tapText(tester, 'Unlock');
      expect(find.text(_locked), findsNothing);
      expect(_title('Today'), findsOneWidget);
    });

    testWidgets('after an unlock the setting is read again: off stays off', (
      tester,
    ) async {
      final rig = Rig(token: 'owner-token');
      final flaky = rig.flaky = FlakyStore(rig.store)..throwOn.add(appLockKey);
      rig.auth.answers.add(DeviceAuthResult.cancelled);
      await rig.pump(tester);
      expect(find.text(_locked), findsOneWidget);
      flaky.throwOn.clear();
      await tapText(tester, 'Unlock');
      expect(_container(tester).read(appLockProvider).enabled, isFalse);
    });

    testWidgets('a stuck read: covered, then after 3 s the lock screen', (
      tester,
    ) async {
      final rig = Rig(token: 'owner-token');
      rig.flaky = FlakyStore(rig.store)..hangOn.add(appLockKey);
      rig.auth.answers.add(DeviceAuthResult.cancelled);
      await rig.pump(tester, settle: false);
      await tester.pump();
      await tester.pump();
      expect(find.text(_locked), findsNothing);
      expect(_title('Today'), findsNothing);

      await tester.pump(lockReadTimeout);
      await tester.pumpAndSettle();
      expect(find.text(_locked), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
    });

    testWidgets('a fresh sign-in with an unreadable setting is not locked', (
      tester,
    ) async {
      final rig = Rig();
      rig.flaky = FlakyStore(rig.store)..throwOn.add(appLockKey);
      rig.adapter.on('POST', _login, 200, authJson());
      await rig.pump(tester);
      await tester.enterText(find.byType(EditableText).first, 'a@b.in');
      await tester.enterText(find.byKey(const ValueKey('password')), 'pw');
      await tapText(tester, 'Sign in');
      expect(_title('Today'), findsOneWidget);
      expect(rig.auth.asked, isEmpty);
    });
  });

  group('#12 deep links, push taps and Back never pass a gate', () {
    testWidgets('locked: router.go, a tapped push and Back keep the lock; '
        'the screen opens after Unlock', (tester) async {
      final rig = await _lockOn();
      rig.auth.answers.add(DeviceAuthResult.cancelled);
      await rig.pump(tester);
      expect(find.text(_locked), findsOneWidget);

      _container(tester).read(appRouterProvider).go(BizRoutes.approvals);
      await tester.pumpAndSettle();
      expect(find.text(_locked), findsOneWidget);
      expect(find.text('Requests'), findsNothing);
      expect(find.text('Requests', skipOffstage: false), findsWidgets);

      rig.push.tap(const PushData(kind: 'approval', link: '/app/activity'));
      await tester.pumpAndSettle();
      expect(find.text(_locked), findsOneWidget);
      expect(find.text('Requests'), findsNothing);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(_locked), findsOneWidget);
      expect(_title('Today'), findsNothing);

      await tapText(tester, 'Unlock');
      expect(find.text(_locked), findsNothing);
    });

    testWidgets('the Terms step: router.go, a tapped push and Back keep it', (
      tester,
    ) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter.on('GET', _me, 200, userJson(needsTerms: true));
      await rig.pump(tester);
      expect(find.text('We’ve updated our Terms'), findsOneWidget);

      _container(tester).read(appRouterProvider).go(BizRoutes.approvals);
      await tester.pumpAndSettle();
      rig.push.tap(const PushData(kind: 'approval', link: '/app/activity'));
      await tester.pumpAndSettle();
      expect(find.text('We’ve updated our Terms'), findsOneWidget);
      expect(find.text('Requests'), findsNothing);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('We’ve updated our Terms'), findsOneWidget);
      expect(_title('Today'), findsNothing);
    });
  });

  group('#15 the app switcher sees a cover while the lock is on', () {
    testWidgets('lock on: covered when not in front, uncovered when back', (
      tester,
    ) async {
      final rig = await _lockOn();
      await rig.pump(tester);
      expect(_privateCover, findsNothing);
      await _steps(tester, [AppLifecycleState.inactive]);
      expect(_privateCover, findsOneWidget);
      await _steps(tester, [AppLifecycleState.resumed]);
      await tester.pumpAndSettle();
      expect(_privateCover, findsNothing);
      expect(_title('Today'), findsOneWidget);
    });

    testWidgets('lock off: no cover', (tester) async {
      final rig = Rig(token: 'owner-token');
      await rig.pump(tester);
      await _steps(tester, [AppLifecycleState.inactive]);
      expect(_privateCover, findsNothing);
      await _steps(tester, [AppLifecycleState.resumed]);
      await tester.pumpAndSettle();
    });
  });

  group('#6 #16 the Terms step is remembered until it is accepted', () {
    testWidgets('due on the last answer, then a cold start offline: the '
        'step shows', (tester) async {
      final first = Rig(token: 'owner-token');
      first.adapter.always['GET $_me'] = (200, userJson(needsTerms: true));
      await first.pump(tester);
      expect(find.text('We’ve updated our Terms'), findsOneWidget);
      expect(await first.store.read(termsDueKey), 'update');

      await tester.pumpWidget(const SizedBox());
      final next = Rig(token: 'owner-token', kv: first.store);
      next.adapter.always['GET $_me'] = (-1, null);
      await next.pump(tester);
      expect(find.text('We’ve updated our Terms'), findsOneWidget);
      expect(_title('Today'), findsNothing);
    });

    testWidgets('never accepted: the first-time wording comes back too', (
      tester,
    ) async {
      final rig = Rig(token: 'owner-token');
      await rig.store.write(termsDueKey, 'first');
      rig.adapter.always['GET $_me'] = (500, {'detail': 'boom'});
      await rig.pump(tester);
      expect(find.text('Please accept our Terms'), findsOneWidget);
    });

    testWidgets('accepting forgets it; a later start offline opens Today', (
      tester,
    ) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter
        ..always['GET $_me'] = (200, userJson(needsTerms: true))
        ..on('POST', _terms, 200, userJson());
      await rig.pump(tester);
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tapText(tester, 'Accept and continue');
      expect(_title('Today'), findsOneWidget);
      expect(await rig.store.read(termsDueKey), isNull);

      await tester.pumpWidget(const SizedBox());
      final next = Rig(token: 'owner-token', kv: rig.store);
      next.adapter.always['GET $_me'] = (-1, null);
      await next.pump(tester);
      expect(_title('Today'), findsOneWidget);
    });

    testWidgets('a `me` that says none due wins over the cached value', (
      tester,
    ) async {
      final rig = Rig(token: 'owner-token');
      await rig.store.write(termsDueKey, 'update');
      await rig.pump(tester);
      expect(_title('Today'), findsOneWidget);
      expect(await rig.store.read(termsDueKey), isNull);
    });

    testWidgets('sign-out forgets it', (tester) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter.always['GET $_me'] = (200, userJson(needsTerms: true));
      await rig.pump(tester);
      await tapText(tester, 'Sign out');
      expect(find.text(_signInTitle), findsOneWidget);
      expect(await rig.store.read(termsDueKey), isNull);
    });
  });

  group('#5 #13 the web-view wipe is marked before it starts', () {
    testWidgets('killed mid-wipe: the next start wipes again', (tester) async {
      final rig = Rig(token: 'owner-token');
      rig.wiper.hang = true;
      await rig.pump(tester);
      await _openSettings(tester);
      await tapText(tester, 'Sign out');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
      await tester.pumpAndSettle();
      expect(rig.wiper.wipes, 1);
      expect(await rig.store.read(webWipeKey), '1');

      await tester.pumpWidget(const SizedBox());
      final next = Rig(kv: rig.store);
      await next.pump(tester);
      expect(next.wiper.wipes, 1);
      expect(await next.store.read(webWipeKey), isNull);
    });
  });

  group('#3 #14 sign out everywhere', () {
    testWidgets('sent to the background while it fails: the channel does '
        'not start in the background; it runs again in front', (tester) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter.on('POST', _logout, -1);
      final held = rig.adapter.hold('POST', _logout);
      await rig.pump(tester);
      await _openSettings(tester);
      await tapText(tester, 'Sign out everywhere');
      await tester.tap(
        find.widgetWithText(FilledButton, 'Sign out everywhere'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      await _steps(tester, _away);
      final tickets = rig.server.ticketCalls;
      held.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(rig.server.ticketCalls, tickets);
      expect(await rig.tokens.read(), 'owner-token');

      await _steps(tester, _back);
      await tester.pumpAndSettle();
      expect(rig.server.ticketCalls, greaterThan(tickets));
      expect(
        find.text('No connection. You are still signed in everywhere.'),
        findsOneWidget,
      );
      // The buttons come back.
      await tapText(tester, 'Sign out');
      expect(find.text('Sign out of this phone?'), findsOneWidget);
    });

    testWidgets('a 401 on another call during it: a clean sign-out with no '
        'server line', (tester) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter.on('POST', _logout, 204);
      final held = rig.adapter.hold('POST', _logout);
      await rig.pump(tester);
      await _openSettings(tester);
      await tapText(tester, 'Sign out everywhere');
      await tester.tap(
        find.widgetWithText(FilledButton, 'Sign out everywhere'),
      );
      await tester.pump();

      rig.adapter.always['GET $_me'] = (401, {'detail': 'Invalid token.'});
      unawaited(_container(tester).read(ownerAccountProvider.notifier).load());
      await tester.pumpAndSettle();
      // The server's 401 ended the session first, with its own line.
      final ended = _container(tester).read(sessionControllerProvider).value;
      expect(ended, isA<SessionSignedOut>());
      expect((ended! as SessionSignedOut).detail, 'Invalid token.');
      held.complete();
      await tester.pumpAndSettle();

      expect(find.text(_signInTitle), findsOneWidget);
      expect(find.text('Invalid token.'), findsNothing);
      expect(await rig.tokens.read(), isNull);
      expect(rig.wiper.wipes, 1);
    });

    testWidgets('the server line still shows when the server ends a session '
        'the owner did not end', (tester) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter.on('GET', _me, 401, {'detail': 'Invalid token.'});
      await rig.pump(tester);
      expect(find.text('Invalid token.'), findsOneWidget);
    });

    testWidgets('the next sign-in clears the "own sign-out" mark', (
      tester,
    ) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter
        ..on('POST', _logout, 204)
        ..on('POST', _login, 200, authJson());
      await rig.pump(tester);
      await _openSettings(tester);
      await tapText(tester, 'Sign out everywhere');
      await tester.tap(
        find.widgetWithText(FilledButton, 'Sign out everywhere'),
      );
      await tester.pumpAndSettle();
      expect(_container(tester).read(ownSignOutProvider), isTrue);

      await tester.enterText(find.byType(EditableText).first, 'a@b.in');
      await tester.enterText(find.byKey(const ValueKey('password')), 'pw');
      await tapText(tester, 'Sign in');
      expect(_title('Today'), findsOneWidget);
      expect(_container(tester).read(ownSignOutProvider), isFalse);
    });
  });
}
