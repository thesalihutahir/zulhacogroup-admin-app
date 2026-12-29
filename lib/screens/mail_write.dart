import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/config.dart';
import '../core/format.dart';
import '../core/live.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/motion.dart';
import 'mail_address.dart';
import 'mail_answers.dart';
import 'mail_design.dart';
import 'mail_editor.dart';
import 'mail_outgoing.dart';
import 'mail_parts.dart';

const _most = 15 * 1048576, _many = 10; // lib/mail.js

/// A file for the email being written, and how far it has gone.
class MailFile {
  MailFile(this.name, this.size, this.read);
  MailFile.kept(Map d)
      : name = '${d['name']}',
        size = (d['size'] as num?)?.toInt() ?? 0,
        key = '${d['key']}',
        saved = true,
        done = 1,
        inside = d['inside'] == true,
        read = (() async => Uint8List(0));
  final String name;
  final int size;
  final Future<Uint8List> Function() read;
  double done = 0;
  String? key, receipt;
  bool saved = false, inside = false; // [saved]: the draft has it. [inside]: a picture in the words
  bool get ready => saved || receipt != null;
}

/// The phone's own pickers. Tests put theirs here.
@visibleForTesting
Future<List<MailFile>> Function() pickMailFiles = () async => [
      for (final f in await FilePicker.pickFiles(type: FileType.any)) MailFile(f.name, await f.xFile.length(), f.xFile.readAsBytes),
    ];
// A photo from a phone is far larger than an email needs.
@visibleForTesting
Future<List<MailFile>> Function() pickMailPictures = () async => [
      for (final f in await ImagePicker().pickMultiImage(maxWidth: 1600, maxHeight: 1600, imageQuality: 85)) MailFile(f.name, await f.length(), f.readAsBytes),
    ];

String? _pictureType(Uint8List b) {
  bool at(int i, List<int> want) => b.length >= i + want.length && listEquals(b.sublist(i, i + want.length), want);
  if (at(0, const [0xff, 0xd8, 0xff])) return 'image/jpeg';
  if (at(0, const [0x89, 0x50, 0x4e, 0x47])) return 'image/png';
  if (at(0, const [0x47, 0x49, 0x46, 0x38])) return 'image/gif';
  return at(0, const [0x52, 0x49, 0x46, 0x46]) && at(8, const [0x57, 0x45, 0x42, 0x50]) ? 'image/webp' : null;
}

String _plain(String html) => html.replaceAll(RegExp(r'<(?!img)[^>]+>|&nbsp;'), '').trim();

/// Writing an email (Writer.jsx): a new one, or an answer when there is a [thread]. It is kept as a draft on the website
/// while it is written, so it can be finished on another device. [draft]: one kept before; one that waits to be sent
/// later can be looked at and stopped (Waiting.jsx). [answer]: a ready answer to begin with.
/// Data: GET /api/app/mail?write=1.
class ComposePage extends StatefulWidget {
  const ComposePage({super.key, this.box, this.thread, this.subject = '', this.to = '', this.cc = '', this.scope = '', this.draft, this.answer = ''});
  final String? box, thread, draft;
  final String subject, to, cc, scope, answer;
  @override
  State<ComposePage> createState() => _ComposePageState();
}

class _ComposePageState extends State<ComposePage> {
  late final Api _api = ApiScope.read(context);
  final _editor = GlobalKey<MailEditorState>(), _scroll = ScrollController(), _subject = TextEditingController();
  final _fields = [for (var i = 0; i < 3; i++) GlobalKey<AddressFieldState>()]; // To, Copy to, Hidden
  final _marks = ValueNotifier<Set<String>>(const {});
  List<Map> _senders = const [];
  Map? _draft; // as it was kept, when this page opened
  Object? _err;
  bool _loaded = false, _busy = false, _copies = false, _dirty = false, _over = false;
  String _box = '', _html = '', _saved = '';
  String? _id, _thread; // the draft's
  List<String> _to = const [], _cc = const [], _bcc = const [];
  var _files = <MailFile>[];
  Timer? _due;
  Future<void> _saving = Future.value();
  late final AppLifecycleListener _life = AppLifecycleListener(onHide: _leave);

  bool get _new => _thread == null;
  Map get _sender => _senders.firstWhere((s) => s['id'] == _box);

