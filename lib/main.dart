import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zinwe_core/zinwe_core.dart';

import 'src/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final environment = await AppEnvironment.load(AppKind.business);
  runApp(
    ProviderScope(
      overrides: [
        appEnvironmentProvider.overrideWithValue(environment),
        // MB6: FCM when this build has a Firebase config (copy-firebase.ps1);
        // without one push reads "unavailable" and the app still runs.
        // Owner approvals arrive data-only: zinwe_core draws them with
        // Approve / Decline that need the phone unlocked, and answers them
        // in a background isolate with the stored owner token.
        pushMessagingProvider.overrideWithValue(FirebasePushMessaging()),
      ],
      child: const ZinweBusinessApp(),
    ),
  );
}
