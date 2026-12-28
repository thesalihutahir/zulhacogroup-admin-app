import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'books.dart' show saveDownload;
import 'mail_design.dart';
import 'page.dart';
import 'router.dart';

const _empty = {
  'inbox': ('No email waiting', 'New email shows here as it arrives.'),
  'sent': ('Nothing sent yet', 'Emails sent from here are kept in this list.'),
  'done': ('Nothing here yet', 'Emails you have finished with move here.'),
  'bin': ('The bin is empty', 'Emails stay in the bin for 30 days, then they are deleted.'),
};

/// /admin/mail (MailList.jsx): the conversations of one or all of the person's company addresses.
/// Data: GET /api/app/mail.
class MailPage extends StatefulWidget {
  const MailPage({super.key, this.box, this.view});
  final String? box, view;
  @override
  State<MailPage> createState() => _MailPageState();
}

class _MailPageState extends State<MailPage> {
  final _page = GlobalKey<DataPageState>();
  late String _box = widget.box ?? 'all', _view = widget.view ?? 'inbox';
  String _q = '';

  String get _asked => '$_box/$_view';

  Future<Map<String, dynamic>> _load(BuildContext ctx) async {
    final api = ApiScope.read(ctx);
    while (true) {
      final asked = _asked;
      final r = Map<String, dynamic>.from(await api.get('/api/app/mail', {'box': _box, 'view': _view}) as Map);
      if (asked == _asked || !mounted) return {...r, 'asked': asked}; // another list was chosen while this one loaded
    }
  }

  void _go(String box, String view) {
    setState(() => (_box = box, _view = view, _q = ''));
    _page.currentState?.reload();
  }

  Future<void> _open(String href) async {
    await openHref(context, href);
    if (mounted) _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/mail',
        load: _load,
        builder: (context, d, reload) {
          final c = C.of(context);
          final boxes = List<Map>.from(d['boxes'] ?? const []), items = List<Map>.from(d['items'] ?? const []);
          final q = _q.trim().toLowerCase();
          final shown = [
            for (final m in items)
              if (q.isEmpty || '${m['who']} ${m['email']} ${m['subject']} ${m['preview']}'.toLowerCase().contains(q)) m,
          ];
          final none = _empty[_view] ?? _empty['inbox']!;
          return [
            PageHeader(
              title: 'Email',
              tools: const ['search', 'bell'],
              action: boxes.isEmpty
                  ? null
                  : ZButton('New email', icon: 'edit', onPressed: () => _open('/admin/mail/new${_box == 'all' ? '' : '?box=$_box'}')),
            ),
            if ((d['claims'] as List? ?? const []).isNotEmpty) _ConnectOwn(List<Map>.from(d['claims']), done: (b) => _go(b, 'inbox')),
            if (d['noOwn'] == true && boxes.isNotEmpty)
              Text('You have no address of your own yet. The CEO can add one on your page under Settings, Staff.', style: T.sm.copyWith(color: c.muted)),
            if (boxes.isEmpty)
              const EmptyState(icon: 'mail', title: 'No address yet', body: 'None of the company’s addresses is yours to use. Ask the CEO.')
            else ...[
              if (boxes.length > 1)
                Segmented(
                  items: [('all', 'All'), for (final b in boxes) ('${b['id']}', '${b['label']}')],
                  current: _box,
                  badges: {'all': (d['unread'] as num?)?.toInt() ?? 0, for (final b in boxes) '${b['id']}': (b['unread'] as num?)?.toInt() ?? 0},
                  onChanged: (b) => _go(b, _view),
                ),
              Wrap(spacing: 4, children: [
                for (final v in List<Map>.from(d['views'] ?? const []))
                  Semantics(
                    selected: v['id'] == _view,
                    child: TextButton(
                      style: TextButton.styleFrom(minimumSize: const Size(44, 44), padding: const EdgeInsets.symmetric(horizontal: 8)),
                      onPressed: () => _go(_box, '${v['id']}'),
                      child: Text('${v['label']}',
                          style: T.base.copyWith(
                              fontWeight: v['id'] == _view ? FontWeight.w600 : FontWeight.w400, color: v['id'] == _view ? c.fg : c.muted)),
                    ),
                  ),
              ]),
              if (d['asked'] != _asked)
                const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
              else ...[
                if (items.length > 5) ZSearchField(key: ValueKey(_asked), pill: true, hint: 'Name, address or words', onChanged: (v) => setState(() => _q = v)),
                if (shown.isEmpty)
                  EmptyState(icon: 'mail', title: q.isEmpty ? none.$1 : 'Nothing found', body: q.isEmpty ? none.$2 : 'Try another name or word.')
                else
                  Items(children: [
                    for (final m in shown) _Row(m, box: _box == 'all' && boxes.length > 1, sent: _view == 'sent', onTap: () => _open('${m['href']}')),
                  ]),
              ],
            ],
          ];
        },
      );
}