  @override
  void initState() {
    super.initState();
    _life;
    _load();
  }

  @override
  void dispose() {
    _leave();
    _life.dispose();
    _due?.cancel();
    _scroll.dispose();
    _subject.dispose();
    _marks.dispose();
    super.dispose();
  }

  /// Leaving the page, or the app, keeps the last words too.
  void _leave() {
    if (_dirty && !_over) _save().then((_) => liveChanges.add((what: const {'mailboxes'}, mine: true)), onError: (_) {});
  }

  Future<void> _load() async {
    setState(() => _err = null);
    try {
      final r = await _api.get('/api/app/mail', {'write': '1', 'draft': ?(_id ?? widget.draft)}) as Map;
      if (!mounted) return;
      final all = List<Map>.from(r['senders'] ?? const []), d = r['draft'] as Map?;
      if (widget.scope == 'company') all.sort((a, b) => (b['company'] == true ? 1 : 0) - (a['company'] == true ? 1 : 0));
      setState(() {
        _senders = all;
        _draft = d;
        _id = d == null ? null : '${d['id']}';
        _thread = widget.thread ?? d?['thread'] as String?;
        final want = '${d?['box'] ?? widget.box ?? ''}';
        _box = all.any((s) => s['id'] == want) ? want : '${all.firstOrNull?['id'] ?? ''}';
        _to = splitTo(d?['to'] ?? widget.to);
        _cc = splitTo(widget.cc.isNotEmpty ? widget.cc : d?['cc']);
        _bcc = splitTo(d?['bcc']);
        _copies = _cc.isNotEmpty || _bcc.isNotEmpty;
        _subject.text = '${d?['subject'] ?? ''}';
        _html = '${d?['html'] ?? ''}';
        _files = [for (final f in List<Map>.from(d?['files'] ?? const [])) MailFile.kept(f)];
        _saved = d == null ? '' : 'Saved in Drafts';
        _loaded = true;
      });
    } catch (e) {
      if (mounted) setState(() => _err = e);
    }
  }

  void _ready() {
    if (widget.answer.isNotEmpty) _editor.currentState?.insert(widget.answer);
    for (final f in List<Map>.from(_draft?['files'] ?? const [])) {
      if (f['inside'] == true) _bytesOf('${f['view']}').then((b) => _editor.currentState?.show('${f['key']}', b.type, b.bytes), onError: (_) {});
    }
  }

  Future<({Uint8List bytes, String name, String type})> _bytesOf(String address) {
    final u = Uri.parse(address);
    return _api.download(u.path, u.queryParameters);
  }

  // Keeping it

  Map<String, dynamic> _payload() => {
        'draft': ?_id,
        'box': _box,
        'thread': ?_thread,
        'to': _to.join(', '),
        'cc': _cc.join(', '),
        'bcc': _bcc.join(', '),
        'subject': _subject.text,
        'html': _html,
        'files': [for (final f in _files) if (f.ready) {'key': f.key, 'receipt': ?f.receipt}],
      };
  bool _worth(Map p) =>
      _id != null || _plain('${p['html']}').isNotEmpty || (p['files'] as List).isNotEmpty || (_new && ('${p['subject']}'.trim().isNotEmpty || '${p['to']}'.isNotEmpty));

  /// One save at a time, each with what is on the page when its turn comes. Throws when it could not.
  Future<void> _save() {
    _due?.cancel();
    final now = _payload(); // the fields are gone once the page is closed
    Future<void> run() async {
      if (_over) return;
      final p = mounted ? _payload() : {...now, 'draft': ?_id};
      if (!_worth(p)) return;
      _dirty = false;
      try {
        final d = (await _api.post('/api/admin/mail/draft', p))['draft'] as Map;
        _id = '${d['id']}';
        final keys = {for (final f in d['files'] as List? ?? const []) (f as Map)['key']};
        for (final f in _files) {
          if (keys.contains(f.key)) f.saved = true;
        }
        if (mounted) setState(() => _saved = 'Saved ${fmtWhen(DateTime.now().millisecondsSinceEpoch).split(', ').last}');
      } catch (e) {
        _dirty = true;
        if (mounted) setState(() => _saved = e is ApiError && !e.noAnswer ? '$e' : 'Not saved yet');
        rethrow;
      }
    }

    return _saving = _saving.catchError((_) {}).then((_) => run());
  }

