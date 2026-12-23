import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zinwe_business/src/app.dart';
import 'package:zinwe_core/testing.dart';
import 'package:zinwe_core/zinwe_core.dart';

final _environment = AppEnvironment.resolve(
  kind: AppKind.business,
  flavorName: 'dev',
  appVersion: '0.1.0',
  buildNumber: '1',
);

Future<void> _pumpApp(
  WidgetTester tester,
  MemoryTokenStore tokens, {
  PushMessaging push = const NoPushMessaging(),
  FakeNotifyBridge? notify,
  Future<void> Function()? serverSignOut,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appEnvironmentProvider.overrideWithValue(_environment),
        tokenStoreProvider.overrideWithValue(tokens),
        serverSignOutProvider.overrideWithValue(serverSignOut ?? () async {}),
        keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        pushMessagingProvider.overrideWithValue(push),
        notifyBridgeProvider.overrideWithValue(notify ?? FakeNotifyBridge()),
        notifyDispatcherHandleProvider.overrideWithValue(null),
      ],
      child: const ZinweBusinessApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('signed out shows the sign-in placeholder', (tester) async {
    await _pumpApp(tester, MemoryTokenStore());

    expect(find.text('Sign in with your work email'), findsOneWidget);
    expect(
      find.text('Zinwe Business Dev · dev.backend.zinwe.io'),
      findsOneWidget,
    );
  });

  testWidgets('a bad email shows an error, a good one the next step', (
    tester,
  ) async {
    await _pumpApp(tester, MemoryTokenStore());

    await tester.enterText(find.byType(EditableText), 'karan');
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(
      find.text('Enter your work email, like name@company.com'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(EditableText), 'karan@acme.in');
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Sign-in arrives in the next build.'), findsOneWidget);
  });

  testWidgets('signed in shows home; sign out returns to sign-in', (
    tester,
  ) async {
    final tokens = MemoryTokenStore('owner-token');
    await _pumpApp(tester, tokens);
    expect(find.text("You're signed in"), findsOneWidget);

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in with your work email'), findsOneWidget);
    expect(await tokens.read(), isNull);
  });
}
