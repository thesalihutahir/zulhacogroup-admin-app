// How things move in the app. Movement explains what happened (a page opened, a list arrived, a button was pressed,
// money landed); it is short, slows down as it arrives and never bounces about. With "Remove animations" switched on
// in the phone's settings nothing moves.
import 'package:material_ui/material_ui.dart';

class Motion {
  /// Things arriving: quick at first, then settling.
  static const arrive = Cubic(.22, 1, .36, 1);
  static const page = Duration(milliseconds: 320), pageBack = Duration(milliseconds: 240);

  /// True when the phone is set to remove animations.
  static bool calm(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// [ms], or no time at all on a phone set to remove animations.
  static Duration of(BuildContext context, int ms) => calm(context) ? Duration.zero : Duration(milliseconds: ms);
}

/// Plays its parts in, one after the other, once, when it first shows. Parts are [Rise]s below it; each says its place
/// in the order. Parts built later (scrolling down, reloading) are simply there.
class Entrance extends StatefulWidget {
  const Entrance({super.key, required this.child});
  final Widget child;
  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: _Beat.total));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    Motion.calm(context) ? _a.value = 1 : _a.forward();
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Beat(clock: _a, at: 0, child: widget.child);
}

/// The clock of the nearest [Entrance], and the moment (ms) this part of it starts.
class _Beat extends InheritedWidget {
  const _Beat({required this.clock, required this.at, required super.child});
  static const total = 900, one = 420, latest = total - one;
  final Animation<double> clock;
  final int at;
  @override
  bool updateShouldNotify(_Beat old) => old.clock != clock || old.at != at;
}

/// One part of an [Entrance]: fades in while rising [dy]. [order] is its place among its neighbours, [step] the wait
/// between them. A Rise inside another starts from the outer one's moment. Outside an Entrance it does nothing.
class Rise extends StatelessWidget {
  const Rise({super.key, required this.child, this.order = 0, this.step = 45, this.dy = 16});
  final Widget child;
  final int order, step;
  final double dy;
  @override
  Widget build(BuildContext context) {
    final beat = context.dependOnInheritedWidgetOfExactType<_Beat>();
    if (beat == null) return child;
    final at = (beat.at + order * step).clamp(0, _Beat.latest);
    final inner = _Beat(clock: beat.clock, at: at, child: child);
    if (beat.clock.isCompleted) return _Rise(clock: beat.clock, at: at, dy: 0, child: inner);
    return _Rise(clock: beat.clock, at: at, dy: dy, child: inner);
  }
}

class _Rise extends AnimatedWidget {
  const _Rise({required Animation<double> clock, required this.at, required this.dy, required this.child}) : super(listenable: clock);
  final int at;
  final double dy;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final ms = (listenable as Animation<double>).value * _Beat.total;
    final t = Motion.arrive.transform(((ms - at) / _Beat.one).clamp(0, 1));
    return Opacity(opacity: t.clamp(0, 1), child: Transform.translate(offset: Offset(0, dy * (1 - t)), child: child));
  }
}

/// Gives a little under the finger, like a real button. It only watches the touch; the child handles the tap.
class Press extends StatefulWidget {
  const Press({super.key, required this.child, this.to = .97, this.on = true});
  final Widget child;
  final double to; // how small it gets
  final bool on;
  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false;
  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: widget.on ? (_) => _set(true) : null,
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(
          scale: _down && widget.on && !Motion.calm(context) ? widget.to : 1,
          duration: Duration(milliseconds: _down ? 90 : 220),
          curve: Motion.arrive,
          child: widget.child,
        ),
      );
}

/// Pops in once: a count, a tick. A new [key] pops again.
class Pop extends StatelessWidget {
  const Pop({super.key, required this.child, this.from = .6, this.ms = 320});
  final Widget child;
  final double from;
  final int ms;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Motion.of(context, ms),
        curve: Curves.easeOutBack,
        builder: (_, t, child) => Opacity(opacity: t.clamp(0, 1), child: Transform.scale(scale: from + (1 - from) * t, child: child)),
        child: child,
      );
}

/// Counts to a figure: up from nothing the first time, then from the old figure to the new one.
class CountTo extends StatelessWidget {
  const CountTo(this.value, {super.key, required this.builder});
  final double value;
  final Widget Function(BuildContext context, double v) builder;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value),
        duration: Motion.of(context, 800),
        curve: Motion.arrive,
        builder: (context, v, _) => builder(context, v),
      );
}

/// Shakes its child sideways each time [times] goes up: "no, that was not right".
class Shake extends StatelessWidget {
  const Shake({super.key, required this.times, required this.child});
  final int times;
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: times.toDouble(), end: times.toDouble()),
        duration: Motion.of(context, 380),
        builder: (_, t, child) => Transform.translate(offset: Offset(_sway(t - t.floor()), 0), child: child),
        child: child,
      );
  static double _sway(double t) {
    const at = [0.0, -9.0, 8.0, -5.0, 3.0, 0.0];
    final p = t.clamp(0.0, 1.0) * (at.length - 1), i = p.floor().clamp(0, at.length - 2);
    return at[i] + (at[i + 1] - at[i]) * (p - i);
  }
}

/// Grey shapes where the page will be, breathing gently while it loads: a main card and a list.
class Waiting extends StatefulWidget {
  const Waiting({super.key, required this.fill});
  final Color fill;
  @override
  State<Waiting> createState() => _WaitingState();
}

class _WaitingState extends State<Waiting> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.calm(context)) {
      _a.value = 1;
    } else if (!_a.isAnimating) {
      _a.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  Widget _box(double h, double r, [double? w]) => Align(
        alignment: Alignment.centerLeft,
        child: Container(height: h, width: w, decoration: BoxDecoration(color: widget.fill, borderRadius: BorderRadius.circular(r))),
      );

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Loading',
        child: FadeTransition(
          opacity: Tween(begin: .45, end: 1.0).animate(CurvedAnimation(parent: _a, curve: Curves.easeInOut)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 16),
            _box(30, 10, 170),
            const SizedBox(height: 20),
            _box(118, 28),
            const SizedBox(height: 24),
            _box(20, 8, 120),
            const SizedBox(height: 14),
            _box(210, 24),
          ]),
        ),
      );
}
