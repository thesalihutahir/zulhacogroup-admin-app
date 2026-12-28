// What the Money screens share (components/admin/money on the website, approved 27 Dec 2026).
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart' show PdfViewer, PdfViewerParams;

import '../core/api.dart';
import '../core/format.dart';
import '../core/sound.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'take_payment.dart' show moneyText;

/// Posts something, with the sound and the words for how it went. Returns the answer, or null when it was refused.
Future<Map?> send(BuildContext context, String path, Map<String, dynamic> body, [String? done]) async {
  try {
    final r = await ApiScope.read(context).post(path, body);
    Sound.play('success');
    final words = done ?? '${r['message'] ?? 'Saved.'}';
    if (context.mounted && words.isNotEmpty) toast(context, words);
    return r;
  } catch (e) {
    Sound.play('error');
    if (context.mounted) toast(context, '$e', error: true);
    return null;
  }
}

/// The big naira box of the money forms, with commas as the person types.
class AmountBox extends StatelessWidget {
  const AmountBox({super.key, required this.controller, required this.onChanged, required this.label});
  final TextEditingController controller;
  final VoidCallback onChanged;
  final String label;
  @override
  Widget build(BuildContext context) {
    final big = T.title.copyWith(fontSize: 28, height: 1.2, letterSpacing: -.56, color: C.of(context).fg, fontFeatures: T.tabular);
    return Semantics(
      label: label,
      child: TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (v) {
          final t = moneyText(v);
          if (t != v) controller.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
          onChanged();
        },
        style: big,
        decoration: bigNairaDecoration(context, big),
      ),
    );
  }
}

/// Words in a soft amber (or red) card, with an optional underlined link after them.
class WarnCard extends StatelessWidget {
  const WarnCard(this.text, {super.key, this.tone = 'warning', this.link, this.onLink, this.child});
  final String text, tone;
  final String? link;
  final VoidCallback? onLink;
  final Widget? child;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = toneColorsOf(context, tone);
    return Container(
      width: double.infinity,
      // the link keeps a 44 pixel touch height, so it needs less room under it
      padding: EdgeInsets.fromLTRB(16, 16, 16, link == null ? 16 : 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text, style: T.base.copyWith(color: fg)),
        if (link != null)
          Semantics(
            button: true,
            child: InkWell(
              onTap: onLink,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: 1,
                  child: Text(link!, style: T.base.copyWith(color: fg, fontWeight: FontWeight.w600, decoration: TextDecoration.underline, decorationColor: fg)),
                ),
              ),
            ),
          ),
        ?child,
      ]),
    );
  }
}

/// "Salihu will approve it": who gives the second yes, or what to do when nobody can.
class ApproverCard extends StatelessWidget {
  const ApproverCard({super.key, required this.names, required this.note, required this.nobody});
  final List<String> names;
  final String note, nobody;
  @override
  Widget build(BuildContext context) {
    if (names.isEmpty) return WarnCard('$nobody Give a second person that switch under Settings, Staff and positions.');
    final c = C.of(context);
    return ZCard(
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        Avatar(name: names.first, size: 42),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${[for (final n in names) n.split(RegExp(r'[\s@]')).first].join(' or ')} will approve it',
                style: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: c.fg)),
            Text(note, style: T.sm.copyWith(fontSize: 13, color: c.muted)),
          ]),
        ),
      ]),
    );
  }
}

/// The figure at the top of a drawer.
class BigFigure extends StatelessWidget {
  const BigFigure(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) =>
      Text(text, style: T.title.copyWith(fontSize: 28, letterSpacing: -.84, color: C.of(context).fg, fontFeatures: T.tabular));
}

/// Rows inside a drawer: on the soft tint, no shadow.
class SoftItems extends StatelessWidget {
  const SoftItems({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(24)),
      child: Material(
        type: MaterialType.transparency,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, w) in children.indexed) ...[if (i > 0) Divider(height: 1, thickness: 1, color: c.line.withValues(alpha: .6)), w],
        ]),
      ),
    );
  }
}

/// What a drawer is doing now: it redraws itself on [set], and its buttons wait while [busy].
class Work extends ChangeNotifier {
  bool busy = false, _gone = false;
  void set([VoidCallback? fn]) {
    fn?.call();
    if (!_gone) notifyListeners();
  }

