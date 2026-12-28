// "Is it really you?" before the CEO or CFO sends or refunds money alone: the password typed again, or this phone's fingerprint
// once the password set it up (ProveBox.jsx on the website). The user chose this on 28 Dec 2026; a live face check may come later.
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/lock.dart';
import '../core/sound.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'lock_screen.dart';
import 'take_payment.dart' show ErrorBox;

/// One question at a time: a second tap before the sheet is open would ask, and send, twice.
bool _opening = false;

/// Asks, then [run] sends the money with the proof ({idToken or phoneKey}); what it throws is shown here.
/// Returns true when it went through.
Future<bool> proveAndSend(BuildContext context,
    {required String title,
    required String text,
    required String email,
    String action = 'Send now',
    required Future<void> Function(Map<String, dynamic> proof) run}) async {
  if (_opening) return false;
  final lock = LockScope.of(context);
  bool canFinger;
  _opening = true;
  try {
    canFinger = lock != null && await lock.canSend();
  } finally {
    _opening = false; // from here the open sheet covers the button
  }
  if (!context.mounted) return false;
  return await showZSheet<bool>(context,
          title: title,
          close: false,
          body: (_) => _Prove(title: title, text: text, email: email, action: action, run: run, lock: canFinger ? lock : null)) ==
      true;
}

class _Prove extends StatefulWidget {
  const _Prove({required this.title, required this.text, required this.email, required this.action, required this.run, this.lock});
  final String title, text, email, action;
  final Future<void> Function(Map<String, dynamic> proof) run;
  final AppLock? lock; // null: this phone has no fingerprint to use
  @override
  State<_Prove> createState() => _ProveState();
}

class _ProveState extends State<_Prove> {
  final _pw = TextEditingController();
  late bool _finger = widget.lock?.sends ?? false;
  // Someone who already opens the app with their fingerprint most likely wants it here too.
  late bool _setUp = widget.lock?.on ?? false;
  bool _busy = false, _unsure = false;
  String _pwError = '', _error = '';

  @override
  void initState() {
    super.initState();
    // With the fingerprint set up, the phone asks for it straight away.
    if (_finger) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _go() : null);
  }

  void _useFinger() {
    setState(() => (_finger = true, _error = '', _pwError = ''));
    _go();
  }

  @override
  void dispose() {
    _pw.dispose();
    super.dispose();
  }

  bool get _ready => !_busy && !_unsure && (_finger || _pw.text.isNotEmpty);

  Future<void> _go() async {
    if (!_ready) return;
    FocusScope.of(context).unfocus();
    final api = ApiScope.read(context), lock = widget.lock;
    setState(() => (_busy = true, _pwError = '', _error = ''));
    var sending = false; // the money request itself has left the phone
    try {
      final proof = _finger ? {'phoneKey': await lock!.sendKey(widget.title, widget.text)} : {'idToken': await api.provePassword(widget.email, _pw.text)};
      sending = true;
      await widget.run(proof);
      Sound.play('success');
      if (_setUp && !_finger && lock != null) {
        final no = await lock.setUpSending(proof['idToken']!);
        if (mounted && no != null) toast(context, no, error: true);
      }
      if (mounted) Navigator.of(context).pop(true);
      return;
    } on SendKeyError catch (e) {
      _error = e.message;
      _finger = false;
      if (e.message.isEmpty) {
        if (mounted) setState(() => _busy = false);
        return;
      }
    } on ApiError catch (e) {
      if (e.code == 'bad_phone') {
        await lock?.forgetSending();
        _finger = false;
        _error = e.message;
      } else if (e.code == 'bad_password') {
        _pwError = e.message;
      } else if (sending && e.noAnswer) {
        _unsure = true;
        _error = 'No answer came back, so the money may already be on its way. Look in Money, Paystack before you try again.';
      } else {
        _error = e.message;
      }
    } catch (_) {
      _error = 'Something went wrong. Look in Money, Paystack before you try again.';
      _unsure = sending;
    }
    Sound.play('error');
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context), lock = widget.lock;
    const gap = SizedBox(height: 16);
    return PopScope(
      canPop: !_busy,
      child: SoftFields(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 8),
          Text(widget.text, style: T.base.copyWith(color: c.fg)),
          if (_error.isNotEmpty) ...[gap, Semantics(liveRegion: true, child: ErrorBox(_error))],
          if (!_finger) ...[
            gap,
            Field(
              label: 'Your password',
              error: _pwError.isEmpty ? null : _pwError,
              child: Semantics(
                label: 'Your password',
                child: ZInput(
                    controller: _pw,
                    obscure: true,
                    autofocus: true,
                    enabled: !_busy,
                    autofill: const [AutofillHints.password],
                    action: TextInputAction.done,
                    onSubmitted: (_) => _go(),
                    onChanged: (_) => setState(() {})),
              ),
            ),
          ],
          if (!_finger && lock != null && lock.sends)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(foregroundColor: c.link, minimumSize: const Size(44, 44), padding: EdgeInsets.zero),
                onPressed: _busy || _unsure ? null : _useFinger,
                child: Text('Use my fingerprint instead', style: T.sm.copyWith(fontWeight: FontWeight.w600, color: c.link)),
              ),
            )
          else if (!_finger && lock != null) ...[
            const SizedBox(height: 12),
            ZCheckbox(value: _setUp, enabled: !_busy, label: 'Use my fingerprint next time', onChanged: (v) => setState(() => _setUp = v)),
          ],
          const SizedBox(height: 20),
          Row(children: [
            Expanded(
                flex: 4,
                child: ZButton(_unsure ? 'Close' : 'Not now',
                    block: true, variant: BtnVariant.outline, onPressed: _busy ? null : () => Navigator.of(context).pop(false))),
            const SizedBox(width: 10),
            Expanded(
                flex: 5,
                child: ZButton(widget.action, icon: _finger ? 'fingerprint' : null, block: true, loading: _busy, onPressed: _ready || _busy ? _go : null)),
          ]),
        ]),
      ),
    );
  }
}
