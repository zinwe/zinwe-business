import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zinwe_core/zinwe_core.dart';
import 'package:zinwe_ui/zinwe_ui.dart';

import 'lock/app_lock.dart';
import 'owner/owner_account.dart';
import 'owner/owner_sign_out.dart';
import 'owner/owner_subject.dart';
import 'router.dart';
import 'routes.dart';
import 'screens/lock_screen.dart';
import 'screens/terms_screen.dart';

/// Zinwe Business, the owner and manager app.
class ZinweBusinessApp extends ConsumerWidget {
  const ZinweBusinessApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final environment = ref.watch(appEnvironmentProvider);
    final router = ref.watch(appRouterProvider);
    // V15: the web view is cleared whenever the session ends.
    ref
      ..watch(webDataCleanupProvider)
      // L84(2): the owner's subject comes from the live `ready` frame.
      ..watch(ownerSubjectProvider);
    // The live channel runs while signed in (and tells this app who it
    // serves); paused in the background.
    return LiveLifecycle(
      // MB6: push runs while the app does; a tapped notification opens its
      // screen once the session gate lets the owner in.
      child: PushHost(
        onOpen: (target) => router.go(pushLocation(target)),
        child: MaterialApp.router(
          title: environment.displayName,
          theme: ZinweTheme.light(),
          debugShowCheckedModeBanner: false,
          routerConfig: router,
          builder: (context, child) =>
              OwnerGates(child: child ?? const SizedBox.shrink()),
        ),
      ),
    );
  }
}

/// MB3's two steps that sit over every signed-in screen: the app lock and
/// the Terms re-accept. The screens under them stay built (and keep their
/// place) but hidden, without tickers.
class OwnerGates extends ConsumerStatefulWidget {
  const OwnerGates({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<OwnerGates> createState() => _OwnerGatesState();
}

enum _Gate { none, blank, lock, terms }

class _OwnerGatesState extends ConsumerState<OwnerGates> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => ref.read(appLockProvider.notifier).hidden(),
      onShow: () => ref.read(appLockProvider.notifier).shown(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider).value;
    final lock = ref.watch(appLockProvider);
    final needsTerms = ref.watch(
      ownerAccountProvider.select((a) => a.needsTerms),
    );
    final gate = session is! SessionSignedIn
        ? _Gate.none
        : !lock.loaded
        ? _Gate.blank
        : lock.covering
        ? _Gate.lock
        : needsTerms
        ? _Gate.terms
        : _Gate.none;
    if (gate == _Gate.none) return widget.child;
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(child: TickerMode(enabled: false, child: widget.child)),
        switch (gate) {
          _Gate.lock => const _Cover(key: ValueKey(_Gate.lock), LockScreen()),
          _Gate.terms => const _Cover(
            key: ValueKey(_Gate.terms),
            TermsScreen(),
          ),
          _ => const ColoredBox(color: ZinweColors.surface),
        },
      ],
    );
  }
}

/// A gate screen on its own navigator: it sits above the router's one,
/// and text fields, tooltips and sheets need a navigator and an overlay.
class _Cover extends StatelessWidget {
  const _Cover(this.screen, {super.key});

  final Widget screen;

  @override
  Widget build(BuildContext context) => Navigator(
    pages: [MaterialPage<void>(child: screen)],
    onDidRemovePage: (_) {},
  );
}