  Future<R> hold<R>(Future<R> Function() fn) async {
    set(() => busy = true);
    try {
      return await fn();
    } finally {
      set(() => busy = false);
    }
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}

/// A drawer with one row of equal buttons at the foot. [foot] returns null when there is nothing to do.
Future<R?> workDrawer<R>(BuildContext context,
    {required String title, required List<Widget> Function(BuildContext ctx, Work w) body, List<ZButton>? Function(BuildContext ctx, Work w)? foot}) async {
  final w = Work();
  final some = foot != null && (foot(context, w) ?? const []).isNotEmpty;
  final r = await showZDrawer<R>(
    context,
    title: title,
    body: (ctx) => ListenableBuilder(
      listenable: w,
      builder: (ctx, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, x) in body(ctx, w).indexed) ...[if (i > 0) const SizedBox(height: 20), x],
      ]),
    ),
    footer: !some
        ? null
        : (ctx) => [
              ListenableBuilder(
                listenable: w,
                builder: (ctx, _) => Row(children: [
                  for (final (i, b) in (foot(ctx, w) ?? const <ZButton>[]).indexed) ...[if (i > 0) const SizedBox(width: 10), Expanded(child: b)],
                ]),
              ),
            ],
  );
  disposeLater([w]);
  return r;
}

/// Asks for a one-time code before money moves. [run] sends it and throws when it is refused, and the reason then
/// shows under the box. Returns true when it went through.
Future<bool> askCode(BuildContext context,
        {required String title,
        required String text,
        required String label,
        required String action,
        required Future<void> Function(String code) run}) async =>
    await showZSheet<bool>(context, title: title, close: false, body: (_) => _CodeBody(text: text, label: label, action: action, run: run)) == true;

class _CodeBody extends StatefulWidget {
  const _CodeBody({required this.text, required this.label, required this.action, required this.run});
  final String text, label, action;
  final Future<void> Function(String code) run;
  @override
  State<_CodeBody> createState() => _CodeBodyState();
}

class _CodeBodyState extends State<_CodeBody> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_busy || _code.text.length < 4) return;
    setState(() => (_busy = true, _error = null));
    try {
      await widget.run(_code.text);
      Sound.play('success');
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      Sound.play('error');
      if (mounted) setState(() => (_busy = false, _error = '$e'));
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy,
        child: SoftFields(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 8),
            Text(widget.text, style: T.base.copyWith(color: C.of(context).fg)),
            const SizedBox(height: 16),
            Field(
              label: widget.label,
              error: _error,
              child: Semantics(
                label: widget.label,
                child: TextField(
                  controller: _code,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _go(),
                  style: T.title.copyWith(fontSize: 24, letterSpacing: 7, color: C.of(context).fg, fontFeatures: T.tabular),
                  decoration: zInputDecoration(context),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(flex: 4, child: ZButton('Not now', block: true, variant: BtnVariant.outline, onPressed: _busy ? null : () => Navigator.of(context).pop(false))),
              const SizedBox(width: 10),
              Expanded(flex: 5, child: ZButton(widget.action, block: true, loading: _busy, onPressed: _code.text.length < 4 ? null : _go)),
            ]),
          ]),
        ),
      );
}

/// "Take a photo of the bill": one picture or PDF, sent to private storage. [value]: { path, name } or null.
class BillDrop extends StatefulWidget {
  const BillDrop({super.key, required this.value, required this.onChanged, required this.onBusy});
  final Map<String, String>? value;
  final ValueChanged<Map<String, String>?> onChanged;
  final ValueChanged<bool> onBusy;
  @override
  State<BillDrop> createState() => _BillDropState();
}

class _BillDropState extends State<BillDrop> {
  int? _pct;
  String _error = '';

  Future<void> _take() async {
    setState(() => _error = '');
    final how = await pickOption(context,
        title: 'Add the bill',
        icons: const {'camera': 'camera', 'file': 'file'},
        options: const [(value: 'camera', label: 'Take a photo'), (value: 'file', label: 'Choose a photo or PDF')]);
    if (how == null || !mounted) return;
    String name;
    int size;
    Stream<List<int>> bytes;
    String? type;
    try {
      if (how == 'camera') {
        final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 2200, maxHeight: 2200, imageQuality: 85);
        if (x == null) return;
        (name, size, bytes, type) = ('bill-${lagosToday()}.jpg', await x.length(), x.openRead(), 'image/jpeg');
      } else {
        final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg', 'webp']);
        if (f == null) return;
        (name, size, bytes, type) = (f.name, await f.xFile.length(), f.readAsByteStream(), f.xFile.mimeType);
      }
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() => _error = e.code == 'camera_access_denied'
            ? 'This app may not use the camera. Allow it in the phone’s settings, or choose a photo.'
            : 'The camera did not open. Choose a photo instead.');
      }
      return;
    }
    if (!mounted) return;
    if (size > 25 * 1024 * 1024) return setState(() => _error = 'Use a file under 25 MB.');
    final api = ApiScope.read(context);
    setState(() => _pct = 0);
    widget.onBusy(true);
    try {
      final path = await api.uploadFile(name: name, size: size, bytes: bytes, contentType: type, onProgress: (p) {
        if (mounted) setState(() => _pct = p);
      });
      if (mounted) widget.onChanged({'path': path, 'name': name});
    } catch (_) {
      if (mounted) setState(() => _error = 'The bill did not upload. Check the internet and try again.');
    }
    if (mounted) {
      setState(() => _pct = null);
      widget.onBusy(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context), v = widget.value;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (v != null)
        Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.only(left: 16, right: 4),
          decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            ZIcon('file', size: 20, color: c.link),
            const SizedBox(width: 12),
            Expanded(
                child: Text('${v['name']}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: T.base.copyWith(fontWeight: FontWeight.w500, color: c.fg))),
            RoundButton('close', label: 'Remove ${v['name']}', onTap: () => widget.onChanged(null)),
          ]),
        )
      else
        ZDropzone(slim: true, disabled: _pct != null, onTap: _take, label: _pct == null ? 'Take a photo of the bill' : 'Adding the bill, $_pct%'),
      if (_error.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Semantics(liveRegion: true, child: Text(_error, style: T.sm.copyWith(color: toneColorsOf(context, 'danger').$2))),
        ),
    ]);
  }
}

