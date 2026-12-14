import 'package:material_ui/material_ui.dart';

import 'core/app_state.dart';
import 'core/theme.dart';
import 'screens/auth/login_screen.dart';
import 'screens/profile/profile_form_screen.dart';
import 'screens/shell/app_shell.dart';

class NormaApp extends StatefulWidget {
  const NormaApp({super.key});

  @override
  State<NormaApp> createState() => _NormaAppState();
}

class _NormaAppState extends State<NormaApp> {
  late final AppState _state;

  @override
  void initState() {
    super.initState();
    _state = AppState();
    _state.initialize();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      notifier: _state,
      child: AnimatedBuilder(
        animation: _state,
        builder: (context, _) {
          return MaterialApp(
            title: 'Норма',
            debugShowCheckedModeBanner: false,
            theme: buildNormaLightTheme(),
            darkTheme: buildNormaDarkTheme(),
            themeMode: switch (_state.themeMode) {
              AppThemeMode.light => ThemeMode.light,
              AppThemeMode.dark => ThemeMode.dark,
              AppThemeMode.system => ThemeMode.system,
            },
            home: !_state.initialized
                ? const _SplashScreen()
                : !_state.signedIn
                ? const LoginScreen()
                : _state.needsOnboarding
                ? const ProfileFormScreen(onboarding: true)
                : const AppShell(),
          );
        },
      ),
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
            Container(
              width: 74,
              height: 74,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [NormaColors.violet, NormaColors.leaf],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              alignment: Alignment.center,
              child: const Text(
                'N',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 40,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text('Норма', style: titleStyle(context, size: 26)),
            const SizedBox(height: 8),
            Text('Твой день в цифрах', style: mutedStyle(context)),
          ],
        ),
      ),
    );
  }
}
