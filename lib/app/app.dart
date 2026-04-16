import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/theme/app_theme.dart';
import '../features/auth/data/auth_repository.dart';
import '../features/auth/presentation/pages/login_page.dart';
import '../features/home/presentation/pages/home_page.dart';
import '../features/onboarding/presentation/pages/onboarding_page.dart';
import 'router.dart';

class App extends StatelessWidget {
  const App({super.key});

  Future<Widget> _resolveStartPage() async {
    final prefs = await SharedPreferences.getInstance();
    final onboardingSeen = prefs.getBool('onboarding_seen') ?? false;

    if (!onboardingSeen) {
      return const OnboardingPage();
    }

    if (AuthRepository().isLoggedIn) {
      return const HomePage();
    }

    return const LoginPage();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Suivi Colis',
      theme: AppTheme.light,
      debugShowCheckedModeBanner: false,
      routes: AppRouter.routes,
      home: FutureBuilder<Widget>(
        future: _resolveStartPage(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          return snapshot.data!;
        },
      ),
    );
  }
}
