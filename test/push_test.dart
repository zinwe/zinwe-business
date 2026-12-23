// MB6 in Zinwe Business: push starts with the app, the owner's token goes
// to the server with app "zinwe_business", a data-only approval is drawn
// with Approve / Decline, and sign-out removes only this phone's push row
// (L54, V15). L84(2): the owner's subject comes from the live ready frame.
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show FilledButton;
import 'package:zinwe_business/src/routes.dart';
import 'package:zinwe_core/testing.dart';
import 'package:zinwe_core/zinwe_core.dart';

import 'support.dart';

PushData _approval({required String subject}) => PushData.parse({
  'kind': 'approval',
  'id': 'approval-981',
  'channel': 'approval',
  'title': 'Karan asks for a break',
  'body': '15 min',
  'link': '/app/activity?member=7',
  'subject': subject,
  'approval': jsonEncode({
    'type': 'break',
    'id': 981,
    'actions': ['approve', 'decline'],
  }),
})!;

final String _subjectKey = PushAudience.subjectKey(AppKind.business);

void main() {
  test('requests open the Requests page; every other target opens Team '
      'today until its screen is built', () {
    expect(pushLocation(const ApprovalsTarget(7)), BizRoutes.approvals);
    for (final t in const <PushTarget>[
      HomeTarget(),
      ChatThreadTarget(4),
      AdminChatTarget(7),
      TaskTarget(9),
      TasksTodayTarget(),
      MemberDayTarget(7),
      AlertsTarget(),
    ]) {
      expect(pushLocation(t), BizRoutes.home, reason: '$t');
    }
  });

  testWidgets('signed in: the Business channels are made and the token goes '
      'to the server as zinwe_business', (tester) async {
    final rig = Rig(token: 'owner-token');
    await rig.pump(tester);
    expect(find.text('Today'), findsOneWidget);
    expect({
      for (final c in rig.notify.channels) c.id: c.name,
    }, containsPair('approval', 'Requests'));
    final put = rig.adapter.sent('PUT', '/api/push/device/');
    expect(put, hasLength(1));
    final body = bodyOf(put.single);
    expect((body['app'], body['fcm_token']), ('zinwe_business', 'fcm-1'));
    expect(put.single.headers['Authorization'], 'Token owner-token');
  });

  testWidgets('a data-only approval in front is drawn with Approve / Decline '
      'and a "New request" lock-screen line', (tester) async {
    final rig = Rig(token: 'owner-token');
    await rig.pump(tester);
    rig.push.arrive(_approval(subject: 'o12'));
    await tester.pumpAndSettle();
    final shown = rig.notify.shown.single;
    expect((shown.tag, shown.channel), ('approval-981', 'approval'));
    expect(shown.approval?.workLogId, 981);
    expect(shown.publicTitle, 'New request');
  });

  testWidgets('a1c #13: a data-only approval for another account is drawn '
      'as "Sign in to see this", with no names and no Approve / Decline', (
    tester,
  ) async {
    final rig = Rig(token: 'owner-token');
    await rig.pump(tester);
    rig.push.arrive(_approval(subject: 'm34'));
    await tester.pumpAndSettle();
    final shown = rig.notify.shown.single;
    expect(shown.tag, 'approval-981');
    expect(shown.approval, isNull);
    expect(shown.link, isNull);
    expect(shown.body, 'Sign in to see this.');
    expect('${shown.title} ${shown.body}', isNot(contains('Karan')));
  });

  testWidgets('a1c #13: signed out on this phone, a data-only approval is '
      'drawn hidden too', (tester) async {
    final rig = Rig();
    await rig.pump(tester);
    expect(find.text('Sign in to Zinwe Business'), findsOneWidget);
    rig.push.arrive(_approval(subject: 'o12'));
    await tester.pumpAndSettle();
    final shown = rig.notify.shown.single;
    expect(shown.approval, isNull);
    expect(shown.body, 'Sign in to see this.');
  });

  group('L84(2) owner subject from the ready frame', () {
    testWidgets('the live ready frame names o12: it is kept for push', (
      tester,
    ) async {
      final rig = Rig(token: 'owner-token');
      await rig.pump(tester);
      expect(rig.server.ticketCalls, greaterThanOrEqualTo(1));
      expect(await rig.store.read(_subjectKey), 'o12');
    });

    testWidgets('once o12 is known, an approval for another owner (o99) is '
        'drawn hidden', (tester) async {
      final rig = Rig(token: 'owner-token');
      await rig.pump(tester);
      rig.push.arrive(_approval(subject: 'o99'));
      await tester.pumpAndSettle();
      final shown = rig.notify.shown.single;
      expect(shown.approval, isNull);
      expect(shown.body, 'Sign in to see this.');
    });

    testWidgets('before any ready frame (live off) the token alone is the '
        'check: an owner approval is drawn with its actions', (tester) async {
      final rig = Rig(token: 'owner-token');
      rig.server.enabled = false;
      await rig.pump(tester);
      expect(await rig.store.read(_subjectKey), isNull);
      rig.push.arrive(_approval(subject: 'o99'));
      await tester.pumpAndSettle();
      expect(rig.notify.shown.single.approval?.workLogId, 981);
    });

    testWidgets('a member subject from the channel is never kept', (
      tester,
    ) async {
      final rig = Rig(token: 'owner-token');
      rig.server.subject = 'm34';
      await rig.pump(tester);
      expect(await rig.store.read(_subjectKey), isNull);
    });

    testWidgets('sign-out forgets the subject', (tester) async {
      final rig = Rig(token: 'owner-token');
      await rig.pump(tester);
      expect(await rig.store.read(_subjectKey), 'o12');
      await tapText(tester, 'More');
      await tapText(tester, 'Settings');
      await tapText(tester, 'Sign out');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in to Zinwe Business'), findsOneWidget);
      expect(await rig.store.read(_subjectKey), isNull);
    });
  });

  testWidgets('a tapped request opens the Requests page', (tester) async {
    final rig = Rig(token: 'owner-token')
      ..push = FakePushMessaging(
        initialPush: const PushData(kind: 'approval', link: '/app/activity'),
      );
    await rig.pump(tester);
    expect(find.text('Requests'), findsWidgets);
    expect(find.byTooltip('Back'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
