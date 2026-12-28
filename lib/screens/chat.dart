import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/live.dart';
import '../core/sound.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'books.dart' show saveDownload;

const _maxFiles = 5, _maxBytes = 25 * 1024 * 1024; // lib/constants.js
const _docs = ['pdf', 'png', 'jpg', 'jpeg', 'webp', 'svg', 'ai', 'psd', 'zip', 'docx'];
const _pictures = ['png', 'jpg', 'jpeg', 'webp'];

/// A file chosen for the next message, and how far it has gone.
class ChatFile {
  ChatFile(this.name, this.bytes, this.type, {this.small, this.w, this.h});
  final String name, type;
  final Uint8List bytes;
  final Uint8List? small; // a light copy the chat shows
  final int? w, h; // null: not a picture
  double done = 0;
  String? receipt;
  bool get picture => w != null;
}

/// A message on its way: shown at once, and kept with "Not sent" when it could not go.
class _Out {
  _Out(this.text, this.internal, this.files) : id = Api.newKey(), at = DateTime.now().millisecondsSinceEpoch;
  final String id, text;
  final bool internal;
  final List<ChatFile> files;
  final int at;
  bool failed = false;
}

Uint8List _jpeg((Uint8List, int, int) p) => img.encodeJpg(
    img.Image.fromBytes(width: p.$2, height: p.$3, bytes: p.$1.buffer, numChannels: 4, order: img.ChannelOrder.rgba),
    quality: 80);

