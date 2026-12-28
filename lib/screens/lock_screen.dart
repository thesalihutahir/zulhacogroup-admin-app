import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/lock.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/motion.dart';
import 'sign_in.dart';

/// Gives the screens this phone's fingerprint lock. Null in places that have none.
class LockScope extends InheritedNotifier<AppLock> {
  const LockScope({super.key, required AppLock lock, required super.child}) : super(notifier: lock);
  static AppLock? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<LockScope>()?.notifier;
}

/// Lies over the whole app, dialogs and sheets included. While locked it covers everything; what was open underneath
/// is still there afterwards.
class LockCover extends StatelessWidget {
  const LockCover({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final lock = LockScope.of(context), state = ApiScope.of(context).state;
    final shut = (lock?.locked ?? false) && state != AuthState.signedOut && state != AuthState.needsCode;
    return Stack(children: [
      // Nothing underneath can be typed in, focused or read aloud while locked.
      ExcludeFocus(excluding: shut, child: ExcludeSemantics(excluding: shut, child: child)),
      // It covers at once and lifts away softly.
      Positioned.fill(
        child: IgnorePointer(
          ignoring: !shut,
          child: AnimatedSwitcher(
            duration: Duration.zero,
            reverseDuration: Motion.of(context, 340),
            switchOutCurve: Curves.easeOutCubic,
            transitionBuilder: (w, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: 1.06, end: 1.0).animate(a), child: w)),
            child: shut ? const LockScreen() : const SizedBox.shrink(),
          ),
        ),
      ),
    ]);
  }
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  int _no = 0;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) => _go()); // asks by itself
  }

  Future<void> _go() async {
    if (!mounted) return;
    final lock = LockScope.of(context);
    await lock?.unlock();
    if (mounted && (lock?.locked ?? false)) setState(() => _no++);
  }

  Future<void> _password() async {
    setState(() => _leaving = true);
    await ApiScope.read(context).signOut();
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context), lock = LockScope.of(context);
    final first = '${ApiScope.of(context).me?['name'] ?? ''}'.trim().split(RegExp(r'\s+')).first;
    final busy = lock?.busy ?? false, message = lock?.message ?? '';
    return AuthFrame(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(
          child: Shake(
            times: _no,
            child: Press(
              to: .92,
              child: Semantics(
                button: true,
                label: 'Unlock with fingerprint',
                child: GestureDetector(onTap: busy || _leaving ? null : _go, child: _Print(busy: busy)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(first.isEmpty ? 'Welcome back' : 'Welcome back, $first',
            textAlign: TextAlign.center, style: T.title.copyWith(fontSize: 24, height: 1.2, color: c.fg)),
        const SizedBox(height: 6),
        Semantics(
          liveRegion: true,
          child: Text(message.isEmpty ? 'Use your fingerprint to open the app.' : message,
              textAlign: TextAlign.center, style: T.base.copyWith(color: c.muted)),
        ),
        const SizedBox(height: 24),
        ZButton('Unlock with fingerprint', icon: 'fingerprint', block: true, loading: busy, onPressed: _leaving ? null : _go),
        const SizedBox(height: 10),
        ZButton('Use password instead', block: true, variant: BtnVariant.ghost, loading: _leaving, onPressed: _password),
      ]),
    );
  }
}

/// The fingerprint in a soft tile; a ring spreads from it while the phone is waiting for the finger.
class _Print extends StatefulWidget {
  const _Print({required this.busy});
  final bool busy;
  @override
  State<_Print> createState() => _PrintState();
}

class _PrintState extends State<_Print> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  void _run() {
    if (widget.busy && !Motion.calm(context)) {
      if (!_a.isAnimating) _a.repeat();
    } else {
      _a.reset();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(_Print old) {
    super.didUpdateWidget(old);
    _run();
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    BoxDecoration tile(Color col) => BoxDecoration(color: col, borderRadius: BorderRadius.circular(28));
    return SizedBox(
      width: 112,
      height: 112,
      child: Stack(alignment: Alignment.center, children: [
        AnimatedBuilder(
          animation: _a,
          builder: (_, _) => Opacity(
            opacity: _a.isAnimating ? .35 * (1 - _a.value) : 0,
            child: Transform.scale(scale: 1 + .38 * Motion.arrive.transform(_a.value), child: Container(width: 80, height: 80, decoration: tile(c.mark))),
          ),
        ),
        Container(width: 80, height: 80, alignment: Alignment.center, decoration: tile(c.tint), child: ZIcon('fingerprint', size: 44, color: c.mark)),
      ]),
    );
  }
}

/// Once per person on a phone, after they sign in: would you like to open the app with your fingerprint?
Future<void> offerLock(BuildContext context) async {
  final lock = LockScope.of(context);
  if (lock == null || !await lock.shouldOffer() || !context.mounted) return;
  final yes = await showZSheet<bool>(
    context,
    title: 'Open with your fingerprint?',
    body: (ctx) => Text(
      'Next time, touch the reader instead of typing your password. The app also locks itself when you leave it for more than a minute. You can change this in Settings.',
      style: T.base.copyWith(color: C.of(ctx).muted),
    ),
    footer: (ctx) => [
      ZButton('Not now', variant: BtnVariant.outline, onPressed: () => Navigator.of(ctx).pop(false)),
      ZButton('Turn on', icon: 'fingerprint', onPressed: () => Navigator.of(ctx).pop(true)),
    ],
  );
  if (yes == true && context.mounted) await switchLock(context, true);
}

/// Turns the lock on or off, and says what happened.
Future<void> switchLock(BuildContext context, bool on) async {
  final lock = LockScope.of(context);
  if (lock == null) return;
  if (!on) {
    await lock.turnOff();
    if (context.mounted) toast(context, 'Fingerprint unlock is off.');
    return;
  }
  final no = await lock.turnOn();
  if (context.mounted) no == null ? toast(context, 'Fingerprint unlock is on.') : toast(context, no, error: true);
}