/// For a director whose own company address is not on this page yet (ConnectOwn.jsx): a code sent to the private email the
/// address is listed with shows it is theirs.
class _ConnectOwn extends StatefulWidget {
  const _ConnectOwn(this.claims, {required this.done});
  final List<Map> claims;
  final ValueChanged<String> done;
  @override
  State<_ConnectOwn> createState() => _ConnectOwnState();
}

class _ConnectOwnState extends State<_ConnectOwn> {
  String? _busy;
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _start(Map b) async {
    final api = ApiScope.read(context), done = widget.done;
    setState(() => _busy = '${b['id']}');
    final sent = await act(context, () => api.post('/api/admin/mail', {'action': 'claim', 'box': b['id']}));
    if (!mounted) return;
    setState(() => _busy = null);
    if (!sent) return;
    _code.clear();
    final ok = await actionDrawer(context,
        title: 'Type the code',
        sheet: true,
        submit: 'Connect',
        ready: () => _code.text.trim().length >= 6,
        run: (ctx) => act(ctx, () => api.post('/api/admin/mail', {'action': 'claimed', 'code': _code.text}), done: 'Your own inbox is ready.'),
        body: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('We sent a code to the private email listed for ${b['address']}. Look in Spam too.', style: T.base),
              const SizedBox(height: 14),
              Field(label: 'Code', child: ZInput(controller: _code, keyboard: TextInputType.number, autofocus: true, autofill: const [AutofillHints.oneTimeCode], onChanged: (_) => set(() {}))),
            ]));
    if (ok) done('${b['id']}');
  }

  @override
  Widget build(BuildContext context) => ZCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Connect your own inbox', style: T.base.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text('Choose your address. We send a code to the private email it is listed with, to be sure it is you.', style: T.sm.copyWith(color: C.of(context).muted)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final b in widget.claims)
              ZButton('${'${b['address']}'.split('@').first}@',
                  size: 'sm', variant: BtnVariant.soft, loading: _busy == b['id'], onPressed: _busy != null ? null : () => _start(b)),
          ]),
        ]),
      );
}

/// Today the time, before that the day: "8:58 PM", "yesterday", "12 Dec".
String _short(int? ms) {
  final p = fmtWhen(ms).split(', ');
  return p.first == 'today' ? p.last : p.first;
}

class _Row extends StatelessWidget {
  const _Row(this.m, {required this.box, required this.sent, required this.onTap});
  final Map m;
  final bool box, sent;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context), fresh = m['unread'] == true, small = T.sm.copyWith(fontSize: 13, height: 1.375, color: c.muted);
    Text line(String s, TextStyle st) => Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: st);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Avatar(name: '${m['who']}'.replaceFirst(RegExp('^To '), ''), size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: line('${m['who']}', T.base.copyWith(fontSize: 15, height: 1.3, fontWeight: fresh ? FontWeight.w700 : FontWeight.w500, color: c.fg))),
                const SizedBox(width: 8),
                Text(_short((m['at'] as num?)?.toInt()), style: small),
              ]),
              Row(children: [
                Expanded(child: line('${m['subject']}', T.sm.copyWith(fontSize: 14, height: 1.35, fontWeight: fresh ? FontWeight.w600 : FontWeight.w400, color: c.fg))),
                if (m['files'] == true) ...[const SizedBox(width: 8), Semantics(label: 'Has files', child: ZIcon('clip', size: 15, color: c.muted))],
                if (fresh) ...[
                  const SizedBox(width: 8),
                  Semantics(
                    label: 'Not read',
                    child: Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: c.link)),
                  ),
                ],
              ]),
              line('${box ? '${m['boxLabel']} ' : ''}${m['replied'] == true && !sent ? 'You: ' : ''}${m['preview']}', small),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// /admin/mail/{box}/{id} (MailThread.jsx): one conversation, then the buttons. An email shows as its sender designed
