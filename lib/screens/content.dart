import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'page.dart';
import 'router.dart';
import 'work_done.dart';

/// /admin/content/{type}: the website's services, portfolio, insights or FAQs.
class ContentListPage extends StatelessWidget {
  const ContentListPage({super.key, required this.type});
  final String type;
  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/content/$type',
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/content/$type') as Map),
        builder: (context, d, reload) {
          final rows = List<Map>.from(d['rows'] ?? const []);
          // Finished work has its own page, once the website sends its pictures.
          if (type == 'portfolio' && (rows.isEmpty || rows.first['world'] != null)) return [WorkDoneList(d: d, reload: reload)];
          Future<void> open(String id) async {
            await openHref(context, '/admin/content/$type/$id');
            await reload();
          }

          return [
            PageHeader(title: '${d['label']}', action: ZButton('New', size: 'sm', icon: 'plus', onPressed: () => open('new'))),
            if (type == 'services' && rows.isEmpty)
              Builder(builder: (context) {
                final (bg, fg) = toneColorsOf(context, 'info');
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
                  child: Text(
                      'No services saved yet. The public site is showing the default service names from your company profile. Add services here to give them full descriptions and photos.',
                      style: T.base.copyWith(color: fg, height: 1.5)),
                );
              }),
            DataCards<Map>(
              rows: rows,
              empty: const EmptyState(icon: 'file', title: 'Nothing here yet', body: 'Create the first item.'),
              columns: [
                (label: 'Title', cell: (r) => LinkText('${r['title'] ?? ''}', onTap: () => open('${r['id']}'))),
                if (d['hasDivision'] == true) (label: 'Division', cell: (r) => Text('${r['division'] ?? ''}')),
                (
                  label: 'Status',
                  cell: (r) => StatusPill(r['published'] == true ? 'Published' : 'Draft', tone: r['published'] == true ? 'success' : 'warning'),
                ),
              ],
            ),
          ];
        },
      );
}

/// /admin/content/{type}/{id} ("new" for a new item): the website's ContentForm.
class ContentEditPage extends StatelessWidget {
  const ContentEditPage({super.key, required this.type, required this.id});
  final String type, id;
  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/content/$type/$id',
        gap: 16,
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/content/$type/$id') as Map),
        builder: (context, d, _) => d['work'] is Map
            ? [PageHeader(title: id == 'new' ? 'Add finished work' : 'Edit work'), WorkDoneForm(id: id, w: d['work'] as Map)]
            : [
          PageHeader(title: id == 'new' ? 'New ${'${d['label']}'.toLowerCase()} item' : 'Edit', sub: '${d['label']}'),
          ContentForm(type: type, id: id, d: d),
        ],
      );
}

class ContentForm extends StatefulWidget {
  const ContentForm({super.key, required this.type, required this.id, required this.d});
  final String type, id;
  final Map d;
  @override
  State<ContentForm> createState() => _ContentFormState();
}

class _ContentFormState extends State<ContentForm> {
  late final List<Map> fields = List<Map>.from(widget.d['fields'] ?? const []);
  final Map<String, TextEditingController> _text = {};
  final Map<String, dynamic> _v = {};
  bool _busy = false;
  int _up = 0;