/// Reads a chosen file. Big pictures get a light copy; a kind the website cannot show (HEIC) is sent as a JPEG.
Future<ChatFile> readChatFile(String name, Uint8List bytes) async {
  final ext = name.split('.').last.toLowerCase(), known = _pictures.contains(ext);
  if (!known && _docs.contains(ext)) return ChatFile(name, bytes, 'application/octet-stream');
  try {
    final d = await ui.ImageDescriptor.encoded(await ui.ImmutableBuffer.fromUint8List(bytes));
    final w = d.width, h = d.height, big = max(w, h);
    Future<Uint8List> copy(int side) async {
      final k = min(1.0, side / big);
      final codec = await d.instantiateCodec(targetWidth: max(1, (w * k).round()), targetHeight: max(1, (h * k).round()));
      final f = (await codec.getNextFrame()).image;
      final raw = (await f.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!;
      return compute(_jpeg, (raw.buffer.asUint8List(), f.width, f.height));
    }

    if (!known) {
      return ChatFile('${name.contains('.') ? name.substring(0, name.lastIndexOf('.')) : name}.jpg', await copy(2560), 'image/jpeg',
          small: await copy(1280), w: w, h: h);
    }
    return ChatFile(name, bytes, 'image/${ext == 'jpg' ? 'jpeg' : ext}', small: bytes.length > 400 * 1024 ? await copy(1280) : null, w: w, h: h);
  } catch (_) {
    if (!known) rethrow;
    return ChatFile(name, bytes, 'application/octet-stream');
  }
}

/// Pictures already loaded, so scrolling and new messages do not fetch them again.
final _seen = <String, Uint8List>{};
Future<Uint8List> _picture(Api api, String id, {bool small = false}) async {
  final key = '$id${small ? '-s' : ''}', had = _seen[key];
  if (had != null) return had;
  final b = (await api.download('/api/files/$id', {'view': '1', if (small) 'small': '1'})).bytes;
  if (_seen.length > 40) _seen.remove(_seen.keys.first);
  return _seen[key] = b;
}

String _clock(int ms) {
  final d = lagos(ms), h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

String _day(int ms) => fmtDate(ms);
String _dayName(int ms) {
  final now = DateTime.now().millisecondsSinceEpoch;
  if (_day(ms) == _day(now)) return 'Today';
  return _day(ms) == _day(now - 86400000) ? 'Yesterday' : _day(ms);
}

String _size(num n) => n >= 1048576 ? '${(n / 1048576).toStringAsFixed(1)} MB' : (n > 0 ? '${max(1, (n / 1024).round())} KB' : '');

/// One job's chat, live (components/chat/Chat.jsx): the customer, the team, and notes only the team sees. It fills the
/// space it is given. Data: GET and POST /api/chat, files through POST /api/chat/upload.
class ChatView extends StatefulWidget {
  const ChatView({super.key, required this.requestId, this.initial = const [], this.canSend = true, this.pick});
  final String requestId;
  final List<Map> initial;
  final bool canSend;

  /// Tests choose files here.
  final Future<List<ChatFile>> Function(bool pictures)? pick;
  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  late final Api _api = ApiScope.read(context);
  late List<Map> _got = widget.initial;
  late final _known = {for (final m in _got) '${m['id']}'};
  final _mine = <_Out>[];
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final _typing = <String, (String, Timer)>{};
  List<ChatFile> _picked = [];
  bool _team = false, _reading = false, _below = false;
  LiveLine? _line;
  int _order = 0;
  Timer? _still;
  DateTime? _said;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_below && _scroll.offset < 60) setState(() => _below = false);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _load();
      _line = LiveLine(_api, {
        'chat': {'id': widget.requestId}
      }, onEvent: _event, onCheck: _load);
    });
  }

  @override
  void dispose() {
    _line?.close();
    _still?.cancel();
    for (final t in _typing.values) {
      t.$2.cancel();
    }
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _event(Map e) {
    if (e['t'] == 'messages') {
      _load();
      return;
    }
    if (e['t'] != 'typing' || !mounted) return;
    final id = '${e['id']}';
    setState(() {
      _typing.remove(id)?.$2.cancel();
      if (e['on'] == true) {
        _typing[id] = ('${e['name'] ?? ''}', Timer(const Duration(seconds: 6), () => mounted ? setState(() => _typing.remove(id)) : null));
      }
    });
  }

  Future<void> _load() async {
    final n = ++_order;
    try {
      final r = await _api.get('/api/chat', {'id': widget.requestId});
      if (mounted && n == _order && r is Map && r['messages'] is List) _show(List<Map>.from(r['messages'] as List));
    } catch (_) {/* what is on the screen stays, and the next check tries again */}
  }

  void _show(List<Map> list) {
    final fresh = [for (final m in list) if (_known.add('${m['id']}')) m];
    setState(() {
      if (fresh.any((m) => m['side'] == 'customer')) {
        Sound.play('notify');
        for (final t in _typing.values) {
          t.$2.cancel();
        }
        _typing.clear();
        if (_scroll.hasClients && _scroll.offset > 60) _below = true;
      }
      _got = list;
      _mine.removeWhere((o) => _known.contains('staff-${o.id}'));
    });
  }

  /// "typing" goes out at most every 3 seconds and is taken back after a pause. Team notes say nothing.
  void _say(bool on) {
    _still?.cancel();
    if (on) {
      final now = DateTime.now();
      if (_said == null || now.difference(_said!) > const Duration(seconds: 3)) {
        _line?.send({'t': 'typing', 'on': true});
        _said = now;
      }
      _still = Timer(const Duration(seconds: 4), () => _say(false));
    } else if (_said != null) {
      _line?.send({'t': 'typing', 'on': false});
      _said = null;
    }
  }

  Future<List<ChatFile>> _choose(bool pictures) async {
    final list = pictures
        ? await FilePicker.pickFiles(type: FileType.image)
        : await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: _docs);
    final out = <ChatFile>[];
    for (final f in list.take(_maxFiles)) {
      if (await f.xFile.length() > _maxBytes) {
        if (mounted) toast(context, '${f.name} is over 25 MB.', error: true);
        continue;
      }
      try {
        out.add(await readChatFile(f.name, await f.xFile.readAsBytes()));
      } catch (_) {
        if (mounted) toast(context, '${f.name} could not be read. Try another picture.', error: true);
      }
    }
    return out;
  }

  Future<void> _attach(bool pictures) async {
    setState(() => _reading = true);
    try {
      final got = await (widget.pick ?? _choose)(pictures);
      if (!mounted) return;
      if (_picked.length + got.length > _maxFiles) toast(context, 'Up to $_maxFiles files in one message.', info: true);
      setState(() => _picked = [..._picked, ...got].take(_maxFiles).toList());
    } catch (e) {
      if (mounted) toast(context, 'The files could not be opened.', error: true);
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  void _send() {
    final body = _text.text.trim();
    if (body.isEmpty && _picked.isEmpty) return;
    _say(false);
    final o = _Out(body, _team, _picked);
    setState(() {
      _mine.add(o);
      _text.clear();
      _picked = [];
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _deliver(o);
  }

  Future<void> _deliver(_Out o) async {
    setState(() => o.failed = false);
    try {
      for (final f in o.files) {
        // One already sent on an earlier try is not sent again.
        f.receipt ??= await _api.uploadToChat(widget.requestId, f.name, f.type, f.bytes, small: f.small, onProgress: (p) {
          if (mounted && (p == 1 || p - f.done > .04)) setState(() => f.done = p);
        });
      }
      final r = await _api.post('/api/chat', {
        'id': widget.requestId,
        'body': o.text,
        'internal': o.internal,
        'sendId': o.id,
        'files': [for (final f in o.files) {'receipt': f.receipt, 'w': f.w, 'h': f.h}],
      });
      _order++;
      if (mounted && r['messages'] is List) _show(List<Map>.from(r['messages'] as List));
    } catch (e) {
      if (!mounted) return;
      setState(() => o.failed = true);
      toast(context, '$e', error: true);
    }
  }

  List<Map> get _gallery => [
        for (final m in _got)
          for (final f in m['files'] as List? ?? const [])
            if ((f as Map)['picture'] == true && f['status'] == 'clean') f,
      ];

  void _openPicture(Map f) {
    final all = _gallery;
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(
        fullscreenDialog: true, builder: (_) => PictureViewer(files: all, start: max(0, all.indexWhere((x) => x['id'] == f['id'])))));
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final rows = <Widget>[];
    Map? prev;
    bool joins(Map? a, Map? b) =>
        a != null &&
        b != null &&
        a['side'] == b['side'] &&
        a['by'] == b['by'] &&
        a['internal'] == b['internal'] &&
        ((b['at'] as num) - (a['at'] as num)).abs() < 300000 &&
        _day((a['at'] as num).toInt()) == _day((b['at'] as num).toInt());
    final all = <Map>[
      ..._got,
      for (final o in _mine) {'id': o.id, 'at': o.at, 'side': 'staff', 'by': '', 'internal': o.internal, 'text': o.text, 'out': o},
    ];
    for (var i = 0; i < all.length; i++) {
      final m = all[i], at = (m['at'] as num?)?.toInt() ?? 0, next = i + 1 < all.length ? all[i + 1] : null;
      if (prev == null || _day((prev['at'] as num).toInt()) != _day(at)) {
        rows.add(Padding(
          padding: EdgeInsets.only(top: prev == null ? 0 : 16, bottom: 12),
          child: Text(_dayName(at), textAlign: TextAlign.center, style: T.xs.copyWith(fontWeight: FontWeight.w500, color: c.muted)),
        ));
      }
      rows.add(_Bubble(
          key: ValueKey('${m['id']}'),
          m: m,
          first: !joins(prev, m),
          last: !joins(m, next),
          onOpen: _openPicture,
          onRetry: () => _deliver(m['out'] as _Out)));
      prev = m;
    }
    final names = [for (final t in _typing.values) t.$1];
    if (names.isNotEmpty) rows.add(_TypingRow(names.first));
    final canSend = _text.text.trim().isNotEmpty || _picked.isNotEmpty;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: Stack(children: [
          if (rows.isEmpty)
            Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: c.tint, shape: BoxShape.circle),
                    child: ZIcon('mail', color: c.mark)),
                const SizedBox(height: 12),
                Text('No messages yet', style: T.base.copyWith(fontWeight: FontWeight.w500, color: c.fg)),
                const SizedBox(height: 4),
                Text('Write to the customer here.', style: T.sm.copyWith(color: c.muted)),
              ]),
            )
          else
            // Upside down, so the newest message stays in view; a short chat still starts at the top.
            Align(
              alignment: Alignment.topCenter,
              child: ListView(
                controller: _scroll,
                reverse: true,
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                children: rows.reversed.toList(),
              ),
            ),
          if (_below)
            Positioned(
              bottom: 8,
              left: 0,
              right: 0,
              child: Center(
                child: ZButton('New message',
                    icon: 'down', size: 'sm', onPressed: () => _scroll.animateTo(0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut)),
              ),
            ),
        ]),
      ),
      if (widget.canSend)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (v, label) in [(false, 'To the customer'), (true, 'Team only')])
                _Choice(label, on: _team == v, onTap: () {
                  setState(() => _team = v);
                  if (v) _say(false);
                }),
            ]),
            if (_picked.isNotEmpty)
              SizedBox(
                height: 84,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.only(top: 12), children: [
                  for (final f in _picked) _Chosen(f, onRemove: () => setState(() => _picked = [..._picked]..remove(f))),
                ]),
              ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                  color: _team ? toneColorsOf(context, 'warning').$1 : c.panel, borderRadius: BorderRadius.circular(26)),
              padding: const EdgeInsets.all(4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                if (_reading)
                  const SizedBox(width: 44, height: 44, child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2)))
                else
                  RoundButton('clip',
                      label: 'Attach pictures or files',
                      onTap: () => showMenuSheet(context, title: 'Attach', items: [
                            (label: 'Pictures', icon: 'image', danger: false, onTap: () => _attach(true)),
                            (label: 'Files', icon: 'file', danger: false, onTap: () => _attach(false)),
                          ])),
                Expanded(
                  child: Semantics(
                    label: _team ? 'Team note' : 'Message',
                    child: TextField(
                      controller: _text,
                      minLines: 1,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      style: T.lg.copyWith(color: c.fg),
                      cursorColor: c.link,
                      decoration: InputDecoration(
                        hintText: _team ? 'Note for the team' : 'Write a message',
                        hintStyle: T.lg.copyWith(color: c.muted),
                        isDense: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.fromLTRB(6, 11, 6, 11),
                      ),
                      onChanged: (v) {
                        setState(() {});
                        if (!_team) _say(v.trim().isNotEmpty);
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Opacity(
                  opacity: canSend ? 1 : .4,
                  child: Material(
                    color: c.primary,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: canSend ? _send : null,
                      child: Tooltip(
                          message: 'Send',
                          child: SizedBox(width: 44, height: 44, child: Center(child: ZIcon('send', size: 20, color: c.onPrimary)))),
                    ),
                  ),
                ),
              ]),
            ),
          ]),
        ),
    ]);
  }
}

