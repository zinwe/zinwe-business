import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zinwe_core/zinwe_core.dart';
import 'package:zinwe_ui/zinwe_ui.dart';

/// A0 placeholder for the signed-out screen. The real owner sign-in (the
/// dashboard's email login) is built in A1 from the OK'd SignIn board.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  static final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final TextEditingController _controller = TextEditingController();
  String? _error;
  bool _submitted = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final email = _controller.text.trim();
    setState(() {
      _error = _email.hasMatch(email)
          ? null
          : 'Enter your work email, like name@company.com';
      _submitted = _error == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final environment = ref.watch(appEnvironmentProvider);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(ZinweSpacing.screen),
          children: [
            const SizedBox(height: ZinweSpacing.x10),
            Align(
              alignment: Alignment.centerLeft,
              child: Image.asset(
                'assets/brand/zinwe-business-mark.jpg',
                width: 44,
                height: 44,
                semanticLabel: environment.displayName,
              ),
            ),
            const SizedBox(height: ZinweSpacing.x6),
            const Text(
              'Sign in with your work email',
              style: ZinweType.phoneTitle,
            ),
            const SizedBox(height: ZinweSpacing.x2),
            const Text(
              'Use the email you sign in to the Zinwe dashboard with.',
              style: ZinweType.body,
            ),
            const SizedBox(height: ZinweSpacing.x6),
            ZinweTextField(
              label: 'Work email',
              hint: 'name@company.com',
              controller: _controller,
              errorText: _error,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: ZinweSpacing.x4),
            ZinwePrimaryButton(label: 'Continue', onPressed: _submit),
            if (_submitted) ...[
              const SizedBox(height: ZinweSpacing.x3),
              const Text(
                'Sign-in arrives in the next build.',
                style: ZinweType.small,
              ),
            ],
            if (environment.isDev) ...[
              const SizedBox(height: ZinweSpacing.x8),
              Text(
                '${environment.displayName} · ${environment.apiBaseUrl.host}',
                style: ZinweType.small,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
