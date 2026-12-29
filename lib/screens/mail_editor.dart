import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/widgets.dart';
import '../ui/kit.dart';

String _css(Color c) => '#${(c.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';

/// For a script inside a page: nothing in it can end the script early.
String _js(Object? v) => jsonEncode(v).replaceAll('<', r'\u003c').replaceAll('\u2028', r'\u2028').replaceAll('\u2029', r'\u2029');

String _colours(C c) => '--fg:${_css(c.fg)};--bg:${_css(c.card)};--link:${_css(c.link)};--soft:${_css(c.muted)}';

/// The page the words are written in. Only its own script runs, and it can load nothing.
@visibleForTesting
String editorPage(String start, String colours) {
  final pass = base64Url.encode(List.generate(18, (_) => Random.secure().nextInt(256)));
  return '''<!doctype html><html style="$colours"><head><meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'; script-src 'nonce-$pass'">
<meta name="viewport" content="width=device-width,initial-scale=1"><style>
html{background:var(--bg)}body{margin:0;color:var(--fg);font:16px/1.6 sans-serif}
#w{min-height:170px;padding:18px 20px;outline:0;overflow-wrap:anywhere;caret-color:var(--link)}
#w.none:before{content:"Write your email";position:absolute;color:var(--soft);pointer-events:none}
p{margin:0}ul,ol{margin:6px 0 10px;padding-left:24px}li::marker,a{color:var(--link)}
blockquote{margin:8px 0;padding-left:14px;border-left:4px solid}
img{display:block;max-width:100%;max-height:420px;min-height:40px;margin:8px 0;border-radius:12px}
</style></head><body><div id="w" contenteditable role="textbox" aria-multiline="true" aria-label="Your email"></div>
<script nonce="$pass">
const w = document.getElementById('w'), marks = ['bold', 'italic', 'insertUnorderedList', 'insertOrderedList'];
let kept = null, wait = 0;
w.innerHTML = ${_js(start)}.replace(/<img src="cid:([\\w-]+)">/g, '<img data-cid="\$1" alt="">');
document.execCommand('defaultParagraphSeparator', false, 'p');
const idle = document.implementation.createHTMLDocument(''); // where pictures do not load
const html = () => {
  const copy = idle.importNode(w, true);
  for (const i of copy.querySelectorAll('img')) {
    if (!i.dataset.cid) i.remove();
    else { const n = idle.createElement('img'); n.setAttribute('src', 'cid:' + i.dataset.cid); i.replaceWith(n); }
  }
  return copy.innerHTML;
};
const caret = () => {
  if (document.activeElement !== w || !kept) return null;
  let r = kept.getClientRects()[0];
  if (!r) { const n = kept.startContainer; r = (n.nodeType === 1 && n !== w ? n : n.parentElement).getBoundingClientRect(); if (r.height > 60) return null; }
  return r.bottom + scrollY;
};
const tell = (more) => {
  w.classList.toggle('none', !w.textContent.trim() && !w.querySelector('img,li'));
  Words.postMessage(JSON.stringify({ height: Math.ceil(w.getBoundingClientRect().height), caret: caret(), on: marks.filter((m) => document.queryCommandState(m)), ...more }));
};
const soon = () => { cancelAnimationFrame(wait); wait = requestAnimationFrame(() => tell()); };
const typed = () => tell({ html: html() });
const back = () => {
  const now = getSelection();
  if (document.activeElement === w && now.rangeCount && w.contains(now.anchorNode)) return;
  w.focus();
  if (!kept || !w.contains(kept.startContainer)) { kept = document.createRange(); kept.selectNodeContents(w); kept.collapse(false); }
  now.removeAllRanges(); now.addRange(kept);
};
const esc = (s) => { const d = document.createElement('i'); d.textContent = s; return d.innerHTML.replace(/"/g, '&quot;'); };
const run = (c, v) => { back(); document.execCommand(c, false, v); typed(); };
const Z = {
  run,
  link(href, words) { back(); if (String(getSelection())) run('createLink', href); else run('insertHTML', '<a href="' + esc(href) + '">' + esc(words) + '</a>&nbsp;'); },
  picture(key, url) { run('insertHTML', '<img src="' + url + '" data-cid="' + key + '" alt=""><p><br></p>'); },
  show(key, url) { for (const i of w.querySelectorAll('img[data-cid="' + key + '"]')) i.src = url; },
  colours(c) { document.documentElement.style.cssText = c; },
};
window.Z = Z;
document.addEventListener('selectionchange', () => {
  const s = getSelection();
  if (s.rangeCount && w.contains(s.anchorNode)) { kept = s.getRangeAt(0).cloneRange(); soon(); }
});
w.addEventListener('input', typed);
w.addEventListener('blur', soon);
w.addEventListener('paste', (e) => {
  e.preventDefault();
  const t = e.clipboardData.getData('text/plain');
  document.execCommand('insertHTML', false, t.includes('\\n') ? t.split(/\\r?\\n/).map((l) => '<p>' + (esc(l) || '<br>') + '</p>').join('') : esc(t));
});
w.addEventListener('drop', (e) => e.preventDefault());
new ResizeObserver(soon).observe(w);
tell({ ready: true });
</script></body></html>''';
}

