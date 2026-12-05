import 'package:material_ui/material_ui.dart';
import 'package:zinwe_ui/zinwe_ui.dart';

/// Shown for the moment it takes to read the session from secure storage.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: ZinweLoadingState());
}