class _Choice extends StatelessWidget {
  const _Choice(this.label, {required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? c.chipOn : c.panel,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Center(widthFactor: 1, heightFactor: 1, child: Text(label, style: T.sm.copyWith(fontWeight: FontWeight.w500, color: on ? c.onChipOn : c.fg))),
          ),
        ),
      ),
    );
  }
}

/// A file waiting to be sent, with a button that takes it off again.
class _Chosen extends StatelessWidget {
  const _Chosen(this.f, {required this.onRemove});
  final ChatFile f;
  final VoidCallback onRemove;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Stack(clipBehavior: Clip.none, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: f.picture
              ? Image.memory(f.small ?? f.bytes, width: 64, height: 64, cacheWidth: 200, fit: BoxFit.cover, semanticLabel: f.name)
              : Container(
                  width: 160,
                  height: 64,
                  color: c.panel,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(children: [
                    ZIcon('file', size: 20, color: c.fg),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.sm.copyWith(color: c.fg)),
                        Text(_size(f.bytes.length), style: T.xs.copyWith(color: c.muted)),
                      ]),
                    ),
                  ]),
                ),
        ),
        Positioned(
          top: -8,
          right: -8,
          child: Semantics(
            button: true,
            label: 'Remove ${f.name}',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onRemove,
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(color: c.fg, shape: BoxShape.circle),
                child: Icon(Icons.close, size: 16, color: c.page),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({super.key, required this.m, required this.first, required this.last, required this.onOpen, required this.onRetry});
  final Map m;
  final bool first, last;
  final ValueChanged<Map> onOpen;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final out = m['out'] as _Out?, own = m['side'] == 'staff', note = m['internal'] == true, by = '${m['by'] ?? ''}';
    final (nbg, nfg) = toneColorsOf(context, 'warning');
    final bg = note ? nbg : (own ? c.primary : c.panel), fg = note ? nfg : (own ? c.onPrimary : c.fg);
    final files = [for (final f in m['files'] as List? ?? const []) if ((f as Map)['status'] != 'gone') f];
    final pics = [for (final f in files) if (f['picture'] == true && f['status'] == 'clean') f];
    final docs = [for (final f in files) if (!pics.contains(f)) f];
    final outPics = [for (final f in out?.files ?? const <ChatFile>[]) if (f.picture) f];
    final outDocs = [for (final f in out?.files ?? const <ChatFile>[]) if (!f.picture) f];
    final text = '${m['text'] ?? ''}', hasFiles = files.isNotEmpty || (out?.files.isNotEmpty ?? false);
    final wide = min(280.0, (MediaQuery.sizeOf(context).width - 40) * .84);

    final shown = <Widget>[
      for (final f in outPics) Image.memory(f.small ?? f.bytes, fit: BoxFit.cover, cacheWidth: 800, gaplessPlayback: true, semanticLabel: f.name),
      for (final f in pics)
        Semantics(
          container: true,
          button: true,
          label: 'Open ${f['name']}',
          excludeSemantics: true,
          child: GestureDetector(onTap: () => onOpen(f), child: _ChatPicture('${f['id']}', small: f['small'] == true)),
        ),
    ];
    double shape() {
      final w = outPics.isNotEmpty ? outPics.first.w : pics.first['w'] as num?, h = outPics.isNotEmpty ? outPics.first.h : pics.first['h'] as num?;
      return w == null || h == null ? 4 / 3 : (w / h).clamp(.7, 2).toDouble();
    }

    final body = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (shown.length == 1)
        ClipRRect(borderRadius: BorderRadius.circular(16), child: AspectRatio(aspectRatio: shape(), child: SizedBox.expand(child: shown.first)))
      else if (shown.isNotEmpty)
        Wrap(spacing: 4, runSpacing: 4, children: [
          for (var i = 0; i < shown.length; i++)
            ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                    width: shown.length.isOdd && i == 0 ? wide - 8 : (wide - 12) / 2, height: (wide - 12) / 2, child: shown[i])),
        ]),
      for (final f in docs) _doc(context, '${f['name']}', (f['size'] as num?) ?? 0, '${f['status']}', fg, own && !note, '${f['id']}', raw: f['unscanned'] == true),
      for (final f in outDocs) _doc(context, f.name, f.bytes.length, 'sending', fg, own && !note, null),
      if (text.isNotEmpty)
        Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7), child: Text(text, style: T.base.copyWith(fontSize: 15, height: 1.4, color: fg))),
    ]);
    const r = Radius.circular(20), tail = Radius.circular(6);
    final sending = out != null && !out.failed;
    String going() {
      final size = out!.files.fold<int>(0, (n, f) => n + f.bytes.length), done = out.files.fold<double>(0, (n, f) => n + f.bytes.length * f.done);
      return size > 1048576 && done < size ? 'Sending ${(done * 100 / size).round()}%' : 'Sending';
    }

    return Padding(
      padding: EdgeInsets.only(top: first ? 14 : 4),
      child: Column(crossAxisAlignment: own ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
        if (first && by.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
            child: Text(note ? '$by (team only)' : by, style: T.xs.copyWith(fontWeight: FontWeight.w500, color: note ? nfg : c.muted)),
          ),
        Opacity(
          opacity: sending ? .7 : 1,
          child: Container(
            width: hasFiles ? wide : null,
            constraints: BoxConstraints(maxWidth: wide),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.only(topLeft: r, topRight: r, bottomLeft: last && !own ? tail : r, bottomRight: last && own ? tail : r),
            ),
            child: body,
          ),
        ),
        if (out?.failed == true)
          InkWell(
            onTap: onRetry,
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.centerRight,
              child: Text('Not sent. Tap to try again', style: T.sm.copyWith(fontWeight: FontWeight.w500, color: toneColorsOf(context, 'danger').$2)),
            ),
          )
        else if (last)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
            child: Text(sending ? going() : _clock((m['at'] as num).toInt()), style: T.xs.copyWith(color: c.muted)),
          ),
      ]),
    );
  }

  Widget _doc(BuildContext context, String name, num size, String status, Color fg, bool onColour, String? id, {bool raw = false}) {
    final ok = status == 'clean' && id != null;
    final note = switch (status) {
      'clean' => raw ? '${_size(size)}, Not virus-scanned' : _size(size),
      'sending' => 'Sending',
      'pending' => 'Being checked, please wait',
      _ => 'Blocked. This file is not safe to open',
    };
    return InkWell(
      onTap: ok ? () => saveDownload(context, '/api/files/$id') : null,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(children: [
          Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: onColour ? fg.withValues(alpha: .15) : C.of(context).card, borderRadius: BorderRadius.circular(13)),
              child: ZIcon('file', size: 20, color: fg)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.base.copyWith(fontWeight: FontWeight.w500, color: fg)),
              Text(note, style: T.xs.copyWith(color: fg.withValues(alpha: .8))),
            ]),
          ),
          if (ok) Padding(padding: const EdgeInsets.only(left: 8, right: 4), child: ZIcon('download', size: 18, color: fg)),
        ]),
      ),
    );
  }
}