/// Where an email is written (Editor.jsx): bold, lists, links and pictures, in Android's own web view. It grows with
/// what is written, and the page around it scrolls so that the cursor stays in sight.
class MailEditor extends StatefulWidget {
  const MailEditor({super.key, required this.start, required this.onType, required this.onMarks, this.onReady});
  final String start;
  final ValueChanged<String> onType; // the words as HTML, each time they change
  final ValueChanged<Set<String>> onMarks; // what is on where the cursor is
  final VoidCallback? onReady;
  @override
  State<MailEditor> createState() => MailEditorState();
}

class MailEditorState extends State<MailEditor> {
  late final WebViewController _web = WebViewController();
  double _height = 206;
  double? _caret;
  bool _begun = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final colours = _colours(C.of(context));
    if (_begun) return _do('Z.colours(${_js(colours)})');
    _begun = true;
    _web
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(C.of(context).card)
      ..enableZoom(false)
      ..addJavaScriptChannel('Words', onMessageReceived: _heard)
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (r) => r.url == 'about:blank' ? NavigationDecision.navigate : NavigationDecision.prevent,
      ))
      ..loadHtmlString(editorPage(widget.start, colours));
  }

  void _heard(JavaScriptMessage m) {
    if (!mounted) return;
    final d = jsonDecode(m.message) as Map, h = (d['height'] as num?)?.toDouble() ?? 0;
    _caret = (d['caret'] as num?)?.toDouble();
    if (h > 0 && h != _height) setState(() => _height = h);
    widget.onMarks({for (final x in d['on'] as List? ?? const []) '$x'});
    if (d['html'] is String) widget.onType(d['html'] as String);
    if (d['ready'] == true) widget.onReady?.call();
    WidgetsBinding.instance.addPostFrameCallback((_) => follow());
  }

  /// Scrolls the page around it until the cursor shows.
  void follow() {
    final y = _caret, box = mounted ? context.findRenderObject() : null, p = mounted ? Scrollable.maybeOf(context)?.position : null;
    if (y == null || box == null || p == null || !p.hasContentDimensions) return;
    final at = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset + min(y, _height);
    final to = at + 20 > p.pixels + p.viewportDimension ? at + 20 - p.viewportDimension : at - 44 < p.pixels ? at - 44 : p.pixels;
    final safe = to.clamp(p.minScrollExtent, p.maxScrollExtent);
    if ((safe - p.pixels).abs() > 1) p.jumpTo(safe);
  }

  void _do(String js) => _web.runJavaScript(js).ignore();
  void run(String command, [String? value]) => _do('Z.run(${_js(command)}, ${_js(value)})');
  void link(String href, String words) => _do('Z.link(${_js(href)}, ${_js(words)})');
  void insert(String html) => run('insertHTML', html);
  void picture(String key, String type, Uint8List bytes) => _do('Z.picture(${_js(key)}, ${_js('data:$type;base64,${base64Encode(bytes)}')})');
  void show(String key, String type, Uint8List bytes) => _do('Z.show(${_js(key)}, ${_js('data:$type;base64,${base64Encode(bytes)}')})');

  @override
  Widget build(BuildContext context) {
    // The phone's graphics chip cannot hold more than about 4,000 dots of it: a longer email scrolls inside.
    final most = min(3600 / MediaQuery.devicePixelRatioOf(context), 1600.0);
    return SizedBox(
      height: min(_height, most),
      child: WebViewWidget(
        key: ValueKey(_height > most),
        controller: _web,
        gestureRecognizers: {if (_height > most) Factory<OneSequenceGestureRecognizer>(VerticalDragGestureRecognizer.new)},
      ),
    );
  }
}

/// "zulhacogroup.com" → "https://zulhacogroup.com"; null when it is not a link we can use (safeLink in core/mail-body.js).
String? safeLink(String v) {
  final t = v.trim();
  if (t.isEmpty || t.contains(RegExp(r'[\s"<>]'))) return null;
  if (RegExp('^(https?://|mailto:|tel:)', caseSensitive: false).hasMatch(t)) return t;
  if (RegExp(r'^[^@/:]+@[^@/:]+\.\w{2,}$').hasMatch(t)) return 'mailto:$t';
  return RegExp(r'^[\w-]+(\.[\w-]+)+([/?#]|$)').hasMatch(t) ? 'https://$t' : null;
}

/// One round button of the bar of tools.
class MailTool extends StatelessWidget {
  const MailTool(this.icon, {super.key, required this.label, required this.onTap, this.on = false});
  final String icon, label;
  final VoidCallback? onTap;
  final bool on;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        toggled: on ? true : null,
        label: label,
        excludeSemantics: true,
        child: Material(
          color: on ? c.tint : Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            canRequestFocus: false, // the cursor stays in the words
            onTap: onTap,
            child: SizedBox(width: 42, height: 48, child: Center(child: ZIcon(icon, size: 20, color: on ? c.link : c.fg))),
          ),
        ),
      ),
    );
  }
}

/// Asks for a web address, then puts it in the words.
Future<void> askLink(BuildContext context, MailEditorState? editor, Future<String?> Function() ask) async {
  final v = await ask();
  if (v == null || v.trim().isEmpty || !context.mounted) return;
  final href = safeLink(v);
  if (href == null) return toast(context, 'That web address does not look right.', error: true);
  editor?.link(href, v.trim());
}