/// it (mail_design.dart). Data: GET /api/app/mail/thread.
class MailThreadPage extends StatefulWidget {
  const MailThreadPage({super.key, required this.box, required this.id});
  final String box, id;
  @override
  State<MailThreadPage> createState() => _MailThreadPageState();
}

class _MailThreadPageState extends State<MailThreadPage> {
  bool _busy = false;
  String? _read; // the newest message already marked as read

  Future<Map<String, dynamic>> _load(BuildContext ctx) async {
    final api = ApiScope.read(ctx);
    final t = Map<String, dynamic>.from(await api.get('/api/app/mail/thread', {'box': widget.box, 'id': widget.id}) as Map);
    final newest = '${(t['messages'] as List?)?.lastOrNull?['id']}';
    // Opening it is reading it. Told once for each new message.
    if (t['unread'] == true && _read != newest) {
      _read = newest;
      unawaited(api
          .post('/api/admin/mail', {'action': 'read', 'box': widget.box, 'id': widget.id})
          .then<void>((_) {}, onError: (_) => _read = null)); // tried again when the page next loads
    }
    return t;
  }

  Future<void> _move(String action, String done, {bool leave = true}) async {
    setState(() => _busy = true);
    final api = ApiScope.read(context);
    final ok = await act(context, () => api.post('/api/admin/mail', {'action': action, 'box': widget.box, 'id': widget.id}), done: done);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok && leave) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/mail/${widget.box}/${widget.id}',
        load: _load,
        builder: (context, t, reload) {
          final messages = List<Map>.from(t['messages'] ?? const []), place = '${t['place']}';
          final cc = List.from(t['reply']?['cc'] ?? const []);
          return [
            PageHeader(title: '${t['subject']}', sub: '${t['box']?['address'] ?? ''}'),
            for (final (i, m) in messages.indexed) _Message(m, key: ValueKey(m['id']), open: i >= messages.length - 2),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (cc.isNotEmpty) ZButton('Reply to all', size: 'sm', variant: BtnVariant.soft, onPressed: _busy ? null : () => _reply(t, true, reload)),
              if (place == 'done' || place == 'bin')
                ZButton('Move to inbox', size: 'sm', variant: BtnVariant.soft, onPressed: _busy
                    ? null
                    : () async {
                        await _move('inbox', 'Back in the inbox.', leave: false);
                        await reload();
                      }),
              if (place != 'bin') ...[
                ZButton('Mark as not read', size: 'sm', variant: BtnVariant.soft, onPressed: _busy ? null : () => _move('unread', 'Marked as not read.')),
                ZButton('Delete', icon: 'trash', size: 'sm', variant: BtnVariant.soft, onPressed: _busy ? null : () => _move('bin', 'Moved to the bin.')),
              ],
            ]),
          ];
        },
        foot: (context, t, reload) => FootBar([
          ZButton('Reply', icon: 'send', onPressed: _busy ? null : () => _reply(t, false, reload)),
          if (t['place'] != 'done' && t['place'] != 'bin')
            ZButton('Done', icon: 'check', variant: BtnVariant.outline, onPressed: _busy ? null : () => _move('done', 'Moved to Done.')),
        ]),
      );

  Future<void> _reply(Map t, bool all, Future<void> Function() reload) async {
    final sent = await (shellNav.currentState ?? Navigator.of(context)).push(pageRoute<String>('/admin/mail/reply', ComposePage(
      box: widget.box,
      thread: widget.id,
      subject: '${t['subject']}',
      to: List.from(t['reply']?['to'] ?? const []).join(', '),
      cc: all ? List.from(t['reply']?['cc'] ?? const []).join(', ') : '',
      from: '${t['box']?['address'] ?? ''}',
    )));
    if (sent != null && mounted) await reload();
  }
}

