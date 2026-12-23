import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zinwe_api/zinwe_api.dart';
import 'package:zinwe_core/zinwe_core.dart';
import 'package:zinwe_ui/zinwe_ui.dart';

import '../lock/app_lock.dart';
import '../owner/owner_sign_out.dart';
import '../owner/push_settings.dart';
import '../platform/outside.dart';
import '../ui/parts.dart';
import 'more_screen.dart';

/// MB30 Settings (board "Settings", opened from More): the owner's card,
/// notification switches (with "Requests are urgent" = `quiet.ring`), quiet
/// hours, the fingerprint lock, help, and the two sign-outs of V15.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _signingOut = false;
  String? _signOutError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(ownerPushSettingsProvider.notifier).load());
    });
  }

  void _open(String path) {
    final env = ref.read(appEnvironmentProvider);
    unawaited(ref.read(linkOpenerProvider).open(env.webPage(path)));
  }

  Future<void> _signOutHere() async {
    final ok = await _confirm(
      title: 'Sign out of this phone?',
      body:
          'You stop getting requests and messages on this phone until you '
          'sign in again.',
      action: 'Sign out',
    );
    if (!ok || !mounted) return;
    setState(() {
      _signingOut = true;
      _signOutError = null;
    });
    try {
      await ref.read(ownerSignOutProvider).here();
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  Future<void> _signOutEverywhere() async {
    final ok = await _confirm(
      title: 'Sign out everywhere?',
      // V15's line, then the board's second sentence.
      body:
          'This signs you out of Zinwe on every phone and browser. Team '
          'members and their PCs are not affected.',
      action: 'Sign out everywhere',
    );
    if (!ok || !mounted) return;
    setState(() {
      _signingOut = true;
      _signOutError = null;
    });
    String? error;
    try {
      await ref.read(ownerSignOutProvider).everywhere();
    } on ApiError catch (e) {
      error = e.problem == ApiProblem.offline
          ? 'No connection. You are still signed in everywhere.'
          : _everywhereFailed;
    } on Object {
      // Not an API answer (a bug, a platform error): the buttons must
      // still come back (review wave 16 #3).
      error = _everywhereFailed;
    } finally {
      if (mounted) {
        setState(() {
          _signingOut = false;
          _signOutError = error;
        });
      }
    }
  }

  static const String _everywhereFailed =
      'Couldn’t sign out everywhere. Try again in a minute.';

  Future<bool> _confirm({
    required String title,
    required String body,
    required String action,
  }) async {
    final answer = await showZinweSheet<bool>(
      context: context,
      title: title,
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(body, style: ZinweType.body.copyWith(fontSize: 15)),
          const SizedBox(height: 20),
          SizedBox(
            height: 50,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: ZinweColors.danger,
                foregroundColor: ZinweColors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(ZinweRadii.button),
                ),
              ),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(action),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 48,
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Stay signed in'),
            ),
          ),
        ],
      ),
    );
    return answer ?? false;
  }

  void _devices() => unawaited(
    showZinweSheet<void>(
      context: context,
      title: 'Signed-in devices',
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'This phone and the web dashboard use the same sign-in. To end '
            'it on every phone and browser, use Sign out everywhere. To '
            'stop someone who knows your password, change it on the web.',
            style: ZinweType.body.copyWith(fontSize: 15),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 48,
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final env = ref.watch(appEnvironmentProvider);
    final lock = ref.watch(appLockProvider);
    return Scaffold(
      backgroundColor: ZinweColors.surface,
      appBar: const BizTopBar(title: 'Settings', leading: BizBackButton()),
      body: BizPage(
        children: [
          ProfileCard(
            trailing: SizedBox(
              height: 36,
              child: OutlinedButton(
                onPressed: () => _open('/app/settings/company'),
                child: const Text('Edit'),
              ),
            ),
          ),
          const _Notifications(),
          _Section(
            caption: 'Security',
            rows: [
              SwitchRow(
                label: 'Unlock with fingerprint',
                subtitle: 'Ask each time the app opens',
                value: lock.enabled,
                onChanged: lock.checking
                    ? null
                    : (on) => unawaited(
                        ref.read(appLockProvider.notifier).setEnabled(on),
                      ),
              ),
              LinkRow(
                label: 'Signed-in devices',
                value: 'This phone and the web',
                onTap: _devices,
              ),
              LinkRow(
                label: 'Change password',
                value: 'On the web',
                external: true,
                onTap: () => _open('/app/settings/password'),
              ),
            ],
            note: lock.message == null ? null : _Line(lock.message!),
          ),
          _Section(
            caption: 'Help',
            rows: [
              LinkRow(
                label: 'Send feedback',
                external: true,
                onTap: () => _open('/app/feedback'),
              ),
              LinkRow(
                label: 'Report a bug',
                subtitle: 'Opens feedback on the web',
                external: true,
                onTap: () => _open('/app/feedback'),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: _signingOut
                      ? null
                      : () => unawaited(_signOutHere()),
                  icon: const Icon(Icons.logout, size: 18),
                  label: const Text('Sign out'),
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 48,
                child: TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: ZinweColors.danger,
                  ),
                  onPressed: _signingOut
                      ? null
                      : () => unawaited(_signOutEverywhere()),
                  child: const Text('Sign out everywhere'),
                ),
              ),
              if (_signOutError != null) _Line(_signOutError!),
            ],
          ),
          Center(
            child: Text(
              '${env.displayName} ${env.appVersion}',
              style: ZinweType.mono.copyWith(
                fontSize: 12,
                color: ZinweColors.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// NOTIFICATIONS and QUIET HOURS: the owner's push settings.
class _Notifications extends ConsumerWidget {
  const _Notifications();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(ownerPushSettingsProvider);
    final c = ref.read(ownerPushSettingsProvider.notifier);
    final s = view.settings;
    if (s == null) {
      return _Section(
        caption: 'Notifications',
        rows: [
          SizedBox(
            height: 60,
            child: Center(
              child: view.failed
                  ? TextButton(
                      onPressed: () => unawaited(c.load()),
                      child: Text(
                        view.offline
                            ? 'No connection. Tap to try again.'
                            : 'Couldn’t load your settings. Tap to try again.',
                      ),
                    )
                  : const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
            ),
          ),
        ],
      );
    }
    final start = s.quietStart;
    final end = s.quietEnd;
    final quietLine = s.quietMode == 'custom' && start != null && end != null
        ? 'No sound from ${clockLabel(start)} to ${clockLabel(end)}'
        : 'No sound outside your working hours';
    final message = view.message;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(
          caption: 'Notifications',
          rows: [
            SwitchRow(
              label: 'Break and log-out requests',
              subtitle: 'Approve or decline from the notification',
              value: s.approval,
              onChanged: (on) => unawaited(c.setKind('approval', on)),
            ),
            SwitchRow(
              label: 'Requests are urgent',
              subtitle: 'They ring even in quiet hours',
              value: s.urgent,
              onChanged: (on) => unawaited(c.setUrgent(on)),
            ),
            SwitchRow(
              label: 'Chat messages',
              subtitle: 'Mute single chats from the chat itself',
              value: s.chat,
              onChanged: (on) => unawaited(c.setKind('chat', on)),
            ),
            SwitchRow(
              label: 'Tasks',
              subtitle: 'Done, needs help, can’t do it, late',
              value: s.task,
              onChanged: (on) => unawaited(c.setKind('task', on)),
            ),
            SwitchRow(
              label: 'PC alerts',
              subtitle: 'Blocked USB, blocked sites, PCs offline',
              value: s.alert,
              onChanged: (on) => unawaited(c.setKind('alert', on)),
            ),
          ],
          note: !s.enabled
              ? const _Line(
                  'Notifications are not set up on this Zinwe server yet. '
                  'Your choices are kept for when they are.',
                  muted: true,
                )
              : message == null
              ? null
              : _Line(message),
        ),
        const SizedBox(height: 16),
        _Section(
          caption: 'Quiet hours',
          rows: [
            SwitchRow(
              label: 'Quiet after working hours',
              subtitle: quietLine,
              value: s.quiet,
              onChanged: (on) => unawaited(c.setQuiet(on)),
            ),
            LinkRow(
              label: 'Working hours',
              value: 'On the web',
              external: true,
              onTap: () {
                final env = ref.read(appEnvironmentProvider);
                unawaited(
                  ref.read(linkOpenerProvider).open(env.webPage('/app/rules')),
                );
              },
            ),
            SwitchRow(
              label: 'Show message text',
              subtitle: 'Off: notifications say only who wrote',
              value: s.preview,
              onChanged: (on) => unawaited(c.setPreview(on)),
            ),
          ],
        ),
        if (s.urgent && s.quiet && s.approval) ...[
          const SizedBox(height: 12),
          const UrgentNote(),
        ],
      ],
    );
  }
}

/// "Break and log-out requests still ring in quiet hours, because someone
/// is waiting on you." (Settings board, shown while it is true).
class UrgentNote extends StatelessWidget {
  const UrgentNote({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: const Color(0xFFFDEBDC),
      borderRadius: BorderRadius.circular(ZinweRadii.card),
    ),
    child: Text(
      'Break and log-out requests still ring in quiet hours, because someone '
      'is waiting on you.',
      style: ZinweType.small.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: const Color(0xFF8A3A04),
        height: 18 / 13,
      ),
    ),
  );
}

/// "18:30" → "6:30 PM". Anything else is shown as it came.
String clockLabel(String hhmm) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(hhmm);
  if (m == null) return hhmm;
  final h = int.parse(m.group(1)!);
  if (h > 23) return hhmm;
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${m.group(2)} ${h < 12 ? 'AM' : 'PM'}';
}

class _Section extends StatelessWidget {
  const _Section({required this.caption, required this.rows, this.note});

  final String caption;
  final List<Widget> rows;
  final Widget? note;

  @override
  Widget build(BuildContext context) {
    final note = this.note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCaption(caption),
        RowsCard(children: rows),
        ?note,
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.text, {this.muted = false});

  final String text;
  final bool muted;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, left: 4, right: 4),
    child: Semantics(
      liveRegion: true,
      child: Text(
        text,
        style: ZinweType.small.copyWith(
          fontSize: 13,
          color: muted ? ZinweColors.muted : ZinweColors.danger,
        ),
      ),
    ),
  );
}
