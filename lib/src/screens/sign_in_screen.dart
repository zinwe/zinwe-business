import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zinwe_core/zinwe_core.dart';
import 'package:zinwe_ui/zinwe_ui.dart';

import '../owner/owner_sign_in.dart';
import '../owner/owner_sign_out.dart';
import '../platform/outside.dart';
import '../ui/parts.dart';

/// MB3 owner sign-in, from the OK'd SignIn board (states default, error,
/// code; Gate P, L58): email + password as on the web, or a one-time code.
class SignInScreen extends ConsumerWidget {
  const SignInScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flow = ref.watch(ownerSignInProvider);
    final env = ref.watch(appEnvironmentProvider);
    final session = ref.watch(sessionControllerProvider).value;
    // Why the server ended the last session (a password change, "Sign out
    // everywhere" on another device), as the member app does. Not after
    // this phone's own "Sign out everywhere" (review wave 16 #14).
    final own = ref.watch(ownSignOutProvider);
    final ended = session is SessionSignedOut && !own ? session.message : null;
    return PopScope(
      canPop: flow.mode == OwnerSignInMode.password,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) ref.read(ownerSignInProvider.notifier).usePassword();
      },
      child: Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 56, 24, 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 80,
                ),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const BusinessMark(size: 56),
                      const SizedBox(height: 16),
                      Semantics(
                        header: true,
                        child: const Text(
                          'Sign in to Zinwe Business',
                          style: ZinweType.phoneTitle,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Use your Zinwe dashboard account. The same email and '
                        'password as on the web.',
                        style: ZinweType.body.copyWith(fontSize: 15),
                      ),
                      const SizedBox(height: 24),
                      if (ended != null && flow.banner == null) ...[
                        _Notice(message: ended, error: false),
                        const SizedBox(height: 16),
                      ],
                      if (flow.mode == OwnerSignInMode.password)
                        const _PasswordForm()
                      else
                        const _CodeForm(),
                      const Spacer(),
                      const SizedBox(height: 24),
                      const _MemberCard(),
                      const SizedBox(height: 12),
                      const Text(
                        'You stay signed in on this phone until you sign out.',
                        textAlign: TextAlign.center,
                        style: ZinweType.small,
                      ),
                      if (env.isDev) ...[
                        const SizedBox(height: 8),
                        Text(
                          '${env.displayName} · ${env.apiBaseUrl.host}',
                          textAlign: TextAlign.center,
                          style: ZinweType.small,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PasswordForm extends ConsumerStatefulWidget {
  const _PasswordForm();

  @override
  ConsumerState<_PasswordForm> createState() => _PasswordFormState();
}

class _PasswordFormState extends ConsumerState<_PasswordForm> {
  late final TextEditingController _email = TextEditingController(
    text: ref.read(ownerSignInProvider).email,
  );
  final TextEditingController _password = TextEditingController();
  bool _show = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _signIn() {
    FocusScope.of(context).unfocus();
    unawaited(
      ref
          .read(ownerSignInProvider.notifier)
          .signInWithPassword(_email.text, _password.text),
    );
  }

  void _sendCode() =>
      unawaited(ref.read(ownerSignInProvider.notifier).sendCode(_email.text));

  void _forgot() {
    final env = ref.read(appEnvironmentProvider);
    // The web page resets the password; the app has no reset screen.
    unawaited(
      ref.read(linkOpenerProvider).open(env.webPage('/forgot-password')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final flow = ref.watch(ownerSignInProvider);
    final banner = flow.banner;
    final passwordError = flow.passwordError;
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (banner != null) ...[
            _Notice(message: banner, error: true),
            const SizedBox(height: 16),
          ],
          ZinweTextField(
            label: 'Work email',
            hint: 'you@company.com',
            controller: _email,
            errorText: flow.emailError,
            enabled: !flow.busy,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.username, AutofillHints.email],
          ),
          const SizedBox(height: 16),
          const ExcludeSemantics(
            child: Text('Password', style: ZinweType.label),
          ),
          const SizedBox(height: 6),
          Semantics(
            label: 'Password',
            child: TextField(
              key: const ValueKey('password'),
              controller: _password,
              enabled: !flow.busy,
              obscureText: !_show,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.visiblePassword,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => _signIn(),
              style: ZinweType.body.copyWith(color: ZinweColors.ink),
              decoration: InputDecoration(
                hintText: 'Your password',
                // Empty = red border only; the banner says why.
                errorText: passwordError,
                errorStyle: passwordError == null || passwordError.isEmpty
                    ? const TextStyle(fontSize: 0, height: 0)
                    : null,
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _show = !_show),
                  tooltip: _show ? 'Hide password' : 'Show password',
                  isSelected: _show,
                  icon: Icon(
                    _show
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    color: ZinweColors.ink2,
                  ),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: flow.busy ? null : _forgot,
              child: const Text('Forgot password?'),
            ),
          ),
          ZinwePrimaryButton(
            label: 'Sign in',
            loading: flow.busy,
            onPressed: _signIn,
          ),
          const SizedBox(height: 16),
          const _OrLine(),
          const SizedBox(height: 16),
          SizedBox(
            height: 50,
            child: OutlinedButton(
              onPressed: flow.busy ? null : _sendCode,
              child: const Text('Email me a one-time code'),
            ),
          ),
        ],
      ),
    );
  }
}

class _CodeForm extends ConsumerStatefulWidget {
  const _CodeForm();

  @override
  ConsumerState<_CodeForm> createState() => _CodeFormState();
}

class _CodeFormState extends ConsumerState<_CodeForm> {
  final TextEditingController _code = TextEditingController();
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // Redraws "Send again in 0:42".
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _verify() =>
      unawaited(ref.read(ownerSignInProvider.notifier).verify(_code.text));

  @override
  Widget build(BuildContext context) {
    final flow = ref.watch(ownerSignInProvider);
    final notifier = ref.read(ownerSignInProvider.notifier);
    final now = ref.read(clockProvider)();
    final resendAt = flow.resendAt;
    final wait = resendAt == null ? Duration.zero : resendAt.difference(now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: const Text('Enter the 6-digit code', style: ZinweType.heading),
        ),
        const SizedBox(height: 4),
        Text.rich(
          TextSpan(
            style: ZinweType.body,
            children: [
              const TextSpan(text: 'We sent it to '),
              TextSpan(
                text: flow.email,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: ZinweColors.ink,
                ),
              ),
              const TextSpan(text: '. It works for 10 minutes.'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ZinweCodeField(
          controller: _code,
          label: 'One-time code',
          enabled: !flow.busy,
          errorText: flow.codeError,
          onCompleted: (_) => _verify(),
        ),
        const SizedBox(height: 16),
        ZinwePrimaryButton(
          label: 'Sign in',
          loading: flow.busy,
          onPressed: _verify,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            if (wait > Duration.zero)
              Text('Send again in ${_mmss(wait)}', style: ZinweType.small)
            else
              TextButton(
                onPressed: flow.busy
                    ? null
                    : () {
                        _code.clear();
                        unawaited(notifier.sendCode(flow.email));
                      },
                child: const Text('Send again'),
              ),
            const Spacer(),
            TextButton(
              onPressed: flow.busy ? null : notifier.usePassword,
              child: const Text('Use my password'),
            ),
          ],
        ),
      ],
    );
  }

  static String _mmss(Duration d) {
    final s = d.inSeconds + (d.inMilliseconds % 1000 > 0 ? 1 : 0);
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }
}

/// The red (error) or orange (signed out by the server) box.
class _Notice extends StatelessWidget {
  const _Notice({required this.message, required this.error});

  final String message;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final fg = error ? ZinweColors.danger : ZinweColors.warn;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: error ? ZinweColors.dangerTint : ZinweColors.accentTint,
          borderRadius: BorderRadius.circular(ZinweRadii.card),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                error ? Icons.warning_amber_rounded : Icons.info_outline,
                size: 18,
                color: fg,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: ZinweType.body.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w500,
                  height: 20 / 14,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrLine extends StatelessWidget {
  const _OrLine();

  @override
  Widget build(BuildContext context) => const Row(
    children: [
      Expanded(child: Divider()),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: 12),
        child: Text('or', style: ZinweType.small),
      ),
      Expanded(child: Divider()),
    ],
  );
}

/// "Team member? This app is for owners and managers. Use the Zinwe app."
class _MemberCard extends ConsumerWidget {
  const _MemberCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Semantics(
    button: true,
    label:
        'Team member? This app is for owners and managers. Use the Zinwe '
        'app.',
    excludeSemantics: true,
    child: Material(
      color: ZinweColors.surface2,
      borderRadius: BorderRadius.circular(ZinweRadii.card),
      child: InkWell(
        borderRadius: BorderRadius.circular(ZinweRadii.card),
        onTap: () =>
            unawaited(ref.read(linkOpenerProvider).open(memberAppStoreUrl)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              const MemberMark(),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Team member?',
                      style: ZinweType.label.copyWith(fontSize: 14),
                    ),
                    Text(
                      'This app is for owners and managers. Use the Zinwe app.',
                      style: ZinweType.small.copyWith(
                        fontSize: 13,
                        color: ZinweColors.ink2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