class _Message extends StatefulWidget {
  const _Message(this.m, {super.key, required this.open});
  final Map m;
  final bool open;
  @override
  State<_Message> createState() => _MessageState();
}

class _MessageState extends State<_Message> {
  late bool _open = widget.open;
  bool _more = false, _pictures = false;
  // Kept from the first load: the addresses of its pictures are new each time, and the email would blink.
  late final Map? _design = widget.m['design'] as Map?;

  @override
  Widget build(BuildContext context) {
    final c = C.of(context), m = widget.m, small = T.sm.copyWith(fontSize: 13, height: 1.4, color: c.muted);
    final to = [...m['to'] as List? ?? const [], ...m['cc'] as List? ?? const []].join(', '), bcc = List.from(m['bcc'] ?? const []);
    final who = m['mine'] == true && '${m['by'] ?? ''}'.isNotEmpty ? 'Sent by ${m['by']}' : '${m['email']}';
    final d = _design, earlier = d == null ? '${m['quote'] ?? ''}'.trim().isNotEmpty : d['fold'] != null;
    final text = '${m['text'] ?? ''}'.trim(), quote = '${m['quote'] ?? ''}'.trim(), files = List<Map>.from(m['files'] ?? const []);
    final warn = toneColorsOf(context, 'warning');
    return ZCard(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          button: true,
          expanded: _open,
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Avatar(name: '${m['from']}', size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${m['from']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: c.fg)),
                    Text(_open ? '$who to ${to.isEmpty ? 'us' : to}' : text.replaceAll(RegExp(r'\s+'), ' '),
                        maxLines: _open ? 3 : 1, overflow: TextOverflow.ellipsis, style: small),
                    if (_open) Text('${m['when']}', style: small),
                  ]),
                ),
              ]),
            ),
          ),
        ),
        if (_open)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (m['sender'] == 'no') ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: warn.$1, borderRadius: BorderRadius.circular(16)),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    ZIcon('alert', size: 18, color: warn.$2),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                          'We could not confirm who sent this. Do not pay, sign in or share anything because of it until you have called them.',
                          style: T.sm.copyWith(color: warn.$2)),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
              ],
              if (bcc.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('Hidden copy to ${bcc.join(', ')}', style: small)),
              if (d == null) _Words(text.isEmpty ? 'This email has no words.' : text),
              if (d?['held'] != null && !_pictures)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: ZButton('Show pictures', icon: 'image', size: 'sm', variant: BtnVariant.soft, onPressed: () => setState(() => _pictures = true)),
                ),
            ]),
          ),
        // Edge to edge, as the sender designed it.
        if (_open && d != null) MailDesign(designPage(d, more: _more, pictures: _pictures)),
        if (_open)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (m['note'] != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text('${m['note']}', style: small)),
              if (earlier) ...[
                const SizedBox(height: 12),
                ZButton(_more ? 'Hide earlier messages' : 'Show earlier messages',
                    size: 'sm', variant: BtnVariant.soft, onPressed: () => setState(() => _more = !_more)),
                if (_more && d == null) Padding(padding: const EdgeInsets.only(top: 12), child: SelectableText(quote, style: small)),
              ],
              for (final f in files) Padding(padding: const EdgeInsets.only(top: 10), child: _FileRow(f)),
            ]),
          ),
      ]),
    );
  }
}

/// shortLink (mailboxes.js): a very long web address, as in emails sent by machines, is shown short.
String _shortLink(String url) {
  if (url.length <= 70) return url;
  final s = url.replaceFirst(RegExp(r'^https?://(www\.)?', caseSensitive: false), '').replaceFirst(RegExp(r'[?#].*$'), '');
  return '${s.length > 45 ? s.substring(0, 45) : s}…';
}

/// The words, which can be selected; web addresses in them open in the browser.
class _Words extends StatefulWidget {
  const _Words(this.text);
  final String text;
  @override
  State<_Words> createState() => _WordsState();
}

