// MB6 in Zinwe Business: push starts with the app, the owner's token goes
// to the server with app "zinwe_business", a data-only approval is drawn
// with Approve / Decline, and sign-out removes only this phone's push row
// (L54, V15).
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zinwe_api/zinwe_api.dart';
import 'package:zinwe_business/src/app.dart';
import 'package:zinwe_business/src/routes.dart';
import 'package:zinwe_core/testing.dart';
import 'package:zinwe_core/zinwe_core.dart';

/// Answers every request with [answer] and keeps it.
final class _Server implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  (int, Object?) Function(RequestOptions o) answer = (_) => (404, null);

  List<RequestOptions> sent(String method, String path) => [
    for (final r in requests)
      if (r.method == method && r.path == path) r,
  ];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final (status, json) = answer(options);
    return ResponseBody.fromString(
      json == null ? '' : jsonEncode(json),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, Object?> _bodyOf(RequestOptions o) =>
    (o.data is String ? jsonDecode(o.data as String) : o.data)
        as Map<String, Object?>;

final _environment = AppEnvironment.resolve(
  kind: AppKind.business,
  flavorName: 'dev',
  appVersion: '0.1.0',
  buildNumber: '1',
);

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

final class _Rig {
  _Rig({PushData? initial, String? token = 'owner-token'})
    : push = FakePushMessaging(initialPush: initial),
      tokens = MemoryTokenStore(token);

  final FakePushMessaging push;
  final FakeNotifyBridge notify = FakeNotifyBridge();
  final MemoryTokenStore tokens;
  final _Server server = _Server()
    ..answer = (o) => switch ((o.method, o.path)) {
      ('PUT', '/api/push/device/') => (200, {'id': 5}),
      ('DELETE', '/api/push/device/') => (204, null),
      _ => (404, null),
    };

  Future<void> pump(WidgetTester tester) async {
    final http = ZinweHttp(
      baseUrl: _environment.apiBaseUrl,
      identity: _environment.identity,
      scheme: _environment.kind.authScheme,
      readToken: tokens.read,
      retryPolicy: RetryPolicy.none,
      adapter: server,
    );
    addTearDown(http.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appEnvironmentProvider.overrideWithValue(_environment),
          tokenStoreProvider.overrideWithValue(tokens),
          zinweHttpProvider.overrideWithValue(http),
          keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
          pushMessagingProvider.overrideWithValue(push),
          notifyBridgeProvider.overrideWithValue(notify),
          notifyDispatcherHandleProvider.overrideWithValue(null),
        ],
        child: const ZinweBusinessApp(),
      ),
    );
    await tester.pumpAndSettle();
  }
}

void main() {
  test('every target opens Team today until A3 builds its screen', () {
    for (final t in const <PushTarget>[
      HomeTarget(),
      ChatThreadTarget(4),
      AdminChatTarget(7),
      TaskTarget(9),
      TasksTodayTarget(),
      ApprovalsTarget(7),
      MemberDayTarget(7),
      AlertsTarget(),
    ]) {
      expect(pushLocation(t), ZinweRoutes.home, reason: '$t');
    }
  });

  testWidgets('signed in: the Business channels are made and the token goes '
      'to the server as zinwe_business', (tester) async {
    final rig = _Rig();
    await rig.pump(tester);
    expect(find.text("You're signed in"), findsOneWidget);
    expect({
      for (final c in rig.notify.channels) c.id: c.name,
    }, containsPair('approval', 'Requests'));
    final put = rig.server.sent('PUT', '/api/push/device/');
    expect(put, hasLength(1));
    final body = _bodyOf(put.single);
    expect((body['app'], body['fcm_token']), ('zinwe_business', 'fcm-1'));
    expect(put.single.headers['Authorization'], 'Token owner-token');
  });

  testWidgets('a data-only approval in front is drawn with Approve / Decline '
      'and a "New request" lock-screen line', (tester) async {
    final rig = _Rig();
    await rig.pump(tester);
    rig.push.arrive(
      PushData.parse({
        'kind': 'approval',
        'id': 'approval-981',
        'channel': 'approval',
        'title': 'Karan asks for a break',
        'body': '15 min',
        'link': '/app/activity?member=7',
        'subject': 'o12',
        'approval': jsonEncode({
          'type': 'break',
          'id': 981,
          'actions': ['approve', 'decline'],
        }),
      })!,
    );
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
    final rig = _Rig();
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
    final rig = _Rig(token: null);
    await rig.pump(tester);
    expect(find.text('Sign in with your work email'), findsOneWidget);
    rig.push.arrive(_approval(subject: 'o12'));
    await tester.pumpAndSettle();
    final shown = rig.notify.shown.single;
    expect(shown.approval, isNull);
    expect(shown.body, 'Sign in to see this.');
  });

  testWidgets('sign out: DELETE /api/push/device/ for this phone and the FCM '
      'token goes; never /api/auth/logout/ (L54)', (tester) async {
    final rig = _Rig();
    await rig.pump(tester);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in with your work email'), findsOneWidget);
    final del = rig.server.sent('DELETE', '/api/push/device/');
    expect(del, hasLength(1));
    expect(_bodyOf(del.single)['app'], 'zinwe_business');
    expect(rig.server.sent('POST', '/api/auth/logout/'), isEmpty);
    expect(rig.push.deletes, 1);
    expect(await rig.tokens.read(), isNull);
  });

  testWidgets('a tapped push opens Team today', (tester) async {
    final rig = _Rig(
      initial: const PushData(kind: 'task', link: '/app/tasks?task=9'),
    );
    await rig.pump(tester);
    expect(find.text("You're signed in"), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