  static const _textTypes = {'text', 'textarea', 'number'};
  static const _mime = {'png': 'image/png', 'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'webp': 'image/webp', 'avif': 'image/avif'};

  @override
  void initState() {
    super.initState();
    final init = Map<String, dynamic>.from(widget.d['initial'] ?? const {});
    for (final f in fields) {
      final k = '${f['key']}', t = '${f['type']}';
      if (_textTypes.contains(t)) {
        _text[k] = TextEditingController(text: init[k] == null ? '' : '${init[k]}');
      } else {
        _v[k] = switch (t) {
          'checkbox' => init[k] == true,
          'images' => List<String>.from(init[k] ?? const []),
          _ => '${init[k] ?? ''}',
        };
      }
    }
    // Fields the form does not show (id, createdBy…) go back as they came, as the website's form keeps them.
    for (final e in init.entries) {
      if (!_v.containsKey(e.key) && !_text.containsKey(e.key)) _v[e.key] = e.value;
    }
  }

  @override
  void dispose() {
    for (final x in _text.values) {
      x.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> get _data => {..._v, for (final e in _text.entries) e.key: e.value.text};

  Future<void> _addImages(Map f) async {
    final key = '${f['key']}';
    final max = (f['max'] as num?)?.toInt() ?? 12;
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: _mime.keys.toList());
    if (!mounted) return;
    final api = ApiScope.read(context);
    for (final file in files) {
      final ext = file.name.split('.').last.toLowerCase();
      final size = await file.xFile.length();
      if (!mounted) return;
      if (!_mime.containsKey(ext) || size > 10 * 1024 * 1024) {
        toast(context, '${file.name}: use PNG, JPG or WebP under 10 MB.', error: true);
        continue;
      }
      try {
        final url = await api.uploadContentImage(widget.type,
            name: file.name, size: size, bytes: file.readAsByteStream(), contentType: _mime[ext]!, onProgress: (p) => setState(() => _up = p));
        setState(() {
          _v[key] = [...List<String>.from(_v[key] ?? const []), url].take(max).toList();
          _up = 0;
        });
      } catch (_) {
        if (mounted) toast(context, 'Upload failed. Make sure you are signed in, then try again.', error: true);
        if (mounted) setState(() => _up = 0);
      }
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    Map<String, dynamic>? r;
    final ok = await act(context, () async {
      r = await ApiScope.read(context)
          .post('/api/admin/content/${widget.type}', {if (widget.id != 'new') 'id': widget.id, 'data': _data});
    }, done: 'Saved.');
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    if (r?['publishedForced'] == true) toast(context, 'Saved as a draft. Your role cannot publish.', info: true);
    if (widget.id == 'new' && r?['id'] != null) {
      (shellNav.currentState ?? Navigator.of(context)).pushReplacement(routeFor('/admin/content/${widget.type}/${r!['id']}'));
    }
  }

  Future<void> _delete() async {
    if (!await confirmSheet(context, title: 'Delete this item?', message: 'This cannot be undone.', confirmLabel: 'Delete', danger: true)) return;
    if (!mounted) return;
    setState(() => _busy = true);
    final ok = await act(context, () => ApiScope.read(context).post('/api/admin/content/${widget.type}', {'action': 'delete', 'id': widget.id}),
        done: 'Deleted.');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final canPublish = widget.d['canPublish'] == true;
    final divs = optsFrom(widget.d['divisionOptions']);
    Widget field(Map f) {
      final k = '${f['key']}', t = '${f['type']}', label = '${f['label']}';
      switch (t) {
        case 'checkbox':
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Opacity(
              opacity: canPublish ? 1 : .5,
              child: IgnorePointer(
                ignoring: !canPublish,
                child: ZSwitch(value: _v[k] == true, label: label, onChanged: (x) => setState(() => _v[k] = x)),
              ),
            ),
            if (!canPublish) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Your role saves drafts only.', style: T.sm.copyWith(color: c.muted))),
          ]);
        case 'images':
          final list = List<String>.from(_v[k] ?? const []);
          final max = (f['max'] as num?)?.toInt() ?? 12;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(label, style: T.sm.copyWith(fontWeight: FontWeight.w500, color: c.fg)),
            if (list.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 12, runSpacing: 12, children: [
                for (final u in list)
                  Stack(clipBehavior: Clip.none, children: [
                    Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: c.line)),
                      clipBehavior: Clip.antiAlias,
                      child: Image.network(u, fit: BoxFit.cover, errorBuilder: (_, _, _) => ColoredBox(color: c.tint)),
                    ),
                    Positioned(
                      right: -8,
                      top: -8,
                      child: Semantics(
                        button: true,
                        label: 'Remove image',
                        child: GestureDetector(
                          onTap: () => setState(() => _v[k] = list.where((x) => x != u).toList()),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(color: c.fg, shape: BoxShape.circle),
                            alignment: Alignment.center,
                            child: ZIcon('close', size: 14, color: c.page),
                          ),
                        ),
                      ),
                    ),
                  ]),
              ]),
            ],
            if (list.length < max) ...[
              const SizedBox(height: 12),
              ZDropzone(onTap: () => _addImages(f), label: 'Drop images or tap to choose', hint: 'PNG, JPG, WebP or SVG, up to 10 MB'),
            ],
            if (_up > 0) ...[const SizedBox(height: 12), Text('Uploading $_up%', style: T.sm.copyWith(color: c.muted))],
          ]);
        case 'division':
          return Field(
            label: label,
            required: f['required'] == true,
            child: ZSelect(value: '${_v[k] ?? ''}', title: 'Division', options: divs, placeholder: 'Choose a division', onChanged: (x) => setState(() => _v[k] = x)),
          );
        case 'date':
          return Field(
              label: label,
              required: f['required'] == true,
              child: ZDatePicker(value: '${_v[k] ?? ''}', onChanged: (x) => setState(() => _v[k] = x)));
        default:
          return Field(
            label: label,
            required: f['required'] == true,
            child: ZInput(
              controller: _text[k],
              lines: t == 'textarea' ? ((f['rows'] as num?)?.toInt() ?? 3) : 1,
              keyboard: t == 'number' ? TextInputType.number : null,
            ),
          );
      }
    }

    return ZCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < fields.length; i++) ...[if (i > 0) const SizedBox(height: 20), field(fields[i])],
        const SizedBox(height: 32),
        Wrap(spacing: 12, runSpacing: 12, children: [
          ZButton('Save', loading: _busy, onPressed: _busy ? null : _save),
          if (widget.id != 'new' && canPublish) ZButton('Delete', variant: BtnVariant.danger, onPressed: _busy ? null : _delete),
        ]),
      ]),
    );
  }
}