/// A sent picture, loaded with the person's own sign-in.
class _ChatPicture extends StatefulWidget {
  const _ChatPicture(this.id, {this.small = false, this.fit = BoxFit.cover});
  final String id;
  final bool small;
  final BoxFit fit;
  @override
  State<_ChatPicture> createState() => _ChatPictureState();
}

class _ChatPictureState extends State<_ChatPicture> {
  late Uint8List? _bytes = _seen['${widget.id}${widget.small ? '-s' : ''}'];
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (_bytes == null) _load();
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    try {
      final b = await _picture(ApiScope.read(context), widget.id, small: widget.small);
      if (mounted) setState(() => _bytes = b);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context), b = _bytes, inChat = widget.fit == BoxFit.cover;
    if (b != null) {
      return Image.memory(b,
          fit: widget.fit,
          cacheWidth: inChat ? 800 : null,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => Center(child: ZIcon('image', color: c.muted)));
    }
    return ColoredBox(
      color: inChat ? c.tint : Colors.transparent,
      child: Center(
        child: _failed
            ? TextButton(onPressed: _load, child: Text('Tap to load', style: T.sm.copyWith(color: inChat ? c.muted : Colors.white)))
            : const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
      ),
    );
  }
}

/// A chat's pictures full screen: swipe between them, pinch to zoom, and save one only when asked.
class PictureViewer extends StatefulWidget {
  const PictureViewer({super.key, required this.files, required this.start});
  final List<Map> files;
  final int start;
  @override
  State<PictureViewer> createState() => _PictureViewerState();
}

