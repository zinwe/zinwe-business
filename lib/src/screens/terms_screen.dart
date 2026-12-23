import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zinwe_core/zinwe_core.dart';
import 'package:zinwe_ui/zinwe_ui.dart';

import '../owner/owner_account.dart';
import '../owner/owner_sign_out.dart';
import '../platform/outside.dart';
import '../ui/parts.dart';

/// MB3 terms re-accept: asked once when the owner has not accepted the
/// current Terms (they signed up before the checkbox, or the Terms changed).
/// The same rule and words as the web dashboard's `UpdatedTermsDialog`;
/// the only other way out is signing out. Not drawn on a board: the web
/// dialog's content on a phone screen (lead default, specs/v20.md §1.4
/// "as in the member app" for gate screens).
class TermsScreen extends ConsumerStatefulWidget {
  const TermsScreen({super.key});

  @override
  ConsumerState<TermsScreen> createState() => _TermsScreenState();
}

class _TermsScreenState extends ConsumerState<TermsScreen> {
  bool _checked = false;
  String? _localError;
  bool _signingOut = false;
  final List<TapGestureRecognizer> _links = [];

  @override
  void dispose() {
    for (final r in _links) {
      r.dispose();
    }
    super.dispose();
  }

  TapGestureRecognizer _open(String path) {
    final r = TapGestureRecognizer()
      ..onTap = () {
        final env = ref.read(appEnvironmentProvider);
        unawaited(ref.read(linkOpenerProvider).open(env.webPage(path)));
      };
    _links.add(r);
    return r;
  }

  Future<void> _accept() async {
    if (!_checked) {
      setState(
        () => _localError = 'Tick the box to accept the Terms and continue.',
      );
      return;
    }
    setState(() => _localError = null);
    await ref.read(ownerAccountProvider.notifier).acceptTerms();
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
    final account = ref.watch(ownerAccountProvider);
    final busy = account.termsBusy || _signingOut;
    final error = _localError ?? account.termsError;
    for (final r in _links) {
      r.dispose();
    }
    _links.clear();
    const link = TextStyle(
      color: ZinweColors.accentText,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.underline,
    );
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 56, 24, 24),
          children: [
            const BusinessMark(size: 56),
            const SizedBox(height: 16),
            Semantics(
              header: true,
              child: Text(
                account.termsFirstTime
                    ? 'Please accept our Terms'
                    : 'We’ve updated our Terms',
                style: ZinweType.phoneTitle,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              account.termsFirstTime
                  ? 'Zinwe now asks every account to accept its Terms and '
                        'Conditions, Privacy Policy and Acceptable Use Policy. '
                        'Please read and accept them to keep using Zinwe.'
                  : 'Our Terms changed since you last accepted them. Please '
                        'read and accept them to keep using Zinwe.',
              style: ZinweType.body.copyWith(fontSize: 15),
            ),
            const SizedBox(height: 24),
            Semantics(
              checked: _checked,
              label:
                  'I’ve read and agree to Zinwe’s Terms and Conditions, '
                  'Privacy Policy and Acceptable Use Policy',
              child: InkWell(
                onTap: busy
                    ? null
                    : () => setState(() {
                        _checked = !_checked;
                        if (_checked) _localError = null;
                      }),
                borderRadius: BorderRadius.circular(ZinweRadii.button),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Checkbox(
                        value: _checked,
                        onChanged: busy
                            ? null
                            : (v) => setState(() {
                                _checked = v ?? false;
                                if (_checked) _localError = null;
                              }),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text.rich(
                            TextSpan(
                              style: ZinweType.body,
                              children: [
                                const TextSpan(
                                  text: 'I’ve read and agree to Zinwe’s ',
                                ),
                                TextSpan(
                                  text: 'Terms and Conditions',
                                  style: link,
                                  recognizer: _open('/legal/terms'),
                                ),
                                const TextSpan(text: ', '),
                                TextSpan(
                                  text: 'Privacy Policy',
                                  style: link,
                                  recognizer: _open('/legal/privacy'),
                                ),
                                const TextSpan(text: ' and '),
                                TextSpan(
                                  text: 'Acceptable Use Policy',
                                  style: link,
                                  recognizer: _open('/legal/acceptable-use'),
                                ),
                                const TextSpan(text: '.'),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: ZinweType.small.copyWith(color: ZinweColors.danger),
                ),
              ),
            ],
            const SizedBox(height: 24),
            ZinwePrimaryButton(
              label: 'Accept and continue',
              loading: account.termsBusy,
              onPressed: busy ? null : () => unawaited(_accept()),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 48,
              child: OutlinedButton(
                onPressed: busy ? null : () => unawaited(_signOut()),
                child: const Text('Sign out'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