  void _typed([String? _]) {
    _dirty = true;
    _due?.cancel();
    _due = Timer(const Duration(milliseconds: 2500), () => _save().ignore());
  }

  void _change(VoidCallback f) {
    setState(f);
    _typed();
  }

  // Files

  Future<void> _add(Future<List<MailFile>> Function() pick, {bool inside = false}) async {
    List<MailFile> got;
    try {
      got = await pick();
    } catch (_) {
      if (mounted) toast(context, 'The files could not be opened.', error: true);
      return;
    }
    for (final f in got) {
      if (!mounted) return;
      if (_files.length >= _many) return toast(context, 'Up to $_many files in one email.', info: true);
      if (_files.fold(0, (n, x) => n + x.size) + f.size > _most) {
        toast(context, '${f.name} does not fit. The files in one email can be up to 15 MB together.', error: true);
        continue;
      }
      setState(() => _files = [..._files, f]);
      unawaited(_upload(f, inside));
    }
  }

  Future<void> _upload(MailFile f, bool inside) async {
    try {
      final bytes = await f.read(), type = inside ? _pictureType(bytes) : null;
      final s = await _api.uploadToMail(f.name, bytes, type: type ?? '', onProgress: (p) {
        if (mounted && (p == 1 || p - f.done > .04)) setState(() => f.done = p);
      });
      if (!mounted || !_files.contains(f)) return;
      _change(() {
        f
          ..key = s.key
          ..receipt = s.receipt
          ..done = 1
          ..inside = type != null;
      });
      if (type != null) _editor.currentState?.picture(s.key, type, bytes);
    } catch (e) {
      if (!mounted) return;
      toast(context, '${f.name}: ${e is ApiError ? e : 'could not be read.'}', error: true);
      setState(() => _files = [for (final x in _files) if (x != f) x]);
    }
  }

  // Sending

  void _takeTyped() {
    FocusScope.of(context).unfocus();
    for (final f in _fields) {
      f.currentState?.take();
    }
  }

  String? _wrong() {
    if (_files.any((f) => !f.ready)) return 'Wait for the files to finish.';
    final bad = [..._to, ..._cc, ..._bcc].where((x) => !goodAddress(x)).firstOrNull;
    if (bad != null) return 'This address does not look right: $bad';
    if (_to.isEmpty) return 'Add who it is for.';
    if (_new && _subject.text.trim().isEmpty) return 'Add a subject.';
    return _plain(_html).isEmpty && _files.isEmpty && _draft?['forwards'] == null ? 'Write a message first.' : null;
  }

  /// Sends it in ten seconds, or at the time chosen.
  Future<void> _send({bool later = false}) async {
    _takeTyped();
    final wrong = _wrong();
    if (wrong != null) return toast(context, wrong, error: true);
    int? at;
    if (later) {
      at = await pickLater(context, title: 'Send later', confirm: 'Send then');
      if (at == null || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await _save();
      final r = await _api.post('/api/admin/mail', {'action': 'queue', 'draft': _id, 'at': ?at});
      _over = true;
      liveChanges.add((what: const {'mailboxes'}, mine: true));
      if (!mounted) return;
      final who = nameIn(_to.first);
      if (at != null) {
        toast(context, 'It will be sent ${r['when']}.');
      } else {
        sendSoon(context, _api, draft: _id!, to: _to.length > 1 ? '$who and ${_to.length - 1} more' : who);
      }
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      toast(context, '$e', error: true);
    }
  }

  Future<void> _discard() async {
    if (_worth(_payload()) && !await confirmSheet(context, title: 'Delete this draft?', message: 'What you wrote will be lost.', confirmLabel: 'Delete', danger: true)) return;
    if (!mounted) return;
    _due?.cancel();
    _over = true;
    setState(() => _busy = true);
    await _saving.catchError((_) {});
    if (_id != null) await _api.post('/api/admin/mail', {'action': 'drop', 'draft': _id}).then<void>((_) {}, onError: (_) {});
    liveChanges.add((what: const {'mailboxes'}, mine: true));
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _look() async {
    _takeTyped();
    await act(context, () async {
      await _save();
      if (_id == null) throw ApiError('Write something first.');
      final v = await lookOf(_api, _id!);
      if (mounted) await Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => MailLook(v)));
    });
  }

