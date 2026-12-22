import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zinwe_core/zinwe_core.dart';
import 'package:zinwe_ui/zinwe_ui.dart';

import 'router.dart';
import 'routes.dart';

/// Zinwe Business, the owner and manager app.
class ZinweBusinessApp extends ConsumerWidget {
  const ZinweBusinessApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final environment = ref.watch(appEnvironmentProvider);
    final router = ref.watch(appRouterProvider);
    // MB6: push runs while the app does; a tapped notification opens its
    // screen once the session gate lets the owner in.
    return PushHost(
      onOpen: (target) => router.go(pushLocation(target)),
      child: MaterialApp.router(
        title: environment.displayName,
        theme: ZinweTheme.light(),
        debugShowCheckedModeBanner: false,
        routerConfig: router,
      ),
    );
  }
}