class _WordsState extends State<_Words> {
  static final _link = RegExp(r'https?://[^\s<>]+[^\s<>.,;:!?)\]]');
  final _taps = <TapGestureRecognizer>[];
  void _clear() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final c = C.of(context), spans = <InlineSpan>[];
    var from = 0;
    for (final l in _link.allMatches(widget.text)) {
      final tap = TapGestureRecognizer()..onTap = () => openExternal(l[0]!);
      _taps.add(tap);
      spans
        ..add(TextSpan(text: widget.text.substring(from, l.start)))
        ..add(TextSpan(text: _shortLink(l[0]!), recognizer: tap, style: TextStyle(color: c.link, decoration: TextDecoration.underline)));
      from = l.end;
    }
    spans.add(TextSpan(text: widget.text.substring(from)));
    return SelectableText.rich(TextSpan(children: spans), style: T.base.copyWith(fontSize: 15, height: 1.55, color: c.fg));
  }
}

String _size(num? n) => (n ?? 0) >= 1048576 ? '${(n! / 1048576).toStringAsFixed(1)} MB' : '${((n ?? 0) / 1024).round().clamp(1, 1024)} KB';

/// An attachment: a picture opens, any other file is saved to the phone.
class _FileRow extends StatelessWidget {
  const _FileRow(this.f);
  final Map f;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context), picture = f['picture'] == true && f['view'] != null;
    return Material(
      color: c.tint,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => picture
            ? Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => _PicturePage(f)))
            : saveDownload(context, '${f['url']}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            ZIcon(picture ? 'image' : 'file', size: 20, color: c.link),
            const SizedBox(width: 10),
            Expanded(
                child: Text('${f['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.sm.copyWith(fontWeight: FontWeight.w500, color: c.fg))),
            const SizedBox(width: 8),
            Text(_size(f['size'] as num?), style: T.sm.copyWith(fontSize: 13, color: c.muted)),
          ]),
        ),
      ),
    );
  }
}

class _PicturePage extends StatefulWidget {
  const _PicturePage(this.f);
  final Map f;
  @override
  State<_PicturePage> createState() => _PicturePageState();
}

class _PicturePageState extends State<_PicturePage> {
  late final Future<Uint8List> _bytes = _load();
  Future<Uint8List> _load() async {
    final u = Uri.parse('${widget.f['view']}');
    return (await ApiScope.read(context).download(u.path, u.queryParameters)).bytes;
  }

  @override
  Widget build(BuildContext context) {
    Widget button(String icon, String label, VoidCallback onTap) => IconButton(
        tooltip: label, onPressed: onTap, constraints: const BoxConstraints(minWidth: 48, minHeight: 48), icon: ZIcon(icon, size: 20, color: Colors.white));
    Widget say(String s) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(s, textAlign: TextAlign.center, style: T.base.copyWith(color: Colors.white))));
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
            child: Row(children: [
              Expanded(child: Text('${widget.f['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.base.copyWith(color: Colors.white))),
              button('download', 'Save to this phone', () => saveDownload(context, '${widget.f['url']}')),
              button('close', 'Close', () => Navigator.of(context).pop()),
            ]),
          ),
          Expanded(
            child: FutureBuilder(
              future: _bytes,
              builder: (_, s) => s.hasError
                  ? say('${s.error}')
                  : !s.hasData
                      ? const Center(child: CircularProgressIndicator(color: Colors.white))
                      : InteractiveViewer(
                          maxScale: 6,
                          child: SizedBox.expand(
                            child: Image.memory(s.data!, fit: BoxFit.contain, errorBuilder: (_, _, _) => say('This picture cannot be shown here. Save it instead.')),
                          ),
                        ),
            ),
          ),
        ]),
      ),
    );
  }
}

const _most = 15 * 1048576, _many = 10; // lib/mail.js

/// A file for the email being written, and how far it has gone.
class MailFile {
  MailFile(this.name, this.size, this.read);
  final String name;
  final int size;
  final Future<Uint8List> Function() read;
  double done = 0;
  String? receipt;
}

/// What was being written, kept while the app is open: by person and conversation ("new" for a new email). A new email
/// comes back whole, with the address it is from; an answer gets its people from the button that opened it.
final _drafts = <String, ({String box, String to, String cc, String bcc, String subject, String body})>{};

