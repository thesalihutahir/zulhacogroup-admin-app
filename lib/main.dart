import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/api.dart';
import 'core/config.dart';
import 'core/push.dart';
import 'core/sound.dart';
import 'core/theme.dart';
import 'screens/shell.dart';
import 'screens/sign_in.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final api = Api();
  PhonePush(api);
  api.start();
  Sound.start();
  runApp(ApiScope(api: api, child: const ZulhacoAdmin()));
}

/// Gives every screen the one signed-in connection to the website.
class ApiScope extends InheritedNotifier<Api> {
  const ApiScope({super.key, required Api api, required super.child}) : super(notifier: api);
  static Api of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ApiScope>()!.notifier!;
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
    return switch (api.state) {
      AuthState.loading => const Scaffold(body: Center(child: CircularProgressIndicator())),
      AuthState.signedOut => const LoginScreen(),
      AuthState.needsCode => const CodeScreen(),
      AuthState.needsEnroll => const EnrollScreen(),
      AuthState.signedIn => const Shell(),
    };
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
