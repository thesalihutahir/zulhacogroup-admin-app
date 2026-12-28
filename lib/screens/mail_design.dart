import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/widgets.dart';
import '../ui/kit.dart';

/// Tells the app how tall the email is, now and as its pictures arrive, and makes a layout wider than the screen fit.
/// It is the only script that runs: the email's own page forbids all others (lib/core/mailboxes.js, mailHead).
const _measure = '''
(() => {
  const root = document.documentElement, body = document.body;
  let width = 0, told = 0;
  const go = () => {
    if (!root.clientWidth) return;
    if (root.clientWidth !== width) body.style.zoom = '';
    width = root.clientWidth;
    if (root.scrollWidth > width + 1) body.style.zoom = (Number(body.style.zoom) || 1) * (width / root.scrollWidth);
    const tall = Math.ceil(root.getBoundingClientRect().height);
    if (tall !== told) MailSize.postMessage(String(told = tall));
  };
  new ResizeObserver(go).observe(body);
  addEventListener('resize', go);
  go();
})()''';

/// The whole page of an email: [d] is `design` from the website.
String designPage(Map d, {required bool more, required bool pictures}) =>
    '${pictures || d['held'] == null ? d['head'] : d['held']}${d['fold'] != null && !more ? d['fold'] : ''}${d['html']}';

/// An email as its sender designed it, in Android's own web view. Nothing in it can run, and a link opens in the
/// phone's browser. A very long email shows its beginning here and opens whole on a page of its own.
class MailDesign extends StatefulWidget {
  const MailDesign(this.page, {super.key, this.whole = false});
  final String page;
  final bool whole; // fills the screen and scrolls by itself
  @override
  State<MailDesign> createState() => _MailDesignState();
}

class _MailDesignState extends State<MailDesign> {
  late final WebViewController _web = WebViewController();
  double? _height;
  Timer? _late; // not measured in time: the first part is shown, with the button for the rest

  @override
  void initState() {
    super.initState();
    _web
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..enableZoom(widget.whole)
      ..addJavaScriptChannel('MailSize', onMessageReceived: (m) {
        final h = double.tryParse(m.message);
        _late?.cancel();
        if (h != null && h > 0 && mounted) setState(() => _height = h);
      })
      ..setNavigationDelegate(NavigationDelegate(
        // Early enough not to wait for slow pictures.
        onProgress: (p) => p >= 60 ? _run() : null,
        onPageFinished: (_) => _run(),
        onNavigationRequest: (r) {
          // A link to a place in the same email. Nothing else opens in here: another page could run scripts.
          if (r.url == 'about:blank' || r.url.startsWith('about:blank#')) return NavigationDecision.navigate;
          if (r.isMainFrame && RegExp('^(https?|mailto|tel|sms|whatsapp):', caseSensitive: false).hasMatch(r.url)) {
            openExternal(r.url).ignore();
          }
          return NavigationDecision.prevent;
        },
      ))
      ..loadHtmlString(widget.page);
    if (!widget.whole) _late = Timer(const Duration(seconds: 8), () => setState(() => _height = double.maxFinite));
  }

  @override
  void dispose() {
    _late?.cancel();
    super.dispose();
  }

  void _run() => _web.runJavaScript('if (document.body && !window.zMeasured) { window.zMeasured = true; $_measure }').ignore();

  @override
  void didUpdateWidget(MailDesign old) {
    super.didUpdateWidget(old);
    if (old.page != widget.page) _web.loadHtmlString(widget.page);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.whole) {
      return WebViewWidget(controller: _web, gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)});
    }
    // One picture of the page is kept by the phone's graphics chip, which cannot hold more than about 4,000 dots.
    final most = min(3600 / MediaQuery.devicePixelRatioOf(context), 1600.0), h = _height;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Stack(children: [
        SizedBox(height: min(h ?? 160, most), child: WebViewWidget(controller: _web)),
        if (h == null) const Positioned.fill(child: ColoredBox(color: Colors.white, child: Center(child: CircularProgressIndicator()))),
      ]),
      if (h != null && h > most)
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: ZButton('See the whole email', size: 'sm', variant: BtnVariant.soft, onPressed: () => Navigator.of(context, rootNavigator: true)
                .push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => _WholeEmail(widget.page)))),
          ),
        ),
    ]);
  }
}

class _WholeEmail extends StatelessWidget {
  const _WholeEmail(this.page);
  final String page;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Column(children: [
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  icon: const ZIcon('close', size: 20, color: Colors.black)),
            ),
            Expanded(child: MailDesign(page, whole: true)),
          ]),
        ),
      );
}
