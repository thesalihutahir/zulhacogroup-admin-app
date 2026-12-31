import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';

final List<OverlayEntry> _toasts = [];

/// The website's toast (feedback.jsx ToastItem): a card at the top with a tone icon, the message and a close
/// button. Success and info stay 4 s, errors 7 s; at most four at once.
void toast(BuildContext context, String text, {bool error = false, bool info = false}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late OverlayEntry e;
  var gone = false;
  void close() {
    if (gone) return;
    gone = true;
    _toasts.remove(e);
    e.remove();
    for (final t in _toasts) {
      t.markNeedsBuild();
    }
  }

  e = OverlayEntry(builder: (ctx) {
    final c = C.of(ctx);
    final i = _toasts.indexOf(e);
    final (icon, tone) = error ? ('error', 'danger') : (info ? ('info', 'info') : ('success', 'success'));
    return Positioned(
      left: 12,
      right: 12,
      top: MediaQuery.of(ctx).padding.top + 12 + i * 76,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 250),
        curve: const Cubic(.22, 1, .36, 1),
        builder: (_, v, child) =>
            Opacity(opacity: v, child: Transform.translate(offset: Offset(0, -8 * (1 - v)), child: Transform.scale(scale: .98 + .02 * v, child: child))),
        child: Semantics(
          liveRegion: true,
          child: Material(
            color: c.card,
            elevation: 0,
            borderRadius: BorderRadius.circular(16),
            child: DecoratedBox(
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), boxShadow: c.shadowMd),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: ZIcon(icon, size: 22, color: toneColorsOf(ctx, tone).$2),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(text, style: T.sm.copyWith(color: c.fg))),
                  GestureDetector(
                    onTap: close,
                    child: Padding(padding: const EdgeInsets.only(left: 8), child: ZIcon('close', size: 16, color: c.muted)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  });
  while (_toasts.length >= 4) {
    _toasts.first.remove();
    _toasts.removeAt(0);
  }
  _toasts.add(e);
  overlay.insert(e);
  Timer(Duration(milliseconds: error ? 7000 : 4000), close);
}

/// Runs a write, shows the website's message on failure, and returns whether it worked.
Future<bool> act(BuildContext context, Future<void> Function() fn, {String? done}) async {
  try {
    await fn();
    if (done != null && context.mounted) toast(context, done);
    return true;
  } catch (e) {
    if (context.mounted) toast(context, e.toString(), error: true);
    return false;
  }
}

/// Signing out always asks first (founders, 31 Dec 2026), as on the website.
Future<void> askSignOut(BuildContext context) async {
  final api = ApiScope.read(context);
  if (await confirmSheet(context,
      title: 'Sign out?',
      message: 'You will need to sign in again to use the app on this phone.',
      confirmLabel: 'Sign out',
      cancelLabel: 'Stay signed in')) {
    await api.signOut();
  }
}

Future<void> callNumber(String phone) => launchUrl(Uri(scheme: 'tel', path: phone));

/// Opens WhatsApp with a Nigerian number written either way (0803…, +234803…, 234803…).
Future<void> whatsapp(String phone, [String? text]) {
  var d = phone.replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('0') && d.length == 11) d = '234${d.substring(1)}';
  final q = text == null ? '' : '?text=${Uri.encodeComponent(text)}';
  return launchUrl(Uri.parse('https://wa.me/$d$q'), mode: LaunchMode.externalApplication);
}

Future<void> openExternal(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
