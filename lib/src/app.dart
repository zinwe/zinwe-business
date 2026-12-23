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

  /// Whether the app is in front ([AppLifecycleState.resumed]). Not in
  /// front, with the lock on, the screens are covered, so the app switcher's
  /// picture of the app shows no team, chat or requests (review wave 16
  /// #15). Unknown (a test, the first frame) counts as in front.
  bool _inFront = true;

  @override
  void initState() {
    super.initState();
    final now = WidgetsBinding.instance.lifecycleState;
    _inFront = now == null || now == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(
      onHide: () => ref.read(appLockProvider.notifier).hidden(),
      onShow: () => ref.read(appLockProvider.notifier).shown(),
      onStateChange: (state) {
        final front = state == AppLifecycleState.resumed;
        if (front != _inFront && mounted) setState(() => _inFront = front);
      },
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
    final terms = ref.watch(
      ownerAccountProvider.select((a) => (a.termsKnown, a.needsTerms)),
    );
    final signedIn = session is SessionSignedIn;
    final gate = !signedIn
        ? _Gate.none
        : !lock.loaded || !terms.$1
        ? _Gate.blank
        : lock.covering
        ? _Gate.lock
        : terms.$2
        ? _Gate.terms
        : _Gate.none;
    final private = signedIn && lock.enabled && !_inFront;
    // One shape for every gate, so the router's screens keep their state
    // while a gate opens and closes. Deep links, push taps and Back all
    // act on the router underneath; it stays offstage until the gate is
    // passed.
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: gate != _Gate.none,
          child: TickerMode(enabled: gate == _Gate.none, child: widget.child),
        ),
        switch (gate) {
          _Gate.none => const SizedBox.shrink(key: ValueKey(_Gate.none)),
          _Gate.lock => const _Cover(key: ValueKey(_Gate.lock), LockScreen()),
          _Gate.terms => const _Cover(
            key: ValueKey(_Gate.terms),
            TermsScreen(),
          ),
          _Gate.blank => const ColoredBox(
            key: ValueKey(_Gate.blank),
            color: ZinweColors.surface,
          ),
        },
        if (private)
          const ColoredBox(
            key: ValueKey('private'),
            color: ZinweColors.surface,
          ),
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
