import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import 'web.dart';

/// Second step: the six-digit code from the authenticator app, or a recovery code.
class CodeScreen extends StatefulWidget {
  const CodeScreen({super.key});
  @override
  State<CodeScreen> createState() => _CodeScreenState();
}

class _CodeScreenState extends State<CodeScreen> {
  final _code = TextEditingController();
  bool _busy = false, _recovery = false;

  Future<void> _go() async {
    final v = _code.text.trim();
    if (v.length < 6) return;
    setState(() => _busy = true);
    final api = ApiScope.read(context);
    await act(context, () async {
      final r = await api.verifyCode(v, recovery: _recovery);
      if (r['usedRecovery'] == true && mounted) {
        toast(context, 'Recovery code used. ${r['left'] ?? 'Few'} left: set up a new authenticator soon.');
      }
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Two-factor sign in'),
          actions: [
            TextButton(onPressed: () => ApiScope.read(context).signOut(), child: const Text('Cancel')),
          ],
        ),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            Text(_recovery
                ? 'Enter one of the recovery codes you saved when you set up two-factor sign-in.'
                : 'Open your authenticator app and enter the 6-digit code for Zulhaco.'),
            const SizedBox(height: 20),
            TextField(
              controller: _code,
              autofocus: true,
              keyboardType: _recovery ? TextInputType.text : TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              style: const TextStyle(fontSize: 22, letterSpacing: 4, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
              maxLength: _recovery ? 24 : 6,
              onChanged: (v) {
                if (!_recovery && v.length == 6) _go();
              },
              onSubmitted: (_) => _go(),
              decoration: InputDecoration(hintText: _recovery ? 'xxxx-xxxx' : '123456', counterText: ''),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _busy ? null : _go, child: Text(_busy ? 'Checking…' : 'Continue')),
            TextButton(
              onPressed: () => setState(() {
                _recovery = !_recovery;
                _code.clear();
              }),
              child: Text(_recovery ? 'Use the authenticator code instead' : 'Use a recovery code'),
            ),
          ]),
        ),
      );
}

/// Two-factor sign-in is required but not set up yet: do it on the website's Security page, then sign in again.
class EnrollScreen extends StatelessWidget {
  const EnrollScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Set up two-factor')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          const Text(
              'Your account needs two-factor sign-in before you can use the admin. It takes a minute: you scan a code with an authenticator app (Google Authenticator or Microsoft Authenticator) and save your recovery codes.'),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const WebPage(path: '/admin/security', title: 'Security'))),
            child: const Text('Set it up now'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () async {
              await api.signOut();
            },
            child: const Text("I've finished: sign in again"),
          ),
        ]),
      ),
    );
  }
}