class _PictureViewerState extends State<PictureViewer> {
  late int _i = widget.start;
  late final _pages = PageController(initialPage: widget.start);
  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Widget _button(String icon, String label, VoidCallback onTap) => Tooltip(
        message: label,
        child: InkResponse(
            onTap: onTap, radius: 24, child: SizedBox(width: 48, height: 48, child: Center(child: ZIcon(icon, size: 20, color: Colors.white)))),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
              child: Row(children: [
                Expanded(
                    child: Text('${widget.files[_i]['name']}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: T.base.copyWith(color: Colors.white))),
                _button('download', 'Save to this phone', () => saveDownload(context, '/api/files/${widget.files[_i]['id']}')),
                _button('close', 'Close', () => Navigator.of(context).pop()),
              ]),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (i) => setState(() => _i = i),
                children: [
                  for (final f in widget.files)
                    InteractiveViewer(maxScale: 6, child: SizedBox.expand(child: _ChatPicture('${f['id']}', fit: BoxFit.contain))),
                ],
              ),
            ),
          ]),
        ),
      );
}

/// Three dots and "Name is typing".
class _TypingRow extends StatefulWidget {
  const _TypingRow(this.name);
  final String name;
  @override
  State<_TypingRow> createState() => _TypingRowState();
}

class _TypingRowState extends State<_TypingRow> with SingleTickerProviderStateMixin {
  late final _t = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.disableAnimationsOf(context) ? _t.stop() : _t.repeat();
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
              color: c.panel,
              borderRadius: const BorderRadius.all(Radius.circular(20)).copyWith(bottomLeft: const Radius.circular(6))),
          child: AnimatedBuilder(
            animation: _t,
            builder: (_, _) => Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                () {
                  final up = max(0.0, sin((_t.value - i * .15) * 2 * pi));
                  return Transform.translate(
                    offset: Offset(0, -3 * up),
                    child: Container(
                        width: 6, height: 6, decoration: BoxDecoration(color: c.muted.withValues(alpha: .4 + .6 * up), shape: BoxShape.circle)),
                  );
                }(),
              ],
            ]),
          ),
        ),
        Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
            child: Text('${widget.name} is typing', style: T.xs.copyWith(color: c.muted))),
      ]),
    );
  }
}
