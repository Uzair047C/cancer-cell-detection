import 'package:flutter/material.dart';

import 'app_scope.dart';
import 'config/app_theme.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'widgets/brand.dart';

class CancerCellsApp extends StatelessWidget {
  const CancerCellsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'medAI — Cancer Cell Detector',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const AuthGate(),
    );
  }
}

/// Shows the splash while Firebase initialises, the sign-in screen when
/// signed out, and the main shell once a session (or offline mode) exists.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = AppScope.of(context).auth;
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        if (auth.initializing) return const _SplashScreen();
        if (!auth.isSignedIn) return const AuthScreen();
        return const HomeScreen();
      },
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MedAiBrand(fontSize: 44),
            const SizedBox(height: 8),
            const Text(
              'Diagnostic brain MRI review platform',
              style: TextStyle(color: AppColors.muted, fontSize: 14),
            ),
            const SizedBox(height: 28),
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          ],
        ),
      ),
    );
  }
}
