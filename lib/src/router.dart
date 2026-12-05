import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:zinwe_core/zinwe_core.dart';

import 'screens/home_screen.dart';
import 'screens/sign_in_screen.dart';
import 'screens/splash_screen.dart';

/// The Business app's routes on top of the shared session redirect.
final appRouterProvider = Provider<GoRouter>(
  (ref) => createZinweRouter(
    ref,
    splashBuilder: (_, _) => const SplashScreen(),
    signInBuilder: (_, _) => const SignInScreen(),
    signedInRoutes: [
      GoRoute(path: ZinweRoutes.home, builder: (_, _) => const HomeScreen()),
    ],
  ),
);
