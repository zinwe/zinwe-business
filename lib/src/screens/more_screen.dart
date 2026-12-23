import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zinwe_core/zinwe_core.dart';
import 'package:zinwe_ui/zinwe_ui.dart';

import '../owner/owner_account.dart';
import '../platform/outside.dart';
import '../routes.dart';
import '../ui/parts.dart';

/// The More tab, as far as A3 needs it (board "More"): the profile card and
/// Settings open MB30, Requests opens the bell's page. The web dashboard
/// rows (Rules, Reports, Plans, Billing), Day board and Notes are MB29.
class MoreTab extends ConsumerWidget {
  const MoreTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final env = ref.watch(appEnvironmentProvider);
    return BizPage(
      children: [
        ProfileCard(onTap: () => context.push(BizRoutes.settings)),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionCaption('In the app'),
            RowsCard(
              children: [
                LinkRow(
                  label: 'Requests',
                  subtitle: 'Break and log-out requests',
                  icon: Icons.notifications_none,
                  onTap: () => context.push(BizRoutes.approvals),
                ),
              ],
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionCaption('App'),
            RowsCard(
              children: [
                LinkRow(
                  label: 'Settings',
                  subtitle: 'Notifications, profile and sign out',
                  icon: Icons.settings_outlined,
                  onTap: () => context.push(BizRoutes.settings),
                ),
                LinkRow(
                  label: 'Help and support',
                  subtitle: 'We usually reply within a working day',
                  icon: Icons.help_outline,
                  external: true,
                  onTap: () => unawaited(
                    ref.read(linkOpenerProvider).open(env.webPage('/app/help')),
                  ),
                ),
              ],
            ),
          ],
        ),
        const VersionLine(),
      ],
    );
  }
}

/// The owner's card (More and Settings boards): avatar, name, "Owner ·
/// company", email.
class ProfileCard extends ConsumerWidget {
  const ProfileCard({this.onTap, this.trailing, super.key});

  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(ownerAccountProvider).account;
    final name = account?.displayName ?? '';
    final company = account?.companyName;
    final role = company == null || company.isEmpty
        ? 'Owner'
        : 'Owner · $company';
    final trailing = this.trailing;
    return Semantics(
      button: onTap != null,
      label: '$name, $role',
      child: Material(
        color: ZinweColors.surface,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: ZinweColors.line),
          borderRadius: BorderRadius.circular(ZinweRadii.sheet),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                InitialsAvatar(name: name, size: 56),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ZinweType.heading,
                      ),
                      Text(
                        role,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ZinweType.small.copyWith(
                          fontSize: 13,
                          color: ZinweColors.ink2,
                        ),
                      ),
                      if (account != null)
                        Text(
                          account.email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ZinweType.small,
                        ),
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  trailing,
                ] else if (onTap != null)
                  const Icon(
                    Icons.chevron_right,
                    size: 20,
                    color: ZinweColors.muted,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Zinwe Business 2.0.0" (dev builds add "Dev").
class VersionLine extends ConsumerWidget {
  const VersionLine({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final env = ref.watch(appEnvironmentProvider);
    return Center(
      child: Text(
        '${env.displayName} ${env.appVersion}',
        style: ZinweType.mono.copyWith(fontSize: 12, color: ZinweColors.muted),
      ),
    );
  }
}
