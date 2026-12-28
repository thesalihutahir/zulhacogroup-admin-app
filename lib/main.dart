import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/api.dart';
import 'core/config.dart';
import 'core/lock.dart';
import 'core/push.dart';
import 'core/sound.dart';
import 'core/theme.dart';
import 'screens/lock_screen.dart';
import 'screens/shell.dart';
import 'screens/sign_in.dart';
import 'ui/motion.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final api = Api();
  PhonePush(api);
  final lock = AppLock(api);
  lock.start().whenComplete(api.start); // the lock is known before any page can show
  Sound.start();
  runApp(ApiScope(api: api, child: LockScope(lock: lock, child: const ZulhacoAdmin())));
}

/// Gives every screen the one signed-in connection to the website.
class ApiScope extends InheritedNotifier<Api> {
  const ApiScope({super.key, required Api api, required super.child}) : super(notifier: api);
  static Api of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ApiScope>()!.notifier!;
  static Api? maybeRead(BuildContext context) => context.getInheritedWidgetOfExactType<ApiScope>()?.notifier;
  static Api read(BuildContext context) => context.getInheritedWidgetOfExactType<ApiScope>()!.notifier!;
}

class ZulhacoAdmin extends StatelessWidget {
  const ZulhacoAdmin({super.key});
  @override
  Widget build(BuildContext context) {
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    final theme = ApiScope.of(context).theme;
    return MaterialApp(
      title: 'Zulhaco Admin',
      themeMode: switch (theme) { 'light' => ThemeMode.light, 'dark' => ThemeMode.dark, _ => ThemeMode.system },
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      builder: (_, child) => LockCover(child: child ?? const SizedBox.shrink()),
      home: const _Gate(),
    );
  }
}

/// Shows the right first screen for where the sign-in stands.
class _Gate extends StatelessWidget {
  const _Gate();
  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    if (api.minBuild > 0 && appBuild > 0 && appBuild < api.minBuild) return const _UpdateNeeded();
    final screen = switch (api.state) {
      AuthState.loading => const Scaffold(body: Center(child: CircularProgressIndicator())),
      AuthState.signedOut => const LoginScreen(),
      AuthState.needsCode => const CodeScreen(),
      AuthState.needsEnroll => const EnrollScreen(),
      AuthState.signedIn => const Shell(),
    };
    // Each step of signing in comes forward softly. The step before goes at once, so nothing of it stays about.
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: AnimatedSwitcher(
        duration: Motion.of(context, 420),
        switchInCurve: Motion.arrive,
        layoutBuilder: (now, _) => now ?? const SizedBox.shrink(),
        transitionBuilder: (child, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .965, end: 1.0).animate(a), child: child)),
        child: KeyedSubtree(key: ValueKey(api.state), child: screen),
      ),
    );
  }
}

class _UpdateNeeded extends StatelessWidget {
  const _UpdateNeeded();
  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'This version of the app is out of date. Ask your administrator for the new APK and install it over this one.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
}