/// Something to paste elsewhere, with a copy button.
class CopyLine extends StatefulWidget {
  const CopyLine(this.text, this.label, {super.key});
  final String text, label;
  @override
  State<CopyLine> createState() => _CopyLineState();
}

class _CopyLineState extends State<CopyLine> {
  bool _done = false;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(16)),
        child: Text(widget.text, style: T.sm.copyWith(color: c.fg)),
      ),
      const SizedBox(height: 8),
      ZButton(_done ? 'Copied' : widget.label, size: 'sm', variant: BtnVariant.soft, icon: _done ? 'check' : 'copy', onPressed: () async {
        await Clipboard.setData(ClipboardData(text: widget.text));
        Sound.play('tap');
        if (mounted) setState(() => _done = true);
      }),
    ]);
  }
}

/// A bill or another stored file on the whole screen: a picture or a PDF, saved to the phone only when asked.
Future<void> openFile(BuildContext context, String id, String name) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => FilePage(id: id, name: name)));

class FilePage extends StatefulWidget {
  const FilePage({super.key, required this.id, required this.name});
  final String id, name;
  @override
  State<FilePage> createState() => _FilePageState();
}

class _FilePageState extends State<FilePage> {
  ({Uint8List bytes, String name, String type})? _file;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final Api api = ApiScope.read(context);
      final f = await api.download('/api/files/${widget.id}');
      if (mounted) setState(() => _file = f);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = _file;
    Widget words(String t) =>
        Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(t, textAlign: TextAlign.center, style: T.base.copyWith(color: Colors.white))));
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
            child: Row(children: [
              Expanded(child: Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.base.copyWith(color: Colors.white))),
              for (final (icon, label, onTap) in <(String, String, VoidCallback)>[
                if (f != null)
                  ('download', 'Save to this phone', () => FilePicker.saveFile(fileName: f.name, bytes: f.bytes, mimeType: f.type)),
                ('close', 'Close', () => Navigator.of(context).pop()),
              ])
                Tooltip(
                  message: label,
                  child: InkResponse(
                      onTap: onTap, radius: 24, child: SizedBox(width: 48, height: 48, child: Center(child: ZIcon(icon, size: 20, color: Colors.white)))),
                ),
            ]),
          ),
          Expanded(
            child: _error.isNotEmpty
                ? words(_error)
                : f == null
                    ? const Center(child: CircularProgressIndicator(color: Colors.white))
                    : f.type == 'application/pdf'
                        ? PdfViewer.data(f.bytes, sourceName: widget.id, params: const PdfViewerParams(backgroundColor: Colors.black))
                        : InteractiveViewer(
                            maxScale: 6,
                            child: SizedBox.expand(
                                child: Image.memory(f.bytes,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, _, _) => words('This file cannot be shown here. Save it to this phone to open it.')))),
          ),
        ]),
      ),
    );
  }
}

/// A row of a drawer or page that is only words and figures, on a white card.
Widget linesCard(Widget child) => ZCard(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18), child: child);

/// The figures a list of [label, value] pairs from the website turns into (MoneyLines).
List<(String, Object, bool)> lineRows(dynamic list) => [
      for (final r in List<List>.from(list ?? const [])) ('${r[0]}', '${r[1] ?? ''}', false),
    ];

/// Items under a page's list that lead somewhere else.
Widget moreItem(BuildContext context, {required String icon, required String title, required String sub, required VoidCallback onTap}) =>
    Padding(padding: const EdgeInsets.only(top: 12), child: Items(children: [Item(icon: icon, title: title, sub: sub, onTap: onTap)]));
