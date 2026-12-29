import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../core/live.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'books.dart' show saveDownload;
import 'mail_answers.dart';
import 'mail_design.dart';
import 'mail_parts.dart';
import 'mail_write.dart';
import 'page.dart';
import 'router.dart';

const _said = {
  'done': 'Moved to Done.',
  'bin': 'Moved to the bin.',
  'spam': 'Moved to spam.',
  'snooze': 'Hidden until then.',
  'block': 'Blocked. Their emails go to spam from now on.',
  'inbox': 'Back in the inbox.',
  'unread': 'Marked as not read.',
};

/// /admin/mail/{box}/{id} (Conversation.jsx): one conversation: who is answering, the customer, every message as its
/// sender designed it (mail_design.dart), the staff notes, then the buttons. Data: GET /api/app/mail/thread.
class MailThreadPage extends StatefulWidget {
  const MailThreadPage({super.key, required this.box, required this.id});
  final String box, id;
  @override
  State<MailThreadPage> createState() => _MailThreadPageState();
}

class _MailThreadPageState extends State<MailThreadPage> {
  bool _busy = false;
  bool? _star; // what was just tapped, until the page has it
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
          .then<void>((_) => liveChanges.add((what: const {'inbox'}, mine: false)), onError: (_) => _read = null)); // tried again when the page next loads
    }
    return t;
  }

  /// Does it and says so. [leave]: the conversation is no longer where it was opened from.
  Future<void> _do(String action, {Map<String, dynamic> more = const {}, String? done, bool leave = true, Future<void> Function()? reload}) async {
    setState(() => _busy = true);
    final api = ApiScope.read(context);
    final ok = await act(context, () => api.post('/api/admin/mail', {'action': action, 'box': widget.box, 'id': widget.id, ...more}), done: done ?? _said[action]);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    if (leave) return Navigator.of(context).pop();
    await reload?.call();
  }

  Future<void> _later() async {
    final at = await pickLater(context, title: 'Hide until', confirm: 'Hide it');
    if (at != null && mounted) await _do('snooze', more: {'until': at});
  }

  Future<void> _block(Map t) async {
    final who = t['who'] as Map? ?? const {}, name = '${who['name'] ?? ''}'.isEmpty ? '${who['email'] ?? ''}' : '${who['name']}';
    final ok = await confirmSheet(context,
        title: 'Block $name?', message: 'This and everything they send from now on goes to spam. You can undo it from there.', confirmLabel: 'Block', danger: true);
    if (ok && mounted) await _do('block');
  }

  Future<void> _starIt(bool on) async {
    setState(() => _star = on);
    final api = ApiScope.read(context);
    final ok = await act(context, () => api.post('/api/admin/mail', {'action': on ? 'star' : 'unstar', 'box': widget.box, 'id': widget.id}));
    if (!ok && mounted) setState(() => _star = !on);
  }

  Future<void> _forward(Map t) async {
    setState(() => _busy = true);
    final api = ApiScope.read(context);
    String? draft;
    await act(context, () async {
      final r = await api.post('/api/admin/mail', {'action': 'forward', 'box': widget.box, 'id': widget.id, 'msg': (t['messages'] as List).last['id']});
      draft = '${r['draft']}';
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (draft != null) await openHref(context, '/admin/mail/new?draft=$draft');
  }

  Future<void> _write(Map t, Future<void> Function() reload, {bool all = false, String answer = ''}) async {
    final r = t['reply'] as Map? ?? const {}, draft = t['draft'] as Map?; // the answer begun before, here or on another device
    await (shellNav.currentState ?? Navigator.of(context)).push(pageRoute<void>('/admin/mail/reply', ComposePage(
      box: widget.box,
      thread: widget.id,
      subject: '${t['subject']}',
      to: List.from(r['to'] ?? const []).join(', '),
      cc: all ? List.from(r['cc'] ?? const []).join(', ') : '',
      draft: draft == null ? null : '${draft['id']}',
      answer: answer,
    )));
    if (mounted) await reload();
  }

  void _menu(Map t, bool live, Future<void> Function() reload) => showMenuSheet(context, title: 'More', items: [
        if (List.from(t['reply']?['cc'] ?? const []).isNotEmpty) (label: 'Reply to all', icon: 'reply-all', danger: false, onTap: () => _write(t, reload, all: true)),
        if (live)
          (label: 'Hide until later', icon: 'snooze', danger: false, onTap: _later)
        else
          (label: t['place'] == 'spam' ? 'Not spam' : 'Move to inbox', icon: 'tray', danger: false, onTap: () => _do('inbox')),
        (label: 'Mark as not read', icon: 'mail', danger: false, onTap: () => _do('unread')),
        (label: 'Print', icon: 'printer', danger: false, onTap: () => _print(t)),
        if (t['place'] != 'spam') ...[
          null,
          (label: 'This is spam', icon: 'spam', danger: false, onTap: () => _do('spam')),
          (label: 'Block this sender', icon: 'block', danger: true, onTap: () => _block(t)),
        ],
      ]);

  Future<void> _print(Map t) => act(context, () async {
        // ignore: deprecated_member_use
        await Printing.layoutPdf(name: '${t['subject']}', onLayout: (f) => Printing.convertHtml(html: printPage(t), format: f));
      });

  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/mail/${widget.box}/${widget.id}',
        load: _load,
        builder: (context, t, reload) {
          final messages = List<Map>.from(t['messages'] ?? const []), place = '${t['place']}', customer = t['customer'] as Map?, company = t['company'] as Map?;
          final live = !const ['done', 'bin', 'spam'].contains(place), star = _star ?? t['star'] == true;
          return [
            PageHeader(title: '${t['subject']}', actions: [
              RoundButton('star', label: star ? 'Remove the star' : 'Star', filled: true, tint: star ? C.of(context).warningSolid : null, onTap: () => _starIt(!star)),
              if (live)
                RoundButton('done', label: 'Done', filled: true, onTap: _busy ? null : () => _do('done'))
              else
                RoundButton('tray', label: 'Move to inbox', filled: true, onTap: _busy ? null : () => _do('inbox')),
              if (place != 'bin') RoundButton('trash', label: 'Delete', filled: true, onTap: _busy ? null : () => _do('bin')),
              RoundButton('dots', label: 'More', filled: true, onTap: _busy ? null : () => _menu(t, live, reload)),
            ]),
            if (t['until'] != null) MailNote(icon: 'snooze', title: 'Hidden until ${t['until']}'),
            if (company != null && place != 'bin' && place != 'spam') _Helper(t, busy: _busy, give: (more, say) => _do('assign', more: more, done: say, leave: false, reload: reload)),
            if (customer != null)
              MailNote(
                icon: customer['known'] == true ? 'briefcase' : 'user',
                tone: 'info',
                title: '${customer['title']}',
                text: '${customer['say']}',
                action: '${customer['action']}',
                onTap: () => openHref(context, '${customer['href']}'),
              ),
            for (final (i, m) in messages.indexed) _Message(m, key: ValueKey(m['id']), open: i >= messages.length - 2),
            if (t['draft'] != null) MailNote(icon: 'draft', title: 'You began an answer', text: 'It is kept as a draft.', action: 'Go on', onTap: () => _write(t, reload)),
            if (company != null)
              _Notes(List<Map>.from(company['notes'] ?? const []), add: () async {
                final text = await promptSheet(context, title: 'Staff note', label: 'Your note', message: 'Only staff see it.', confirmLabel: 'Add', multiline: true);
                if (text != null && text.isNotEmpty && mounted) await _do('note', more: {'text': text}, done: 'Note added.', leave: false, reload: reload);
              }),
          ];
        },
        foot: (context, t, reload) => FootBar([
          ZButton('Reply', icon: 'reply', onPressed: _busy ? null : () => _write(t, reload)),
          ZButton('Forward', icon: 'forward', variant: BtnVariant.outline, onPressed: _busy ? null : () => _forward(t)),
        ], after: [
          if (t['company'] != null)
            RoundButton('bolt', label: 'Ready answers', size: 50, filled: true, onTap: _busy
                ? null
                : () async {
                    final a = await answersSheet(context);
                    if (a != null && mounted) await _write(t, reload, answer: '${a['html']}');
                  }),
        ]),
      );
}

