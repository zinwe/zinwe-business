// A3 in Zinwe Business: owner sign-in (MB3), the shell (MB23), Settings
// (MB30), the Terms re-accept and the app lock.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Checkbox, FilledButton;
import 'package:zinwe_business/src/lock/app_lock.dart';
import 'package:zinwe_business/src/owner/owner_sign_in.dart';
import 'package:zinwe_business/src/owner/owner_sign_out.dart';
import 'package:zinwe_business/src/platform/device_auth.dart';
import 'package:zinwe_business/src/platform/outside.dart';
import 'package:zinwe_business/src/shell/biz_shell.dart';
import 'package:zinwe_business/src/ui/parts.dart';
import 'package:zinwe_core/zinwe_core.dart';

import 'support.dart';

const _login = '/api/auth/login/';
const _otpRequest = '/api/auth/login/otp/request/';
const _otpVerify = '/api/auth/login/otp/verify/';
const _me = '/api/auth/me/';
const _terms = '/api/auth/terms/accept/';
const _logout = '/api/auth/logout/';
const _push = '/api/push/device/';
const _settings = '/api/push/settings/';

Finder get _email => find.byType(EditableText).first;
Finder get _password => find.byKey(const ValueKey('password'));

/// The top bar's title (the tab labels repeat it on the bottom bar).
Finder _title(String text) =>
    find.descendant(of: find.byType(BizTopBar), matching: find.text(text));

bool _switchOn(WidgetTester tester, String label) => tester
    .widget<BizSwitchKnob>(
      find.descendant(
        of: find.widgetWithText(SwitchRow, label),
        matching: find.byType(BizSwitchKnob),
      ),
    )
    .on;

Future<void> _openSettings(WidgetTester tester) async {
  await tapText(tester, 'More');
  await tapText(tester, 'Settings');
}

/// The app goes to the background (resumed → inactive → hidden → paused)
/// or comes back, one step at a time as Android reports it.
Future<void> _lifecycle(WidgetTester tester, AppLifecycleState to) async {
  const away = [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ];
  const back = [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ];
  for (final s in to == AppLifecycleState.paused ? away : back) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
  await tester.pumpAndSettle();
}