/// Writing an email (Composer.jsx): a new one, or an answer when there is a [thread]. Gives back the conversation's id.
class ComposePage extends StatefulWidget {
  const ComposePage({super.key, this.box, this.thread, this.subject = '', this.to = '', this.cc = '', this.from = '', this.pick});
  final String? box, thread;
  final String subject, to, cc, from;

  /// Tests put their own file picker here.
  final Future<List<MailFile>> Function()? pick;
  @override
  State<ComposePage> createState() => _ComposePageState();
}

class _ComposePageState extends State<ComposePage> {
  late final Api _api = ApiScope.read(context);
  late final String _slot = '${_api.me?['email']}|${widget.thread ?? 'new'}';
  late final _draft = _drafts[_slot];
  late final _to = TextEditingController(text: widget.to.isNotEmpty ? widget.to : _draft?.to ?? '');
  late final _cc = TextEditingController(text: widget.cc.isNotEmpty || !_new ? widget.cc : _draft?.cc ?? '');
  late final _bcc = TextEditingController(text: _new ? _draft?.bcc ?? '' : '');
  late final _subject = TextEditingController(text: _draft?.subject ?? '');
  late final _body = TextEditingController(text: _draft?.body ?? '');
  late bool _copies = _cc.text.isNotEmpty || _bcc.text.isNotEmpty;
  late String _box = (_new ? _draft?.box : null) ?? widget.box ?? '';
  final _files = <MailFile>[];
  bool _busy = false;

  bool get _new => widget.thread == null;

  @override
  void dispose() {
    for (final t in [_to, _cc, _bcc, _subject, _body]) {
      t.dispose();
    }
    super.dispose();
  }

  void _keep([String? _]) => _body.text.trim().isEmpty && _subject.text.trim().isEmpty
      ? _drafts.remove(_slot)
      : _drafts[_slot] = (box: _box, to: _to.text, cc: _cc.text, bcc: _bcc.text, subject: _subject.text, body: _body.text);

  static Future<List<MailFile>> _choose() async => [
        for (final f in await FilePicker.pickFiles(type: FileType.any)) MailFile(f.name, await f.xFile.length(), f.xFile.readAsBytes),
      ];

  Future<void> _attach() async {
    List<MailFile> got;
    try {
      got = await (widget.pick ?? _choose)();
    } catch (_) {
      if (mounted) toast(context, 'The files could not be opened.', error: true);
      return;
    }
    if (!mounted) return;
    var total = _files.fold(0, (n, f) => n + f.size);
    final fresh = <MailFile>[];
    for (final f in got) {
      if (_files.length + fresh.length >= _many) {
        toast(context, 'Up to $_many files in one email.', info: true);
        break;
      }
      if (total + f.size > _most) {
        toast(context, '${f.name} does not fit. The files in one email can be up to 15 MB together.', error: true);
        continue;
      }
      total += f.size;
      fresh.add(f);
    }
    setState(() => _files.addAll(fresh));
    fresh.forEach(_upload);
  }

  Future<void> _upload(MailFile f) async {
    try {
      final receipt = await _api.uploadToMail(f.name, await f.read(), onProgress: (p) {
        if (mounted && (p == 1 || p - f.done > .04)) setState(() => f.done = p);
      });
      if (mounted) setState(() => f.receipt = receipt);
    } catch (e) {
      if (!mounted) return;
      toast(context, '${f.name}: ${e is ApiError ? e : 'could not be read.'}', error: true);
      setState(() => _files.remove(f));
    }
  }

