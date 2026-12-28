import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/motion.dart';
import 'me.dart';

/// The website's sign-in frame (/admin/login, /admin/2fa): theme switch top right, logo, then a card.
class AuthFrame extends StatelessWidget {
  const AuthFrame({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Scaffold(
      backgroundColor: c.page,
      body: SafeArea(
        child: Stack(children: [
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 384),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  // Centred with room around it, so the stacked logo: the horizontal one carries its weight on the left.
                  SvgPicture.asset('assets/brand/logo-group-stacked${c.dark ? '-light' : ''}.svg', height: 120, semanticsLabel: 'Zulhaco Group'),
                  const SizedBox(height: 40),
                  DecoratedBox(
                    decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(20), boxShadow: c.shadowMd),
                    child: Padding(padding: const EdgeInsets.all(24), child: child),
                  ),
                ]),
              ),
            ),
          ),
          const Positioned(top: 16, right: 16, child: ThemeSwitch()),
        ]),
      ),
    );
  }
}

/// ThemeToggle compact: Light, System, Dark as three round icons on bg-panel.
class ThemeSwitch extends StatelessWidget {
  const ThemeSwitch({super.key});
  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    final c = C.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final (k, label, icon) in const [('light', 'Light', 'sun'), ('system', 'System', 'monitor'), ('dark', 'Dark', 'moon')])
          Semantics(
            selected: api.theme == k,
            button: true,
            label: label,
            child: GestureDetector(
              onTap: () => api.setTheme(k),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                    color: api.theme == k ? c.card : Colors.transparent, shape: BoxShape.circle, boxShadow: api.theme == k ? c.shadowSm : null),
                alignment: Alignment.center,
                child: ZIcon(icon, size: 16, color: api.theme == k ? c.fg : c.muted),
              ),
            ),
          ),
      ]),
    );
  }
}

TextStyle _h1(BuildContext context, {double size = 20}) =>
    T.title.copyWith(fontSize: size, height: size == 20 ? 1.02 : 30 / 24, color: C.of(context).fg);

/// /admin/login (AdminLogin): Staff sign in with email and password, Forgot password?
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController(), _pw = TextEditingController();
  bool _busy = false;
  int _no = 0; // refusals so far

  @override
  void dispose() {
    _email.dispose();
    _pw.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_email.text.trim().isEmpty || _pw.text.isEmpty) return toast(context, 'Email or password is incorrect.', error: true);
    setState(() => _busy = true);
    final ok = await act(context, () => ApiScope.read(context).signIn(_email.text, _pw.text));
    if (mounted) setState(() => (_busy = false, ok ? null : _no++));
  }

  Future<void> _reset() async {
    if (_email.text.trim().isEmpty) return toast(context, 'Enter your email first.');
    await act(context, () => ApiScope.read(context).sendPasswordReset(_email.text), done: 'If that account exists, a reset email was sent.');
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return AuthFrame(
      child: AutofillGroup(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Staff sign in', style: _h1(context)),
          const SizedBox(height: 4),
          Text('Zulhaco Group admin', style: T.sm.copyWith(color: c.muted)),
          const SizedBox(height: 20),
          Field(
            label: 'Email',
            child: ZInput(
                controller: _email, keyboard: TextInputType.emailAddress, autofill: const [AutofillHints.username], action: TextInputAction.next),
          ),
          const SizedBox(height: 20),
          Field(
            label: 'Password',
            child: Shake(
              times: _no,
              child: ZInput(controller: _pw, obscure: true, autofill: const [AutofillHints.password], onSubmitted: (_) => _go()),
            ),
          ),
          const SizedBox(height: 20),
          ZButton('Sign in', block: true, loading: _busy, onPressed: _go),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: _reset,
            child: Text('Forgot password?', style: T.sm.copyWith(color: c.link, decoration: TextDecoration.underline)),
          ),
        ]),
      ),
    );
  }
}

/// /admin/2fa (MfaChallenge): Enter your code, or a recovery code ("I can’t use my phone").
class CodeScreen extends StatefulWidget {
  const CodeScreen({super.key});
  @override
  State<CodeScreen> createState() => _CodeScreenState();
}

class _CodeScreenState extends State<CodeScreen> {
  final _code = TextEditingController();
  bool _busy = false, _rec = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final v = _code.text.trim();
    if (v.isEmpty) return;
    setState(() => _busy = true);
    final api = ApiScope.read(context);
    await act(context, () async {
      final r = await api.verifyCode(v, recovery: _rec);
      if (r['usedRecovery'] == true && mounted) {
        toast(context, 'Recovery code used. ${r['left'] ?? 'Few'} left: set up a new authenticator soon.');
      }
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return AuthFrame(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Enter your code', style: _h1(context, size: 24)),
        const SizedBox(height: 4),
        Text(_rec ? 'Enter one of your recovery codes.' : 'Open your authenticator app and enter the 6-digit code for Zulhaco Group.',
            style: T.sm.copyWith(color: c.muted)),
        const SizedBox(height: 20),
        Field(
          label: _rec ? 'Recovery code' : '6-digit code',
          child: ZInput(
            key: ValueKey(_rec),
            controller: _code,
            autofocus: true,
            keyboard: _rec ? TextInputType.text : TextInputType.number,
            autofill: const [AutofillHints.oneTimeCode],
            onSubmitted: (_) => _go(),
          ),
        ),
        const SizedBox(height: 20),
        ZButton('Continue', block: true, loading: _busy, onPressed: _go),
        const SizedBox(height: 20),
        Wrap(spacing: 16, runSpacing: 8, children: [
          GestureDetector(
            onTap: () => setState(() {
              _rec = !_rec;
              _code.clear();
            }),
            child: Text(_rec ? 'Use my authenticator app' : 'I can’t use my phone',
                style: T.sm.copyWith(color: c.link, decoration: TextDecoration.underline)),
          ),
          GestureDetector(
            onTap: () => ApiScope.read(context).signOut(),
            child: Text('Sign out', style: T.sm.copyWith(color: c.link, decoration: TextDecoration.underline)),
          ),
        ]),
      ]),
    );
  }
}

/// Two-factor sign-in is required but not set up yet: the Security page itself (it shows "Your role requires
/// two-factor sign-in"), with the logo and Sign out above it. Turning it on lets the person in.
class EnrollScreen extends StatelessWidget {
  const EnrollScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(children: [
              const ZLogo(height: 32),
              const Spacer(),
              GestureDetector(
                onTap: () => ApiScope.read(context).signOut(),
                child: Text('Sign out', style: T.sm.copyWith(color: c.link, decoration: TextDecoration.underline)),
              ),
            ]),
          ),
          const Expanded(child: Material(type: MaterialType.transparency, child: SecurityPage())),
        ]),
      ),
    );
  }
}
