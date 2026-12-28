import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/theme.dart';
import '../ui/kit.dart';
import '../ui/motion.dart';
import 'take_payment.dart' show DoneTile;

/// Where the four corners go when they close in on a code (website lib/core/scan-frame.js lockOn). The camera picture
/// fills its box and is cropped, so a point of the picture is scaled and shifted to its place on the screen.
/// [corners] are in the picture's own pixels. Null without corners or a picture.
Rect? lockOn(List<Offset> corners, Size picture, Size box, {double pad = 12, double least = 34, double edge = 14}) {
  if (corners.isEmpty || picture.isEmpty || box.isEmpty) return null;
  final scale = math.max(box.width / picture.width, box.height / picture.height);
  (double, double) side(Iterable<double> at, double full, double size) {
    final on = [for (final v in at) (v - full / 2) * scale], most = size / 2 - edge;
    final from = on.reduce(math.min), to = on.reduce(math.max);
    final half = math.min(most, math.max(least, (to - from) / 2 + pad));
    return (((from + to) / 2).clamp(half - most, most - half), half);
  }

  final (cx, hw) = side(corners.map((c) => c.dx), picture.width, box.width);
  final (cy, hh) = side(corners.map((c) => c.dy), picture.height, box.height);
  return Rect.fromCenter(center: box.center(Offset(cx, cy)), width: hw * 2, height: hh * 2);
}

enum _Phase { wake, look, check, ok, no }

/// The scanner (website components/admin/jobs/ScanCamera.jsx). A frame looks for a code while a light passes down it, its
/// corners close in on the code it finds, and they turn green or red with the answer. It opens by itself, and says so
/// in words when it cannot. The movement is painted on its own layer above the camera: nothing is laid out again.
/// [onCode] looks a code up and gives what to do next once the tick has shown, or null when it was refused.
class ScanBox extends StatefulWidget {
  const ScanBox({super.key, required this.onCode, required this.onType});
  final Future<VoidCallback?> Function(String text) onCode;
  final VoidCallback onType;
  @override
  State<ScanBox> createState() => _ScanBoxState();
}

class _ScanBoxState extends State<ScanBox> with TickerProviderStateMixin {
  /// How long the tick, or "not this one", stays before the page goes on.
  static const _showOk = Duration(milliseconds: 640), _showNo = Duration(milliseconds: 1100);

  /// A code that was looked up can be scanned again once it has been out of view this long.
  static const _forget = Duration(milliseconds: 1500);

  late MobileScannerController _cam = _newCam();
  AnimationController _clock(int ms) => AnimationController(vsync: this, duration: Duration(milliseconds: ms));
  late final _pass = _clock(2400), _beat = _clock(1300), _open = _clock(600), _move = _clock(320), _hold = _clock(300), _no = _clock(380);
  late final _all = Listenable.merge([_pass, _beat, _open, _move, _hold, _no]);

  _Phase _phase = _Phase.wake;
  MobileScannerErrorCode? _trouble;
  bool? _light; // null: this camera has no light
  Rect? _from, _lock; // the frame's places while it moves; null is its own place in the middle
  Size _box = Size.zero;
  String _last = '';
  DateTime _seen = DateTime(0);

  MobileScannerController _newCam() => MobileScannerController(formats: const [BarcodeFormat.qrCode])..addListener(_camChanged);

  @override
  void dispose() {
    _cam.removeListener(_camChanged);
    _cam.dispose();
    for (final c in [_pass, _beat, _open, _move, _hold, _no]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_open.value == 0) Motion.calm(context) ? _open.value = 1 : _open.forward();
    _run();
  }