/// The conversation as one page for the printer (printMail in Message.jsx).
@visibleForTesting
String printPage(Map t) {
  String e(Object? s) => const HtmlEscape().convert('${s ?? ''}');
  final messages = List<Map>.from(t['messages'] ?? const []);
  String one(Map m) {
    final d = m['design'] as Map?, files = List<Map>.from(m['files'] ?? const []);
    final by = m['mine'] == true && '${m['by'] ?? ''}'.isNotEmpty ? m['by'] : m['from'];
    return '<section><p class="zp"><b>${e(by)}</b> (${e(m['email'])}), ${e(m['when'])}<br>To ${e([...?m['to'] as List?, ...?m['cc'] as List?].join(', '))}</p>'
        '${d == null ? '<p style="white-space:pre-wrap">${e(m['text'])}</p>' : '${d['fold'] ?? ''}${d['html']}'}'
        '${files.isEmpty ? '' : '<p class="zp">Files: ${e(files.map((f) => f['name']).join(', '))}</p>'}</section>';
  }

  final head = messages.map((m) => m['design']).whereType<Map>().firstOrNull?['head'] ?? '<!doctype html><body>';
  return '$head<style>h1{font:700 20px Arial}.zp{font:13px/1.5 Arial;color:#444}section{border-top:1px solid #ccc;padding:12px 0}</style>'
      '<h1>${e(t['subject'])}</h1>${messages.map(one).join()}';
}