  Future<void> _from() async {
    final v = await showZSheet<String>(context, title: 'Send from', body: (ctx) {
      final c = C.of(ctx);
      return Column(children: [
        for (final s in _senders)
          SheetRow(
            on: s['id'] == _box,
            onTap: () => Navigator.of(ctx).pop('${s['id']}'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${s['address']}', style: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w500, color: c.fg)),
              Text('${(s['card'] as Map?)?['name'] ?? ''}', style: T.sm.copyWith(fontSize: 13, color: c.muted)),
            ]),
          ),
      ]);
    });
    if (v != null && mounted) _change(() => _box = v);
  }

  // The page

  Widget _top({List<Widget> right = const []}) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Row(children: [
          RoundButton('close', label: 'Close', filled: true, onTap: () => Navigator.of(context).maybePop()),
          const SizedBox(width: 10),
          Expanded(
            child: Text(_saved,
                maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: T.sm.copyWith(fontSize: 13, color: C.of(context).muted)),
          ),
          for (final w in right) ...[const SizedBox(width: 10), w],
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final d = _draft;
    if (!_loaded || _senders.isEmpty) {
      return Column(children: [
        _top(),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: _err != null
                ? EmptyState(icon: 'alert', title: 'This page did not load', body: '$_err', action: ZButton('Try again', size: 'sm', variant: BtnVariant.outline, onPressed: _load))
                : _loaded
                    ? const EmptyState(icon: 'mail', title: 'No address yet', body: 'None of the company’s addresses is yours to use.')
                    : const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator())),
          ),
        ),
      ]);
    }
    if (d?['sendMs'] != null) {
      return Column(children: [_top(), Expanded(child: _WaitingEmail(d!, onStopped: () {
        setState(() {
          _loaded = false;
          _saved = '';
        });
        _load();
      }))]);
    }
    return Column(children: [
      _top(right: [
        RoundButton('later', label: 'Send later', filled: true, onTap: _busy ? null : () => _send(later: true)),
        ZButton('Send', icon: 'send', size: 'sm', loading: _busy, onPressed: _busy ? null : _send),
      ]),
      Expanded(
        // The keyboard opens: the cursor is looked for again.
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (_) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _editor.currentState?.follow());
            return false;
          },
          // Not a list: a list would throw the words away once they are out of sight.
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            child: Rise(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (d?['problem'] != null) ...[MailNote(icon: 'alert', tone: 'danger', title: 'This was not sent', text: '${d!['problem']}'), const SizedBox(height: 12)],
              _form(),
              const SizedBox(height: 14),
              Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 10, children: [
                ZButton('See how it looks', icon: 'eye', size: 'sm', variant: BtnVariant.outline, onPressed: _busy ? null : _look),
                ZButton('Delete', icon: 'trash', size: 'sm', variant: BtnVariant.outline, onPressed: _busy ? null : _discard),
              ]),
            ])),
          ),
        ),
      ),
      _tools(),
    ]);
  }

  Widget _form() {
    final c = C.of(context), st = T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w500, color: c.fg), forwards = _draft?['forwards'] as Map?;
    final outside = [for (final f in _files) if (!f.inside) f];
    return ZCard(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_new)
          MailLine(
            label: 'From',
            onTap: _senders.length > 1 ? _from : null,
            after: _senders.length > 1 ? ZIcon('down', size: 14, color: c.muted) : null,
            child: Text('${_sender['address']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: st),
          )
        else if (widget.subject.isNotEmpty)
          MailLine(label: 'Reply', child: Text(widget.subject, maxLines: 1, overflow: TextOverflow.ellipsis, style: st)),
        AddressField(
          key: _fields[0],
          label: 'To',
          value: _to,
          autofocus: _new && _to.isEmpty,
          onChanged: (v) => _change(() => _to = v),
          after: _copies
              ? null
              : TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(48, 44), padding: const EdgeInsets.symmetric(horizontal: 4)),
                  onPressed: () => setState(() => _copies = true),
                  child: Text('Copies', style: st.copyWith(fontSize: 14, fontWeight: FontWeight.w600, color: c.link)),
                ),
        ),
        if (_copies) ...[
          AddressField(key: _fields[1], label: 'Copy to', value: _cc, onChanged: (v) => _change(() => _cc = v)),
          AddressField(key: _fields[2], label: 'Hidden', value: _bcc, onChanged: (v) => _change(() => _bcc = v)),
        ],
        if (_new)
          MailLine(
            label: 'Subject',
            child: TextField(
              controller: _subject,
              maxLength: 300,
              onChanged: _typed,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              style: st.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
              decoration: bareInput,
            ),
          ),
        MailEditor(
          key: _editor,
          start: _html,
          onReady: _ready,
          onMarks: (m) => setEquals(m, _marks.value) ? null : _marks.value = m,
          onType: (h) {
            _html = h;
            _typed();
          },
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _SignatureCard(_sender),
            if (forwards != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: MailNote(icon: 'forward', tone: 'info', title: '${forwards['from']}, ${forwards['at']}', text: 'Goes with it underneath.'),
              ),
            for (final f in outside)
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.only(left: 14),
                decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  ZIcon(f.name.toLowerCase().endsWith('.pdf') ? 'pdf' : 'file', size: 19, color: c.link),
                  const SizedBox(width: 10),
                  Expanded(child: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: st.copyWith(fontSize: 14))),
                  const SizedBox(width: 8),
                  Text(f.ready ? mailSize(f.size) : '${(f.done * 100).round()}%', style: T.sm.copyWith(fontSize: 13, color: c.muted)),
                  RoundButton('close', label: 'Remove ${f.name}', onTap: _busy ? null : () => _change(() => _files = [for (final x in _files) if (x != f) x])),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }

  Widget _tools() {
    final c = C.of(context);
    MailEditorState? e() => _editor.currentState;
    return Container(
      decoration: BoxDecoration(color: c.card, border: Border(top: BorderSide(color: c.line.withValues(alpha: .6)))),
      child: SafeArea(
        top: false,
        child: ValueListenableBuilder(
          valueListenable: _marks,
          builder: (context, on, _) => LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: box.maxWidth - 8),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  for (final (cmd, icon, label) in const [
                    ('bold', 'text-bold', 'Bold'),
                    ('italic', 'text-italic', 'Italic'),
                    ('insertUnorderedList', 'text-list', 'List'),
                    ('insertOrderedList', 'text-numbers', 'Numbered list'),
                  ])
                    MailTool(icon, label: label, on: on.contains(cmd), onTap: () => e()?.run(cmd)),
                  MailTool('text-link', label: 'Link', onTap: () => askLink(context, e(), () => promptSheet(context, title: 'Add a link', label: 'Web address', confirmLabel: 'Add'))),
                  MailTool('image', label: 'Picture', onTap: _busy ? null : () => _add(pickMailPictures, inside: true)),
                  MailTool('paperclip', label: 'Attach files', onTap: _busy ? null : () => _add(pickMailFiles)),
                  MailTool('bolt', label: 'Ready answers', onTap: () async {
                    final a = await answersSheet(context, keep: _plain(_html).isEmpty ? '' : _html.replaceAll(RegExp('<img[^>]*>'), ''));
                    if (a != null) e()?.insert('${a['html']}');
                  }),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The card that goes under every email: who wrote it.
class _SignatureCard extends StatelessWidget {
  const _SignatureCard(this.sender);
  final Map sender;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context), card = sender['card'] as Map? ?? const {}, small = T.sm.copyWith(fontSize: 13, height: 1.4, color: c.muted);
    return Semantics(
      label: 'Your card, added to every email',
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: c.line)),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network('$siteUrl/brand/email/${sender['division']}-mark.png',
                width: 60, height: 60, errorBuilder: (_, _, _) => Container(width: 60, height: 60, color: const Color(0xFF1C1C1C))),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${card['name'] ?? ''}', style: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w700, color: c.fg)),
              Text('${card['role'] ?? ''}', style: small),
              Text('${card['email'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: small.copyWith(fontWeight: FontWeight.w600, color: c.link)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// How an email will look. Its own pictures sit behind the sign-in, so they are put into the page itself.
Future<Map> lookOf(Api api, String draft) async {
  final v = await api.post('/api/admin/mail', {'action': 'preview', 'draft': draft});
  var html = '${v['html']}';
  for (final m in {for (final m in RegExp(r'''(?:https?://[^"'/\s]+)?/api/admin/mail/file\?[^"'\s)]+''').allMatches(html)) m[0]!}) {
    try {
      final u = Uri.parse(m.replaceAll('&amp;', '&')), f = await api.download(u.path, u.queryParameters);
      html = html.replaceAll(m, 'data:${f.type};base64,${base64Encode(f.bytes)}');
    } catch (_) {/* shown without that picture */}
  }
  return {...v, 'html': html};
}

/// The email as it will arrive, on a light or a dark screen.
class MailLook extends StatefulWidget {
  const MailLook(this.v, {super.key});
  final Map v;
  @override
  State<MailLook> createState() => _MailLookState();
}

String _lookPage(Map v, bool dark) {
  final html = '${v['html']}'.replaceAll(RegExp(r'prefers-color-scheme\s*:\s*dark', caseSensitive: false), dark ? 'min-width:1px' : 'prefers-color-scheme:none');
  return '${v['head']}${dark ? '<style>body{background:#1c1c1c!important;color:#fff}</style>' : ''}$html';
}

class _MailLookState extends State<MailLook> {
  bool _dark = false;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(children: [
              RoundButton('close', label: 'Close', filled: true, onTap: () => Navigator.of(context).pop()),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${widget.v['subject']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: c.fg)),
                  Text('${widget.v['from']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.sm.copyWith(fontSize: 13, color: c.muted)),
                ]),
              ),
              const SizedBox(width: 12),
              ZButton(_dark ? 'Light' : 'Dark', icon: _dark ? 'sun' : 'moon', size: 'sm', variant: BtnVariant.outline, onPressed: () => setState(() => _dark = !_dark)),
            ]),
          ),
          Expanded(child: MailDesign(_lookPage(widget.v, _dark), whole: true)),
        ]),
      ),
    );
  }
}