  void _camChanged() {
    final v = _cam.value;
    final light = switch (v.torchState) { TorchState.on => true, TorchState.unavailable => null, _ => false };
    final trouble = v.error?.errorCode;
    final woke = _phase == _Phase.wake && v.isRunning;
    if (light == _light && trouble == _trouble && !woke) return;
    // The camera can answer while the page is being drawn.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => (_light = light, _trouble = trouble));
      if (trouble == null && _phase == _Phase.wake && _cam.value.isRunning) _go(_Phase.look);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _retry() {
    _cam.removeListener(_camChanged);
    unawaited(_cam.dispose());
    setState(() {
      _trouble = null;
      _phase = _Phase.wake;
      _cam = _newCam();
    });
  }

  void _go(_Phase p, {Rect? lock}) {
    if (!mounted) return;
    final held = p != _Phase.look && p != _Phase.wake, calm = Motion.calm(context);
    setState(() {
      if (held != (_phase != _Phase.look && _phase != _Phase.wake)) {
        _from = _lock;
        _lock = held ? lock : null;
        calm ? _move.value = 1 : _move.forward(from: 0);
        _hold.animateTo(held ? 1 : 0, duration: calm ? Duration.zero : null);
      }
      _phase = p;
    });
    if (p == _Phase.no && !calm) _no.forward(from: 0);
    _run();
  }

  /// The two loops run only while they are seen: the light while looking, the beat while looking or checking.
  void _run() {
    final calm = Motion.calm(context), looking = _phase == _Phase.look && !calm;
    if (looking && !_pass.isAnimating) _pass.repeat();
    if (!looking) _pass.stop();
    if (!calm && (looking || _phase == _Phase.check)) {
      _beat.repeat(reverse: true, period: Duration(milliseconds: looking ? 1300 : 450));
    } else {
      _beat.value = 0;
    }
  }

  Future<void> _found(BarcodeCapture cap) async {
    final code = cap.barcodes.firstOrNull, text = code?.rawValue;
    if (code == null || text == null || _phase != _Phase.look) return;
    // The same code stays in view for a while: it is looked up once.
    final now = DateTime.now(), again = text == _last && now.difference(_seen) < _forget;
    _seen = now;
    // A page this scanner opened can lie on top of it, with the camera still running underneath.
    if (again || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _last = text;
    final turned = const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight].contains(_cam.value.deviceOrientation);
    _go(_Phase.check, lock: lockOn(code.corners, turned ? cap.size.flipped : cap.size, _box));
    unawaited(HapticFeedback.mediumImpact());
    final next = await widget.onCode(text);
    _go(next == null ? _Phase.no : _Phase.ok);
    await Future.delayed(next == null ? _showNo : _showOk);
    if (!mounted) return;
    next?.call();
    _seen = DateTime.now();
    _go(_Phase.look); // also after a page was opened: this one is still here when they come back
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 440),
        child: AspectRatio(
          aspectRatio: 10 / 11,
          child: ColoredBox(
            color: c.menu,
            child: _trouble != null
                ? _blocked(context)
                : LayoutBuilder(builder: (context, room) {
                    _box = room.biggest;
                    final at = _lock?.center ?? _box.center(Offset.zero);
                    return Stack(children: [
                      Positioned.fill(
                        child: MobileScanner(
                          key: ObjectKey(_cam),
                          controller: _cam,
                          onDetect: _found,
                          placeholderBuilder: (_) => const SizedBox.shrink(),
                          errorBuilder: (_, _) => const SizedBox.shrink(),
                        ),
                      ),
                      Positioned.fill(
                        child: IgnorePointer(
                          child: RepaintBoundary(
                            child: CustomPaint(
                              painter: _FramePainter(
                                repaint: _all,
                                pass: _pass,
                                beat: _beat,
                                open: _open,
                                move: _move,
                                hold: _hold,
                                no: _no,
                                phase: _phase,
                                from: _from,
                                lock: _lock,
                                light: c.menuAccent,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (_phase == _Phase.ok)
                        Positioned(
                          left: at.dx - 32,
                          top: at.dy - 32,
                          child: DoneTile(bg: toneColorsOf(context, 'success').$1, fg: toneColorsOf(context, 'success').$2, icon: 'check'),
                        ),
                      if (_light != null) Positioned(top: 12, right: 12, child: _lightButton(_light!)),
                      Positioned(left: 12, right: 12, bottom: 16, child: Center(child: _says())),
                    ]);
                  }),
          ),
        ),
      ),
    );
  }

  Widget _lightButton(bool on) => Semantics(
        toggled: on,
        child: Tooltip(
          message: 'Light',
          child: Press(
            to: .9,
            child: Material(
              color: on ? Colors.white : Z.fg.withValues(alpha: .7),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => unawaited(_cam.toggleTorch()),
                child: SizedBox.square(dimension: 44, child: Center(child: ZIcon('flashlight', size: 20, color: on ? Z.fg : Colors.white))),
              ),
            ),
          ),
        ),
      );

  Widget _says() {
    final text = switch (_phase) {
      _Phase.wake => 'Starting the camera',
      _Phase.look => 'Point at the code on the receipt',
      _Phase.check => 'Checking the code',
      _Phase.ok => 'Code matches',
      _Phase.no => 'That one did not work',
    };
    return Semantics(
      liveRegion: true,
      child: AnimatedSwitcher(
        duration: Motion.of(context, 240),
        switchInCurve: Motion.arrive,
        child: Container(
          key: ValueKey(_phase),
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(color: Z.fg.withValues(alpha: .8), borderRadius: BorderRadius.circular(99)),
          child: Text(text, textAlign: TextAlign.center, style: T.base.copyWith(fontSize: 13.5, fontWeight: FontWeight.w500, color: Colors.white)),
        ),
      ),
    );
  }

  Widget _blocked(BuildContext context) {
    final (text, retry) = switch (_trouble) {
      MobileScannerErrorCode.permissionDenied => ('The camera is blocked. Allow it in the phone settings, or type the code.', true),
      MobileScannerErrorCode.unsupported => ('This phone cannot scan codes. Type the code instead.', false),
      _ => ('The camera did not start. Another app may be using it.', true),
    };
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ZIcon('qr', size: 40, color: Colors.white.withValues(alpha: .5)),
          const SizedBox(height: 18),
          Text(text, textAlign: TextAlign.center, style: T.base.copyWith(color: Colors.white.withValues(alpha: .85))),
          const SizedBox(height: 20),
          // The box is charcoal in both modes, so its buttons are the dark mode's.
          Theme(
            data: buildTheme(Brightness.dark),
            child: Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.center, children: [
              if (retry) ZButton('Try again', variant: BtnVariant.outline, onPressed: _retry),
              ZButton('Type the code', onPressed: widget.onType),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// The frame, the light that passes down it and the shade around it. The website's "Scanner" part of app/globals.css
/// has the same measures.
class _FramePainter extends CustomPainter {
  _FramePainter({
    required Listenable repaint,
    required this.pass,
    required this.beat,
    required this.open,
    required this.move,
    required this.hold,
    required this.no,
    required this.phase,
    required this.from,
    required this.lock,
    required this.light,
  }) : super(repaint: repaint);
  final Animation<double> pass, beat, open, move, hold, no;
  final _Phase phase;
  final Rect? from, lock;
  final Color light;

  static const _step = 13.0;

  @override
  void paint(Canvas canvas, Size size) {
    final half = .31 * size.shortestSide;
    final home = Rect.fromCenter(center: size.center(Offset.zero), width: half * 2, height: half * 2);
    final held = hold.value;

    // Around the frame while looking; over the whole picture, a little, while a code is held.
    if (held < 1) {
      canvas.drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Offset.zero & size)
          ..addRRect(RRect.fromRectAndRadius(home, const Radius.circular(18))),
        Paint()..color = Z.fg.withValues(alpha: .5 * (1 - held)),
      );
    }
    if (held > 0) canvas.drawRect(Offset.zero & size, Paint()..color = Z.fg.withValues(alpha: .45 * held));
    if (phase == _Phase.look && pass.isAnimating) _light(canvas, home, 1 - held);
    _corners(canvas, home);
  }

  /// A line of light with a glow behind it, uncovering rows of dots as it goes.
  void _light(Canvas canvas, Rect r, double show) {
    final t = pass.value, seen = show * (t < .15 ? t / .15 : (t > .75 ? (.9 - t) / .15 : 1.0)).clamp(0, 1);
    if (seen <= 0) return;
    final y = r.top + r.height * 1.05 * const Cubic(.45, .05, .55, .95).transform((t / .9).clamp(0, 1));
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(r, const Radius.circular(18)));
    final trail = r.height / 2, n = (r.width / _step).floor(), side = (r.width - (n - 1) * _step) / 2;
    final dot = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3;
    for (var dy = r.top + side; dy < r.bottom; dy += _step) {
      final behind = (y - dy) / trail;
      if (behind < 0 || behind > 1) continue;
      dot.color = light.withValues(alpha: (1 - behind) * seen);
      canvas.drawPoints(PointMode.points, [for (var i = 0; i < n; i++) Offset(r.left + side + i * _step, dy)], dot);
    }
    final glow = Rect.fromLTRB(r.left, y - 40, r.right, y);
    canvas.drawRect(
      glow,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [light.withValues(alpha: .45 * seen), light.withValues(alpha: 0)],
        ).createShader(glow),
    );
    final line = Rect.fromLTRB(r.left, y - 2, r.right, y), white = Colors.white.withValues(alpha: seen), none = Colors.white.withValues(alpha: 0);
    canvas.drawRect(line, Paint()..shader = LinearGradient(colors: [none, white, white, none], stops: const [0, .25, .75, 1]).createShader(line));
    canvas.restore();
  }

  void _corners(Canvas canvas, Rect home) {
    var r = Rect.lerp(from ?? home, lock ?? home, Motion.arrive.transform(move.value))!;
    final start = Motion.arrive.transform(open.value);
    if (start <= 0) return;
    final grow = (1.35 - .35 * start) * (phase == _Phase.look ? 1 + .035 * Curves.easeInOut.transform(beat.value) : 1);
    r = Rect.fromCenter(center: r.center, width: r.width * grow, height: r.height * grow);
    if (phase == _Phase.no) r = r.shift(Offset(_sway(no.value), 0));
    final colour = switch (phase) {
      _Phase.ok => toneColors('success', Brightness.dark).$2,
      _Phase.no => toneColors('danger', Brightness.dark).$2,
      _ => Colors.white,
    };
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = colour.withValues(alpha: start * (phase == _Phase.check ? 1 - .55 * beat.value : 1));
    r = r.deflate(2);
    const arm = 34.0, round = Radius.circular(18);
    for (final (x, y, sx, sy) in [(r.left, r.top, 1, 1), (r.right, r.top, -1, 1), (r.left, r.bottom, 1, -1), (r.right, r.bottom, -1, -1)]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, y + sy * arm)
          ..lineTo(x, y + sy * 18)
          ..arcToPoint(Offset(x + sx * 18, y), radius: round, clockwise: sx * sy > 0)
          ..lineTo(x + sx * arm, y),
        paint,
      );
    }
  }

  static double _sway(double t) {
    const at = [0.0, -9.0, 8.0, -4.0, 0.0];
    final p = t.clamp(0.0, 1.0) * (at.length - 1), i = p.floor().clamp(0, at.length - 2);
    return at[i] + (at[i + 1] - at[i]) * (p - i);
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.phase != phase || old.from != from || old.lock != lock || old.light != light;
}
