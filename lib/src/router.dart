import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zinwe_core/zinwe_core.dart';

import 'routes.dart';
import 'screens/more_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/sign_in_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/tabs.dart';
import 'shell/biz_shell.dart';

/// The Business app's routes on top of the shared session redirect (MB23):
/// five tabs under one bottom bar, and the pages that open above it.
final appRouterProvider = Provider<GoRouter>(
  (ref) => createZinweRouter(
    ref,
    splashBuilder: (_, _) => const SplashScreen(),
    signInBuilder: (_, _) => const SignInScreen(),
    signedInRoutes: [
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => BizShell(shell: shell),
        branches: [
          _branch(BizRoutes.home, const HomeTab()),
          _branch(BizRoutes.team, const TeamTab()),
          _branch(BizRoutes.chats, const ChatTab()),
          _branch(BizRoutes.tasks, const TasksTab()),
          _branch(BizRoutes.more, const MoreTab()),
        ],
      ),
      GoRoute(
        path: BizRoutes.approvals,
        builder: (_, _) => const ComingPage(
          title: 'Requests',
          icon: Icons.notifications_none,
          message:
              'Break and log-out requests from your team arrive here in the '
              'next build. Until then, answer them from the notification.',
        ),
      ),
      GoRoute(
        path: BizRoutes.newTask,
        builder: (_, _) => const ComingPage(
          title: 'Assign a task',
          icon: Icons.add_task,
          message:
              'Giving a task to someone on your team arrives in the next '
              'build.',
        ),
      ),
      GoRoute(
        path: BizRoutes.newChat,
        builder: (_, _) => const ComingPage(
          title: 'New chat',
          icon: Icons.chat_bubble_outline,
          message: 'Starting a chat or a group arrives in the next build.',
        ),
      ),
      GoRoute(
        path: BizRoutes.settings,
        builder: (_, _) => const SettingsScreen(),
      ),
    ],
  ),
);

StatefulShellBranch _branch(String path, Widget screen) => StatefulShellBranch(
  routes: [GoRoute(path: path, builder: (_, _) => screen)],
);
