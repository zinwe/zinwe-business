import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zinwe_ui/zinwe_ui.dart';

import '../lock/app_lock.dart';
import '../owner/owner_sign_out.dart';
import '../ui/parts.dart';

/// MB3 app lock: covers the app while "Unlock with fingerprint" is on and
/// the app opened (or came back after [relockAfter]). Asks once by itself;
/// "Unlock" asks again. Sign out stays possible when the phone's lock was
/// removed. Not drawn on a board: the sign-in screen's look (lead default).
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  bool _signingOut = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ref.read(appLockProvider.notifier).unlock());
    });
  }

  Future<void> _signOut() async {
    setState(() => _signingOut = true);
    try {
      await ref.read(ownerSignOutProvider).here();
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(appLockProvider);
    final message = lock.message;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 56, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: BusinessMark(size: 56),
              ),
              const SizedBox(height: 16),
              Semantics(
                header: true,
                child: const Text(
                  'Zinwe Business is locked',
                  style: ZinweType.phoneTitle,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Use your fingerprint or your phone’s screen lock to open it.',
                style: ZinweType.body.copyWith(fontSize: 15),
              ),
              if (message != null) ...[
                const SizedBox(height: 16),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    style: ZinweType.small.copyWith(
                      color: ZinweColors.danger,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              ZinwePrimaryButton(
                label: 'Unlock',
                loading: lock.checking,
                onPressed: lock.checking || _signingOut
                    ? null
                    : () => unawaited(
                        ref.read(appLockProvider.notifier).unlock(),
                      ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 48,
                child: TextButton(
                  onPressed: lock.checking || _signingOut
                      ? null
                      : () => unawaited(_signOut()),
                  child: const Text('Sign out'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