/// An email that waits for its time: how it looks, and stopping it (Waiting.jsx).
class _WaitingEmail extends StatefulWidget {
  const _WaitingEmail(this.d, {required this.onStopped});
  final Map d;
  final VoidCallback onStopped;
  @override
  State<_WaitingEmail> createState() => _WaitingEmailState();
}

class _WaitingEmailState extends State<_WaitingEmail> {
  Map? _v;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    lookOf(ApiScope.read(context), '${widget.d['id']}').then((v) => mounted ? setState(() => _v = v) : null, onError: (_) => null);
  }

  Future<void> _run(String action, VoidCallback then) async {
    setState(() => _busy = true);
    final ok = await act(context, () => ApiScope.read(context).post('/api/admin/mail', {'action': action, 'draft': widget.d['id']}));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    liveChanges.add((what: const {'mailboxes'}, mine: true));
    then();
  }

  Future<void> _drop() async {
    final ok = await confirmSheet(context, title: 'Delete this email?', message: 'It will not be sent.', confirmLabel: 'Delete', danger: true);
    if (ok && mounted) await _run('drop', () => Navigator.of(context).pop());
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context), d = widget.d, v = _v, st = T.base.copyWith(fontSize: 15, color: c.fg);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        MailNote(icon: 'later', tone: 'info', title: 'It will be sent ${d['sendWhen']}'),
        const SizedBox(height: 14),
        Text('${d['subject'] ?? ''}'.isEmpty ? '${v?['subject'] ?? ''}' : '${d['subject']}', style: st.copyWith(fontWeight: FontWeight.w600)),
        Text('To ${[d['to'], d['cc'], d['bcc']].where((x) => '${x ?? ''}'.isNotEmpty).join(', ')}', style: st.copyWith(color: c.muted)),
        const SizedBox(height: 14),
        if (v != null) ClipRRect(borderRadius: BorderRadius.circular(18), child: MailDesign('${v['head']}${v['html']}')),
        const SizedBox(height: 14),
        Wrap(spacing: 10, runSpacing: 10, children: [
          ZButton('Stop and change it', icon: 'edit', size: 'sm', onPressed: _busy ? null : () => _run('stop', widget.onStopped)),
          ZButton('Delete', icon: 'trash', size: 'sm', variant: BtnVariant.outline, onPressed: _busy ? null : _drop),
        ]),
      ]),
    );
  }
}