void main() {
  group('MB3 sign in with a password', () {
    testWidgets('signed out shows the SignIn board', (tester) async {
      await Rig().pump(tester);
      expect(find.text('Sign in to Zinwe Business'), findsOneWidget);
      expect(
        find.text(
          'Use your Zinwe dashboard account. The same email and password '
          'as on the web.',
        ),
        findsOneWidget,
      );
      expect(find.text('Forgot password?'), findsOneWidget);
      expect(find.text('Email me a one-time code'), findsOneWidget);
      expect(find.text('Team member?'), findsOneWidget);
      expect(
        find.text('You stay signed in on this phone until you sign out.'),
        findsOneWidget,
      );
      expect(
        find.text('Zinwe Business Dev · dev.backend.zinwe.io'),
        findsOneWidget,
      );
    });

    testWidgets('empty fields never leave the phone', (tester) async {
      final rig = Rig();
      await rig.pump(tester);
      await tapText(tester, 'Sign in');
      expect(
        find.text('Enter your work email, like name@company.com'),
        findsOneWidget,
      );
      expect(find.text('Enter your password.'), findsOneWidget);
      expect(rig.adapter.sent('POST', _login), isEmpty);
    });

    testWidgets('wrong password → the board error line; right password → '
        'Today, the token kept, no token sent with the sign-in', (
      tester,
    ) async {
      final rig = Rig();
      rig.adapter
        ..on('POST', _login, 400, {
          'non_field_errors': ['Email or password is incorrect.'],
        })
        ..on('POST', _login, 200, authJson());
      await rig.pump(tester);
      await tester.enterText(_email, ' asha@kitecrest.in ');
      await tester.enterText(_password, 'wrong');
      await tapText(tester, 'Sign in');
      expect(find.text(wrongPasswordMessage), findsOneWidget);
      expect(await rig.tokens.read(), isNull);

      await tester.enterText(_password, 'right-one');
      await tapText(tester, 'Sign in');
      expect(_title('Today'), findsOneWidget);
      expect(find.text('Good morning, Asha'), findsOneWidget);
      expect(find.text('Wednesday, 23 December'), findsOneWidget);
      expect(await rig.tokens.read(), 'owner-new');
      final sent = rig.adapter.sent('POST', _login);
      expect(bodyOf(sent.last), {
        'email': 'asha@kitecrest.in',
        'password': 'right-one',
      });
      expect(sent.last.headers['Authorization'], isNull);
    });

    testWidgets('a paused account shows the server line', (tester) async {
      final rig = Rig();
      rig.adapter.on('POST', _login, 403, {
        'code': 'account_paused',
        'detail': 'This account is paused. Write to hello@zinwe.io.',
      });
      await rig.pump(tester);
      await tester.enterText(_email, 'asha@kitecrest.in');
      await tester.enterText(_password, 'pw');
      await tapText(tester, 'Sign in');
      expect(
        find.text('This account is paused. Write to hello@zinwe.io.'),
        findsOneWidget,
      );
    });

    testWidgets('offline says so', (tester) async {
      final rig = Rig();
      rig.adapter.on('POST', _login, -1);
      await rig.pump(tester);
      await tester.enterText(_email, 'asha@kitecrest.in');
      await tester.enterText(_password, 'pw');
      await tapText(tester, 'Sign in');
      expect(
        find.text('No connection. Check your internet and try again.'),
        findsOneWidget,
      );
    });

    testWidgets('the eye shows and hides the password', (tester) async {
      await Rig().pump(tester);
      EditableText field() => tester.widget<EditableText>(
        find.descendant(of: _password, matching: find.byType(EditableText)),
      );
      expect(field().obscureText, isTrue);
      await tester.tap(find.byTooltip('Show password'));
      await tester.pumpAndSettle();
      expect(field().obscureText, isFalse);
    });

    testWidgets('Forgot password and Team member open outside the app', (
      tester,
    ) async {
      final rig = Rig();
      await rig.pump(tester);
      await tapText(tester, 'Forgot password?');
      await tapText(tester, 'Team member?');
      expect(rig.opener.opened, [
        Uri.parse('https://dev.frontend.zinwe.io/forgot-password'),
        memberAppStoreUrl,
      ]);
    });
  });

  group('MB3 sign in with an emailed code', () {
    testWidgets('code sent → wrong code → Send again after the wait → Use my '
        'password keeps the email', (tester) async {
      final rig = Rig();
      rig.adapter
        ..on('POST', _otpRequest, 200, {'detail': 'sent', 'resend_in': 60})
        ..on('POST', _otpVerify, 400, {
          'code': ['That code is incorrect or has expired.'],
        })
        ..on('POST', _otpRequest, 200, {'detail': 'sent', 'resend_in': 60});
      await rig.pump(tester);
      await tester.enterText(_email, 'asha@kitecrest.in');
      await tapText(tester, 'Email me a one-time code');
      expect(find.text('Enter the 6-digit code'), findsOneWidget);
      expect(find.textContaining('asha@kitecrest.in'), findsOneWidget);
      expect(find.text('Send again in 1:00'), findsOneWidget);
      expect(bodyOf(rig.adapter.sent('POST', _otpRequest).single), {
        'email': 'asha@kitecrest.in',
      });

      // Six digits send by themselves.
      await tester.enterText(find.byType(EditableText), '111111');
      await tester.pumpAndSettle();
      expect(
        find.text('That code is incorrect or has expired.'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(EditableText), '12');
      await tapText(tester, 'Sign in');
      expect(
        find.text('Enter the 6-digit code from the email.'),
        findsOneWidget,
      );
      expect(rig.adapter.sent('POST', _otpVerify), hasLength(1));

      rig.now = rig.now.add(const Duration(seconds: 61));
      await tester.pump(const Duration(seconds: 1));
      await tapText(tester, 'Send again');
      expect(rig.adapter.sent('POST', _otpRequest), hasLength(2));

      await tapText(tester, 'Use my password');
      expect(find.text('Email me a one-time code'), findsOneWidget);
      expect(find.text('asha@kitecrest.in'), findsOneWidget);
    });

    testWidgets('the right code signs in', (tester) async {
      final rig = Rig();
      rig.adapter
        ..on('POST', _otpRequest, 200, {'detail': 'sent', 'resend_in': 60})
        ..on('POST', _otpVerify, 200, authJson());
      await rig.pump(tester);
      await tester.enterText(_email, 'asha@kitecrest.in');
      await tapText(tester, 'Email me a one-time code');
      await tester.enterText(find.byType(EditableText), '482913');
      await tester.pumpAndSettle();
      expect(_title('Today'), findsOneWidget);
      expect(await rig.tokens.read(), 'owner-new');
      expect(bodyOf(rig.adapter.sent('POST', _otpVerify).single), {
        'email': 'asha@kitecrest.in',
        'code': '482913',
      });
    });

    testWidgets('a bad email never asks for a code', (tester) async {
      final rig = Rig();
      await rig.pump(tester);
      await tester.enterText(_email, 'asha');
      await tapText(tester, 'Email me a one-time code');
      expect(
        find.text('Enter your work email, like name@company.com'),
        findsOneWidget,
      );
      expect(rig.adapter.sent('POST', _otpRequest), isEmpty);
    });
  });

  group('MB3 terms re-accept', () {
    testWidgets('signed in with old Terms: the step shows, needs the tick, '
        'and accepting opens Today', (tester) async {
      final rig = Rig();
      rig.adapter
        ..on('POST', _login, 200, authJson(needsTerms: true))
        ..on('GET', _me, 200, userJson(needsTerms: true))
        ..on('POST', _terms, 200, userJson());
      await rig.pump(tester);
      await tester.enterText(_email, 'asha@kitecrest.in');
      await tester.enterText(_password, 'pw');
      await tapText(tester, 'Sign in');
      expect(find.text('We’ve updated our Terms'), findsOneWidget);
      expect(_title('Today'), findsNothing);

      await tapText(tester, 'Accept and continue');
      expect(
        find.text('Tick the box to accept the Terms and continue.'),
        findsOneWidget,
      );
      expect(rig.adapter.sent('POST', _terms), isEmpty);

      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tapText(tester, 'Accept and continue');
      expect(bodyOf(rig.adapter.sent('POST', _terms).single), {
        'accept_terms': true,
      });
      expect(_title('Today'), findsOneWidget);
    });

    testWidgets('never accepted: "Please accept our Terms" on a cold start; '
        'Sign out leaves', (tester) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter.on(
        'GET',
        _me,
        200,
        userJson(needsTerms: true, acceptedVersion: null),
      );
      await rig.pump(tester);
      expect(find.text('Please accept our Terms'), findsOneWidget);
      await tapText(tester, 'Sign out');
      expect(find.text('Sign in to Zinwe Business'), findsOneWidget);
      expect(await rig.tokens.read(), isNull);
      expect(rig.adapter.sent('DELETE', _push), hasLength(1));
    });

    testWidgets('a failed accept keeps the step with a line', (tester) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter
        ..on('GET', _me, 200, userJson(needsTerms: true))
        ..on('POST', _terms, -1);
      await rig.pump(tester);
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tapText(tester, 'Accept and continue');
      expect(
        find.text(
          "We couldn't save that just now. Check your connection and try "
          'again.',
        ),
        findsOneWidget,
      );
      expect(find.text('We’ve updated our Terms'), findsOneWidget);
    });

    testWidgets('the legal links open on the website', (tester) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter.on('GET', _me, 200, userJson(needsTerms: true));
      await rig.pump(tester);
      await tester.tapOnText(find.textRange.ofSubstring('Privacy Policy'));
      await tester.pumpAndSettle();
      expect(
        rig.opener.opened.single,
        Uri.parse('https://dev.frontend.zinwe.io/legal/privacy'),
      );
    });
  });

  group('MB23 shell', () {
    testWidgets('five tabs; each has its top-bar title', (tester) async {
      await Rig(token: 'owner-token').pump(tester);
      for (final tab in bizTabs) {
        expect(
          find.descendant(
            of: find.byType(BizShell),
            matching: find.bySemanticsLabel(tab.label),
          ),
          findsWidgets,
          reason: tab.label,
        );
      }
      expect(_title('Today'), findsOneWidget);
      for (final (label, title) in [
        ('Team', 'Team'),
        ('Chat', 'Chat'),
        ('Tasks', 'Tasks'),
        ('More', 'More'),
        ('Home', 'Today'),
      ]) {
        await tester.tap(find.bySemanticsLabel(label).last);
        await tester.pumpAndSettle();
        expect(_title(title), findsOneWidget, reason: label);
      }
    });

    testWidgets('the bell opens Requests; Back returns', (tester) async {
      await Rig(token: 'owner-token').pump(tester);
      await tester.tap(find.byTooltip('Requests'));
      await tester.pumpAndSettle();
      expect(_title('Requests'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(_title('Today'), findsOneWidget);
    });

    testWidgets('+ assigns a task; on Chat it starts a chat', (tester) async {
      await Rig(token: 'owner-token').pump(tester);
      await tester.tap(find.byTooltip('Assign a task'));
      await tester.pumpAndSettle();
      expect(_title('Assign a task'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Chat').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('New chat or group'));
      await tester.pumpAndSettle();
      expect(_title('New chat'), findsOneWidget);
    });

    testWidgets('More: the owner card and Settings', (tester) async {
      final rig = Rig(token: 'owner-token');
      await rig.pump(tester);
      await tapText(tester, 'More');
      expect(find.text('Asha Verma'), findsOneWidget);
      expect(find.text('Owner · Kitecrest Digital'), findsOneWidget);
      await tapText(tester, 'Help and support');
      expect(
        rig.opener.opened.single,
        Uri.parse('https://dev.frontend.zinwe.io/app/help'),
      );
      await tapText(tester, 'Asha Verma');
      expect(_title('Settings'), findsOneWidget);
    });
  });

  group('MB30 settings: notifications', () {
    testWidgets('the board rows from GET /api/push/settings/', (tester) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter.always['GET $_settings'] = (200, pushSettingsJson());
      await rig.pump(tester);
      await _openSettings(tester);
      for (final label in [
        'Break and log-out requests',
        'Chat messages',
        'Tasks',
        'PC alerts',
        'Quiet after working hours',
        'Show message text',
      ]) {
        expect(_switchOn(tester, label), isTrue, reason: label);
      }
      // No `ring` from the server: the owner default (alerts only).
      expect(_switchOn(tester, 'Requests are urgent'), isFalse);
      expect(_switchOn(tester, 'Unlock with fingerprint'), isFalse);
      expect(find.text('Zinwe Business Dev 0.1.0'), findsOneWidget);
    });

    testWidgets('"Requests are urgent" sends quiet.ring and shows the note', (
      tester,
    ) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter
        ..always['GET $_settings'] = (200, pushSettingsJson())
        ..on(
          'PATCH',
          _settings,
          200,
          pushSettingsJson(ring: ['alert', 'approval']),
        );
      await rig.pump(tester);
      await _openSettings(tester);
      const note =
          'Break and log-out requests still ring in quiet hours, because '
          'someone is waiting on you.';
      expect(find.text(note), findsNothing);
      await tapText(tester, 'Requests are urgent');
      expect(bodyOf(rig.adapter.sent('PATCH', _settings).single), {
        'quiet': {
          'ring': ['alert', 'approval'],
        },
      });
      expect(_switchOn(tester, 'Requests are urgent'), isTrue);
      expect(find.text(note), findsOneWidget);
    });

    testWidgets('a server without quiet.ring drops it: the switch goes back '
        'with a line', (tester) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter
        ..always['GET $_settings'] = (200, pushSettingsJson())
        ..on('PATCH', _settings, 200, pushSettingsJson());
      await rig.pump(tester);
      await _openSettings(tester);
      await tapText(tester, 'Requests are urgent');
      expect(_switchOn(tester, 'Requests are urgent'), isFalse);
      expect(
        find.text('Zinwe can’t change this yet. Try again later.'),
        findsOneWidget,
      );
    });

    testWidgets('a kind switch PATCHes only its kind; offline moves it back', (
      tester,
    ) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter
        ..always['GET $_settings'] = (200, pushSettingsJson())
        ..on('PATCH', _settings, 200, {
          ...pushSettingsJson(),
          'kinds': {
            'chat': false,
            'task': true,
            'approval': true,
            'alert': true,
          },
        })
        ..on('PATCH', _settings, -1);
      await rig.pump(tester);
      await _openSettings(tester);
      await tapText(tester, 'Chat messages');
      expect(bodyOf(rig.adapter.sent('PATCH', _settings).first), {
        'kinds': {'chat': false},
      });
      expect(_switchOn(tester, 'Chat messages'), isFalse);

      await tapText(tester, 'Tasks');
      expect(_switchOn(tester, 'Tasks'), isTrue);
      expect(
        find.text('No connection. Your change was not saved.'),
        findsOneWidget,
      );
    });

    testWidgets('quiet hours and message text', (tester) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter
        ..always['GET $_settings'] = (200, pushSettingsJson())
        ..on('PATCH', _settings, 200, pushSettingsJson(mode: 'off'))
        ..on('PATCH', _settings, 200, {
          ...pushSettingsJson(mode: 'off'),
          'preview': false,
        });
      await rig.pump(tester);
      await _openSettings(tester);
      await tapText(tester, 'Quiet after working hours');
      await tapText(tester, 'Show message text');
      final bodies = rig.adapter.sent('PATCH', _settings).map(bodyOf).toList();
      expect(bodies, [
        {
          'quiet': {'mode': 'off'},
        },
        {'preview': false},
      ]);
      expect(_switchOn(tester, 'Quiet after working hours'), isFalse);
      expect(_switchOn(tester, 'Show message text'), isFalse);
    });

    testWidgets('a failed load offers a retry', (tester) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter
        ..on('GET', _settings, 500, {'detail': 'boom'})
        ..on('GET', _settings, 200, pushSettingsJson());
      await rig.pump(tester);
      await _openSettings(tester);
      await tapText(tester, 'Couldn’t load your settings. Tap to try again.');
      expect(find.widgetWithText(SwitchRow, 'Chat messages'), findsOneWidget);
    });

    testWidgets('web rows open the dashboard pages', (tester) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter.always['GET $_settings'] = (200, pushSettingsJson());
      await rig.pump(tester);
      await _openSettings(tester);
      await tapText(tester, 'Working hours');
      await tapText(tester, 'Change password');
      await tapText(tester, 'Send feedback');
      expect(rig.opener.opened.map((u) => u.path), [
        '/app/rules',
        '/app/settings/password',
        '/app/feedback',
      ]);
    });
  });

  group('MB30 sign out (V15)', () {
    testWidgets('Sign out asks first; "Stay signed in" keeps everything', (
      tester,
    ) async {
      final rig = Rig(token: 'owner-token');
      await rig.pump(tester);
      await _openSettings(tester);
      await tapText(tester, 'Sign out');
      expect(find.text('Sign out of this phone?'), findsOneWidget);
      await tapText(tester, 'Stay signed in');
      expect(await rig.tokens.read(), 'owner-token');
      expect(rig.adapter.sent('DELETE', _push), isEmpty);
    });

    testWidgets('Sign out: DELETE this phone\'s push row, forget the token, '
        'clear the web view; never /api/auth/logout/', (tester) async {
      final rig = Rig(token: 'owner-token');
      await rig.pump(tester);
      await _openSettings(tester);
      await tapText(tester, 'Sign out');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in to Zinwe Business'), findsOneWidget);
      final del = rig.adapter.sent('DELETE', _push);
      expect(del, hasLength(1));
      expect(bodyOf(del.single)['app'], 'zinwe_business');
      expect(rig.adapter.sent('POST', _logout), isEmpty);
      expect(await rig.tokens.read(), isNull);
      expect(rig.wiper.wipes, 1);
      expect(await rig.store.read(webWipeKey), isNull);
    });

    testWidgets('Sign out everywhere: the V15 line, then /api/auth/logout/ '
        'and the local sign-out', (tester) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter.on('POST', _logout, 204);
      await rig.pump(tester);
      await _openSettings(tester);
      await tapText(tester, 'Sign out everywhere');
      expect(
        find.text(
          'This signs you out of Zinwe on every phone and browser. Team '
          'members and their PCs are not affected.',
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.widgetWithText(FilledButton, 'Sign out everywhere'),
      );
      await tester.pumpAndSettle();
      expect(rig.adapter.sent('POST', _logout), hasLength(1));
      expect(
        rig.adapter.sent('POST', _logout).single.headers['Authorization'],
        'Token owner-token',
      );
      expect(find.text('Sign in to Zinwe Business'), findsOneWidget);
      expect(await rig.tokens.read(), isNull);
      expect(rig.wiper.wipes, 1);

      // The live channel runs again after the next sign-in.
      final tickets = rig.server.ticketCalls;
      rig.adapter.on('POST', _login, 200, authJson());
      await tester.enterText(_email, 'asha@kitecrest.in');
      await tester.enterText(_password, 'pw');
      await tapText(tester, 'Sign in');
      expect(_title('Today'), findsOneWidget);
      expect(rig.server.ticketCalls, greaterThan(tickets));
    });

    testWidgets('Sign out everywhere offline: still signed in, with a line', (
      tester,
    ) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter.on('POST', _logout, -1);
      await rig.pump(tester);
      await _openSettings(tester);
      await tapText(tester, 'Sign out everywhere');
      await tester.tap(
        find.widgetWithText(FilledButton, 'Sign out everywhere'),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('No connection. You are still signed in everywhere.'),
        findsOneWidget,
      );
      expect(await rig.tokens.read(), 'owner-token');
      expect(rig.wiper.wipes, 0);
    });

    testWidgets('a web-view clear that fails is marked and done at the next '
        'start', (tester) async {
      final rig = Rig(token: 'owner-token');
      rig.wiper.fail = true;
      await rig.pump(tester);
      await _openSettings(tester);
      await tapText(tester, 'Sign out');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
      await tester.pumpAndSettle();
      expect(await rig.store.read(webWipeKey), '1');

      await tester.pumpWidget(const SizedBox());
      final next = Rig(kv: rig.store);
      await next.pump(tester);
      expect(next.wiper.wipes, 1);
      expect(await next.store.read(webWipeKey), isNull);
    });

    testWidgets('the server ending the session clears the web view too', (
      tester,
    ) async {
      final rig = Rig(token: 'owner-token');
      rig.adapter.on('GET', _me, 401, {'detail': 'Invalid token.'});
      await rig.pump(tester);
      expect(find.text('Sign in to Zinwe Business'), findsOneWidget);
      expect(rig.wiper.wipes, 1);
    });
  });

  group('MB3 / MB30 app lock', () {
    testWidgets('turning it on asks for the fingerprint once and keeps it', (
      tester,
    ) async {
      final rig = Rig(token: 'owner-token');
      await rig.pump(tester);
      await _openSettings(tester);
      await tapText(tester, 'Unlock with fingerprint');
      expect(rig.auth.asked, ['Turn on the app lock']);
      expect(_switchOn(tester, 'Unlock with fingerprint'), isTrue);
      expect(await rig.store.read(appLockKey), '1');

      await tapText(tester, 'Unlock with fingerprint');
      expect(_switchOn(tester, 'Unlock with fingerprint'), isFalse);
      expect(await rig.store.read(appLockKey), isNull);
    });

    testWidgets('a cancelled check leaves it off', (tester) async {
      final rig = Rig(token: 'owner-token');
      rig.auth.answers.add(DeviceAuthResult.cancelled);
      await rig.pump(tester);
      await _openSettings(tester);
      await tapText(tester, 'Unlock with fingerprint');
      expect(_switchOn(tester, 'Unlock with fingerprint'), isFalse);
      expect(await rig.store.read(appLockKey), isNull);
    });

    testWidgets('no fingerprint or screen lock on the phone: it says so', (
      tester,
    ) async {
      final rig = Rig(token: 'owner-token');
      rig.auth.isAvailable = false;
      await rig.pump(tester);
      await _openSettings(tester);
      await tapText(tester, 'Unlock with fingerprint');
      expect(find.text(notSetUpMessage), findsOneWidget);
      expect(rig.auth.asked, isEmpty);
      expect(_switchOn(tester, 'Unlock with fingerprint'), isFalse);
    });

    testWidgets('on: the app opens locked and asks by itself; a cancel '
        'stays locked; Unlock opens it', (tester) async {
      final kv = MemoryKeyValueStore();
      await kv.write(appLockKey, '1');
      final rig = Rig(token: 'owner-token', kv: kv);
      rig.auth.answers.add(DeviceAuthResult.cancelled);
      await rig.pump(tester);
      expect(find.text('Zinwe Business is locked'), findsOneWidget);
      expect(rig.auth.asked, ['Unlock Zinwe Business']);
      expect(_title('Today'), findsNothing);

      await tapText(tester, 'Unlock');
      expect(rig.auth.asked, hasLength(2));
      expect(find.text('Zinwe Business is locked'), findsNothing);
      expect(_title('Today'), findsOneWidget);
    });

    testWidgets('back after 30 s away: locked again; a quick look is not', (
      tester,
    ) async {
      final kv = MemoryKeyValueStore();
      await kv.write(appLockKey, '1');
      final rig = Rig(token: 'owner-token', kv: kv);
      await rig.pump(tester);
      expect(_title('Today'), findsOneWidget);

      await _lifecycle(tester, AppLifecycleState.paused);
      rig.now = rig.now.add(const Duration(seconds: 10));
      await _lifecycle(tester, AppLifecycleState.resumed);
      expect(_title('Today'), findsOneWidget);

      rig.auth.answers.add(DeviceAuthResult.cancelled);
      await _lifecycle(tester, AppLifecycleState.paused);
      rig.now = rig.now.add(relockAfter);
      await _lifecycle(tester, AppLifecycleState.resumed);
      expect(find.text('Zinwe Business is locked'), findsOneWidget);
    });

    testWidgets('too many tries: the lock screen says how to go on', (
      tester,
    ) async {
      final kv = MemoryKeyValueStore();
      await kv.write(appLockKey, '1');
      final rig = Rig(token: 'owner-token', kv: kv);
      rig.auth.answers.add(DeviceAuthResult.lockedOut);
      await rig.pump(tester);
      expect(
        find.text(
          'Too many tries. Unlock your phone with its PIN, then try again.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('Sign out from the lock screen forgets the lock', (
      tester,
    ) async {
      final kv = MemoryKeyValueStore();
      await kv.write(appLockKey, '1');
      final rig = Rig(token: 'owner-token', kv: kv);
      rig.auth.answers.add(DeviceAuthResult.cancelled);
      await rig.pump(tester);
      await tapText(tester, 'Sign out');
      expect(find.text('Sign in to Zinwe Business'), findsOneWidget);
      expect(await kv.read(appLockKey), isNull);
    });

    testWidgets('a fresh sign-in is not locked', (tester) async {
      final rig = Rig();
      rig.adapter.on('POST', _login, 200, authJson());
      await rig.pump(tester);
      await tester.enterText(_email, 'asha@kitecrest.in');
      await tester.enterText(_password, 'pw');
      await tapText(tester, 'Sign in');
      expect(_title('Today'), findsOneWidget);
      expect(rig.auth.asked, isEmpty);
    });
  });
}