  Future<void> _send() async {
    final wrong = _to.text.trim().isEmpty
        ? 'Add who it is for.'
        : _new && _subject.text.trim().isEmpty
            ? 'Add a subject.'
            : _body.text.trim().isEmpty && _files.isEmpty
                ? 'Write a message first.'
                : null;
    if (wrong != null) return toast(context, wrong, error: true);
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      final r = await _api.post('/api/admin/mail', {
        'action': 'send',
        'box': _box,
        'thread': widget.thread,
        'to': _to.text,
        'cc': _cc.text,
        'bcc': _bcc.text,
        'subject': _subject.text,
        'body': _body.text,
        'files': [for (final f in _files) f.receipt],
      });
      _drafts.remove(_slot);
      if (!mounted) return;
      toast(context, r['kept'] == false ? 'Sent, but we could not keep a copy here.' : 'Sent.');
      Navigator.of(context).pop('${r['id']}');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      // Without an answer from the website it may have gone out.
      final lost = e is! ApiError || e.noAnswer;
      toast(context, lost ? 'The connection dropped. Look under Sent before trying again: it may have gone out.' : '$e', error: true);
    }
  }

  Widget _foot() {
    final waiting = _files.any((f) => f.receipt == null);
    return FootBar([
      ZButton(waiting ? 'Adding files…' : 'Send', icon: 'send', loading: _busy, onPressed: _busy || waiting ? null : _send),
      ZButton('Attach', icon: 'clip', variant: BtnVariant.outline, onPressed: _busy ? null : _attach),
    ]);
  }

  List<Widget> _form(List<Map> boxes) {
    final c = C.of(context);
    Widget address(String label, TextEditingController t, {String? hint}) =>
        Field(label: label, hint: hint, child: ZInput(controller: t, keyboard: TextInputType.emailAddress, onChanged: _keep));
    return [
      PageHeader(title: _new ? 'New email' : 'Reply', sub: _new ? null : widget.subject, close: true),
      ZCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (boxes.length > 1) ...[
            Field(
              label: 'From',
              child: ZSelect(
                title: 'From',
                value: _box,
                options: [for (final b in boxes) (value: '${b['id']}', label: '${b['address']}')],
                onChanged: (v) {
                  setState(() => _box = v);
                  _keep();
                },
              ),
            ),
            const SizedBox(height: 16),
          ] else ...[
            Text('From ${boxes.isEmpty ? widget.from : boxes.first['address']}', style: T.sm.copyWith(color: c.muted)),
            const SizedBox(height: 14),
          ],
          address('To', _to, hint: _new ? 'For more than one person, put a comma between the addresses.' : null),
          const SizedBox(height: 16),
          if (_copies) ...[
            address('Copy to', _cc),
            const SizedBox(height: 16),
            address('Hidden copy to', _bcc),
          ] else
            Align(
              alignment: Alignment.centerLeft,
              child: ZButton('Add copies', size: 'sm', variant: BtnVariant.soft, onPressed: () => setState(() => _copies = true)),
            ),
          const SizedBox(height: 16),
          if (_new) ...[
            Field(label: 'Subject', child: ZInput(controller: _subject, onChanged: _keep)),
            const SizedBox(height: 16),
          ],
          Field(
            label: 'Message',
            hint: 'Our name and web address are added underneath.',
            child: ZInput(controller: _body, lines: 8, onChanged: _keep),
          ),
          for (final f in _files)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.only(left: 14),
              decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                ZIcon('file', size: 18, color: c.link),
                const SizedBox(width: 10),
                Expanded(child: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.sm.copyWith(fontWeight: FontWeight.w500, color: c.fg))),
                const SizedBox(width: 8),
                Text(f.receipt != null ? _size(f.size) : '${(f.done * 100).round()}%', style: T.sm.copyWith(fontSize: 13, color: c.muted)),
                RoundButton('close', label: 'Remove ${f.name}', onTap: _busy ? null : () => setState(() => _files.remove(f))),
              ]),
            ),
        ]),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (!_new) return PageList(path: '/admin/mail/reply', foot: _foot(), children: _form(const []));
    return DataPage(
      path: '/admin/mail/new',
      load: (ctx) async {
        final r = Map<String, dynamic>.from(await _api.get('/api/app/mail', {'box': _box.isEmpty ? 'all' : _box}) as Map);
        final boxes = List<Map>.from(r['boxes'] ?? const []);
        if (boxes.isNotEmpty && !boxes.any((b) => b['id'] == _box)) _box = '${boxes.first['id']}';
        return {'boxes': boxes};
      },
      builder: (context, d, reload) => _form(List<Map>.from(d['boxes'] as List)),
      foot: (context, d, reload) => _foot(),
    );
  }
}
