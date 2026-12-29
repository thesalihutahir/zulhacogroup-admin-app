import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/live.dart';
import '../core/widgets.dart';
import '../ui/kit.dart';
import '../ui/motion.dart';
import 'router.dart';

/// An email that goes out in a few seconds and can still be stopped (Outgoing.jsx).
class Going {
  Going(this.draft, this.to);
  final String draft, to;
  int ticks = 18; // half seconds until it goes: the website counts to ten from a moment ago
}

final _going = ValueNotifier<List<Going>>(const []);
OverlayEntry? _bar;

/// Shows "Sending to Amina in 8 seconds, Undo" over every page, then sends it. When the app is left before that, it is
/// sent at once; the website's own five-minute job catches any that were missed.
void sendSoon(BuildContext context, Api api, {required String draft, required String to}) {
  _going.value = [..._going.value.where((x) => x.draft != draft), Going(draft, to)];
  if (_bar?.mounted == true) return;
  final overlay = Overlay.of(context, rootOverlay: true);
  overlay.insert(_bar = OverlayEntry(builder: (_) => _OutgoingBar(api)));
}

void _without(String draft) => _going.value = [for (final x in _going.value) if (x.draft != draft) x];

class _OutgoingBar extends StatefulWidget {
  const _OutgoingBar(this.api);
  final Api api;
  @override
  State<_OutgoingBar> createState() => _OutgoingBarState();
}

class _OutgoingBarState extends State<_OutgoingBar> {
  late final Timer _tick;
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
      for (final x in _going.value.toList()) {
        if (--x.ticks <= 0) _send(x);
      }
      if (mounted) setState(() {});
    });
    _life = AppLifecycleListener(onHide: () => _going.value.toList().forEach(_send));
  }

  @override
  void dispose() {
    _tick.cancel();
    _life.dispose();
    super.dispose();
  }

  void _gone(String draft) {
    _without(draft);
    if (_going.value.isNotEmpty || _bar == null) return;
    _bar!.remove();
    _bar = null;
  }

  void _say(String text, {bool error = false}) {
    final ctx = shellNav.currentContext;
    if (ctx != null && ctx.mounted) toast(ctx, text, error: error);
  }

  Future<void> _send(Going x) async {
    _gone(x.draft);
    try {
      final r = await widget.api.post('/api/admin/mail', {'action': 'sendNow', 'draft': x.draft});
      _say(r['kept'] == false ? 'Sent, but we could not keep a copy here.' : 'Sent.');
      liveChanges.add((what: const {'mailboxes'}, mine: true));
    } catch (e) {
      final lost = e is! ApiError || e.noAnswer;
      _say('Not sent to ${x.to}. ${lost ? 'The connection dropped. Look under Sent before trying again.' : e}', error: true);
    }
  }

  Future<void> _undo(Going x) async {
    _gone(x.draft);
    try {
      await widget.api.post('/api/admin/mail', {'action': 'stop', 'draft': x.draft});
      liveChanges.add((what: const {'mailboxes'}, mine: true));
      final ctx = shellNav.currentContext;
      if (ctx != null && ctx.mounted) await openHref(ctx, '/admin/mail/new?draft=${x.draft}');
    } catch (e) {
      _say('$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = _going.value.firstOrNull;
    if (x == null) return const SizedBox.shrink();
    final left = (x.ticks / 2).ceil(), st = T.base.copyWith(fontSize: 15, color: Colors.white);
    return Positioned(
      left: 16,
      right: 16,
      bottom: MediaQuery.paddingOf(context).bottom + 96, // clear of the buttons at the bottom of a page
      child: Rise(
        child: Center(
          child: Semantics(
            liveRegion: true,
            child: Material(
              color: const Color(0xFF1C1C1C),
              shape: StadiumBorder(side: BorderSide(color: Colors.white.withValues(alpha: .1))),
              elevation: 8,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 4, 6, 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                    child: Text('Sending to ${x.to}${left > 0 ? ' in $left ${left == 1 ? 'second' : 'seconds'}' : ''}',
                        maxLines: 2, overflow: TextOverflow.ellipsis, style: st.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
                    onPressed: () => _undo(x),
                    child: Text('Undo', style: st.copyWith(fontWeight: FontWeight.w600, color: const Color(0xFF7BA6C2))),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