/// Who is answering an email to a shared address.
class _Helper extends StatelessWidget {
  const _Helper(this.t, {required this.busy, required this.give});
  final Map t;
  final bool busy;
  final void Function(Map<String, dynamic> more, String say) give;

  Future<void> _choose(BuildContext context, Map? helper) async {
    final uid = await showZSheet<String>(context, title: 'Who answers this?', body: (ctx) {
      final st = T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w500, color: C.of(ctx).fg);
      return Column(children: [
        for (final h in List<Map>.from(t['helpers'] ?? const []))
          SheetRow(
            on: h['uid'] == helper?['uid'],
            onTap: () => Navigator.of(ctx).pop('${h['uid']}'),
            child: Row(children: [Avatar(name: '${h['name']}', size: 32), const SizedBox(width: 12), Expanded(child: Text('${h['name']}', style: st))]),
          ),
        if (helper != null) SheetRow(onTap: () => Navigator.of(ctx).pop(''), child: Text('Nobody', style: st.copyWith(color: C.of(ctx).muted))),
      ]);
    });
    if (uid == null) return;
    if (uid.isEmpty) return give({'uid': null}, 'Nobody is answering this now.');
    final name = List<Map>.from(t['helpers']).firstWhere((h) => h['uid'] == uid)['name'];
    give({'uid': uid}, '$name will answer this.');
  }

  @override
  Widget build(BuildContext context) {
    final company = t['company'] as Map, helper = company['helper'] as Map?, me = helper?['me'] == true;
    return MailNote(
      tone: helper == null && company['open'] == true ? 'warning' : null,
      title: helper == null
          ? 'Nobody is answering this yet'
          : me
              ? 'You are answering this'
              : '${helper['name']} is answering this',
      text: helper == null ? 'Take it, or give it to someone.' : null,
      trail: [
        if (!me) ZButton('Take it', size: 'sm', onPressed: busy ? null : () => give(const {}, 'This one is yours.')),
        RoundButton('person', label: 'Give it to someone', filled: true, onTap: busy ? null : () => _choose(context, helper)),
      ],
    );
  }
}

/// What staff say to each other about it. The person who wrote never sees these.
class _Notes extends StatelessWidget {
  const _Notes(this.notes, {required this.add});
  final List<Map> notes;
  final VoidCallback add;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context), st = T.base.copyWith(color: c.fg);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 12),
      decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: c.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          ZIcon('note', size: 17, color: c.link),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: 'Staff notes', style: st.copyWith(fontWeight: FontWeight.w600)),
              TextSpan(text: '  only we see these', style: st.copyWith(color: c.muted)),
            ])),
          ),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
            onPressed: add,
            child: Text('Add', style: st.copyWith(fontWeight: FontWeight.w600, color: c.link)),
          ),
        ]),
        for (final n in notes)
          Padding(
            padding: const EdgeInsets.only(bottom: 6, right: 8),
            child: Text.rich(TextSpan(style: st, children: [
              TextSpan(text: '${n['mine'] == true ? 'You' : n['name']}: ', style: const TextStyle(fontWeight: FontWeight.w600)),
              TextSpan(text: '${n['text']} '),
              TextSpan(text: '${n['when']}', style: T.sm.copyWith(fontSize: 13, color: c.muted)),
            ])),
          ),
      ]),
    );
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
            Text(mailSize(f['size'] as num?), style: T.sm.copyWith(fontSize: 13, color: c.muted)),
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

