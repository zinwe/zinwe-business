import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zinwe_core/zinwe_core.dart';
import 'package:zinwe_ui/zinwe_ui.dart';

/// A0 placeholder for the signed-in home. "Team today" comes in A3.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: SafeArea(
        child: ZinweEmptyState(
          icon: Icons.check_circle_outline,
          title: "You're signed in",
          message: 'Your team, approvals and alerts will show up here.',
          actionLabel: 'Sign out',
          onAction: () =>
              unawaited(ref.read(sessionControllerProvider.notifier).signOut()),
        ),
      ),
    );
  }
}
