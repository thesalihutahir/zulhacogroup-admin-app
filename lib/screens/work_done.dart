import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/pictures.dart';
import 'router.dart';

// "Our work": finished work on the website (components/admin/work on the website). What is written here is what the
// public pages show.

const _path = '/admin/content/portfolio';
const _api = '/api/admin/content/portfolio';

/// The list: each piece of work with its picture and its website switch.
class WorkDoneList extends StatefulWidget {
  const WorkDoneList({super.key, required this.d, required this.reload});
  final Map d;
  final Future<void> Function() reload;
  @override
  State<WorkDoneList> createState() => _WorkDoneListState();
}

class _WorkDoneListState extends State<WorkDoneList> {
  String _show = '', _world = '', _busy = '';

  Future<void> _open(String id) async {
    await openHref(context, '$_path/$id');
    await widget.reload();
  }

  Future<void> _publish(Map r, bool on) async {
    final api = ApiScope.read(context);
    setState(() => _busy = '${r['id']}');
    final ok = await act(context, () => api.post(_api, {'action': 'publish', 'id': r['id'], 'published': on}),
        done: on ? 'The website shows it now.' : 'Taken off the website.');
    if (ok) await widget.reload();
    if (mounted) setState(() => _busy = '');
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final rows = List<Map>.from(widget.d['rows'] ?? const []);
    final worlds = [
      for (final w in const ['prints', 'multimedia', 'apparel', 'aid', 'group'])
        if (rows.any((r) => r['world'] == w)) (w, '${rows.firstWhere((r) => r['world'] == w)['division']}'.replaceFirst('Zulhaco ', '')),
    ];
    final here = rows.where((r) => _world.isEmpty || r['world'] == _world).toList();
    final live = here.where((r) => r['published'] == true).length;
    final shown = here.where((r) => _show.isEmpty || (r['published'] == true) == (_show == 'live')).toList();

    Widget tile(Map r) {
      final kind = '${r['kind'] ?? ''}', n = (r['pictures'] as num?)?.toInt() ?? 0;
      final muted = T.sm.copyWith(color: c.muted);
      return ZCard(
        padding: const EdgeInsets.all(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(
            button: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _open('${r['id']}'),
              child: Row(children: [
                World(
                  division: '${r['world']}',
                  child: Builder(
                    builder: (context) => SizedBox.square(
                      dimension: 92,
                      child: '${r['cover'] ?? ''}'.isNotEmpty
                          ? WebPicture('${r['cover']}')
                          : DecoratedBox(
                              decoration: BoxDecoration(color: C.of(context).tint, borderRadius: BorderRadius.circular(16)),
                              child: Center(child: ZIcon('image', size: 32, color: C.of(context).primary)),
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    World(
                      division: '${r['world']}',
                      child: Builder(
                          builder: (context) =>
                              Text('${r['division']}', style: T.sm.copyWith(fontSize: 13, fontWeight: FontWeight.w500, color: C.of(context).link))),
                    ),
                    Text('${r['title']}', style: T.base.copyWith(fontSize: 16, fontWeight: FontWeight.w600, height: 1.35, color: c.fg)),
                    if (kind.isNotEmpty) Text(kind, maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
                    Text(
                        [if ('${r['when'] ?? ''}'.isNotEmpty) '${r['when']}', n == 1 ? '1 picture' : n > 0 ? '$n pictures' : 'No picture yet']
                            .join(' · '),
                        style: muted),
                    if (r['featured'] == true)
                      Text(r['world'] == 'group' ? 'Shows first' : 'On the home page', style: T.sm.copyWith(fontWeight: FontWeight.w500, color: c.fg)),
                  ]),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ZSwitch(
                      value: r['published'] == true,
                      label: 'On the website',
                      onChanged: r['canPublish'] == true && _busy.isEmpty ? (on) => _publish(r, on) : null),
                ),
              ),
              if ('${r['url'] ?? ''}'.isNotEmpty)
                ZButton('See it', size: 'sm', variant: BtnVariant.ghost, onPressed: () => openExternal('${r['url']}')),
            ]),
          ),
        ]),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHeader(
          title: 'Our work',
          sub: 'Finished work customers see on the website.',
          action: ZButton('Add work', size: 'sm', icon: 'plus', onPressed: () => _open('new'))),
      const SizedBox(height: 16),
      if (rows.isNotEmpty) ...[
        Segmented(
            items: const [('', 'All'), ('live', 'On the website'), ('drafts', 'Drafts')],
            current: _show,
            badges: {'': here.length, 'live': live, 'drafts': here.length - live},
            onChanged: (x) => setState(() => _show = x)),
        const SizedBox(height: 8),
        if (worlds.length > 1) ...[
          Segmented(items: [('', 'Every division'), ...worlds], current: _world, onChanged: (x) => setState(() => _world = x)),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 8),
      ],
      if (shown.isEmpty)
        rows.isEmpty
            ? EmptyState(
                icon: 'image',
                title: 'No finished work yet',
                body: 'Add pictures of a job you finished. It shows on the website when you publish it.',
                action: ZButton('Add work', icon: 'plus', onPressed: () => _open('new')))
            : const EmptyState(icon: 'image', title: 'Nothing here', body: 'No work matches what you chose above.')
      else
        for (final r in shown) Padding(padding: const EdgeInsets.only(bottom: 12), child: tile(r)),
    ]);
  }
}

/// One piece of work: its pictures, what it is, and how it will look on the website. [w]: `work` of the website's answer.
class WorkDoneForm extends StatefulWidget {
  const WorkDoneForm({super.key, required this.id, required this.w});
  final String id;
  final Map w;
  @override
  State<WorkDoneForm> createState() => _WorkDoneFormState();
}

class _WorkDoneFormState extends State<WorkDoneForm> {
  late final Map _init = Map.from(widget.w['initial'] as Map);
  late final _title = TextEditingController(text: '${_init['title'] ?? ''}');
  late final _about = TextEditingController(text: '${_init['description'] ?? ''}');
  late final _client = TextEditingController(text: '${_init['client'] ?? ''}');
  late String _division = '${_init['division'] ?? ''}', _service = '${_init['service'] ?? ''}', _date = '${_init['date'] ?? ''}';
  late List<String> _images = List<String>.from(_init['images'] ?? const []);
  late bool _featured = _init['featured'] == true;
  bool _busy = false, _sending = false;

  bool get _new => widget.id == 'new';
  bool get _live => widget.w['published'] == true;
  late final List<Map> _divisions = List<Map>.from(widget.w['divisions'] ?? const []);
  List<Opt> get _kinds => optsFrom((widget.w['kinds'] as Map?)?[_division]);
  bool get _canPublish => _divisions.any((d) => (_division.isEmpty || d['value'] == _division) && d['canPublish'] == true);

  @override
  void initState() {
    super.initState();
    for (final x in [_title, _about, _client]) {
      x.addListener(() => setState(() {})); // the picture of the website below follows the typing
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _about.dispose();
    _client.dispose();
    super.dispose();
  }

  Future<void> _save(bool on) async {
    final problem = _division.isEmpty
        ? 'Choose the division first.'
        : _title.text.trim().isEmpty
            ? 'Give it a name first.'
            : on && _images.isEmpty
                ? 'Add at least one picture before you publish it.'
                : '';
    if (problem.isNotEmpty) return toast(context, problem, error: true);
    final api = ApiScope.read(context);
    Map? r;
    setState(() => _busy = true);
    final ok = await act(context, () async {
      r = await api.post(_api, {
        if (!_new) 'id': widget.id,
        'data': {
          'title': _title.text.trim(),
          'division': _division,
          'service': _service,
          'client': _client.text,
          'description': _about.text,
          'images': _images,
          'date': _date,
          'featured': _featured,
          'published': on,
        },
      });
    },
        done: on
            ? (_live ? 'Saved. The website shows it now.' : 'Published. The website shows it now.')
            : (_live ? 'Taken off the website. It is a draft now.' : 'Draft saved.'));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok && r?['id'] != null) {
      // The same page again, with what is now saved: its buttons depend on whether it is on the website.
      (shellNav.currentState ?? Navigator.of(context)).pushReplacement(routeFor('$_path/${r!['id']}'));
    }
  }

  Future<void> _delete() async {
    if (!await confirmSheet(context,
        title: 'Delete this work?',
        message: _live
            ? 'It leaves the website too. This cannot be undone. To keep it for later, take it off the website instead.'
            : 'This cannot be undone.',
        confirmLabel: 'Delete',
        danger: true)) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    final ok = await act(context, () => ApiScope.read(context).post(_api, {'action': 'delete', 'id': widget.id}), done: 'Deleted.');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context), kinds = _kinds, off = _busy || _sending;
    final name = '${_divisions.where((d) => d['value'] == _division).firstOrNull?['label'] ?? ''}';
    final group = _division.isEmpty || _division == 'group';
    final kind = kinds.where((k) => k.value == _service).firstOrNull?.label ?? '';
    final url = '${widget.w['url'] ?? ''}';
    const gap = SizedBox(height: 20);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ZCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PicturePicker(
            label: 'Pictures',
            hint: 'The first is the cover. Tap another to make it the cover. Never use one that shows a phone number or a private person’s name.',
            folder: 'portfolio',
            cover: 'Cover',
            max: 12,
            value: _images,
            onChanged: (x) => setState(() => _images = x),
            onBusy: (x) => setState(() => _sending = x),
          ),
          gap,
          Field(label: 'Name of the work', required: true, child: ZInput(controller: _title, hint: 'Gift boxes for a naming ceremony')),
          gap,
          Field(
            label: 'Division',
            required: true,
            child: ZSelect(
                value: _division,
                title: 'Division',
                placeholder: 'Choose a division',
                options: optsFrom(_divisions),
                onChanged: (x) => setState(() {
                      if (x != _division) _service = '';
                      _division = x;
                    })),
          ),
          if (kinds.isNotEmpty) ...[
            gap,
            Field(
              label: 'Kind of work',
              child: ZSelect(value: _service, title: 'Kind of work', placeholder: 'Choose one', options: kinds, onChanged: (x) => setState(() => _service = x)),
            ),
          ],
          gap,
          Field(
              label: 'About it',
              hint: 'What you made, the material, the size or how many. Leave prices out.',
              child: ZInput(controller: _about, lines: 5)),
          gap,
          Field(label: 'Customer', hint: 'Only if they agreed to be named.', child: ZInput(controller: _client)),
          gap,
          Field(
              label: 'Finished on',
              hint: 'The website shows the month.',
              child: ZDatePicker(value: _date, title: 'Finished on', onChanged: (x) => setState(() => _date = x))),
          gap,
          ZSwitch(
              value: _featured,
              label: group ? 'Show it first' : 'Show it on the $name home page',
              onChanged: (x) => setState(() => _featured = x)),
          Padding(
            padding: const EdgeInsets.only(left: 60),
            child: Text(group ? 'Before the other work on the page.' : 'It also comes first on the Our work page.', style: T.sm.copyWith(color: c.muted)),
          ),
          const SizedBox(height: 24),
          if (_canPublish) ...[
            ZButton(_live ? 'Save changes' : 'Publish', block: true, loading: _busy, onPressed: off ? null : () => _save(true)),
            const SizedBox(height: 10),
          ],
          ZButton(_live && _canPublish ? 'Take off the website' : 'Save as draft',
              block: true, variant: _canPublish ? BtnVariant.outline : BtnVariant.primary, onPressed: off ? null : () => _save(false)),
          if (!_canPublish)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                  _live
                      ? 'Your change is saved as a draft, so this leaves the website until someone who can publish puts it back.'
                      : 'You can save drafts. Someone who can publish puts them on the website.',
                  style: T.sm.copyWith(color: c.muted)),
            ),
          if (!_new && _canPublish) ...[
            const SizedBox(height: 10),
            ZButton('Delete', block: true, variant: BtnVariant.danger, onPressed: off ? null : _delete),
          ],
        ]),
      ),
      const SizedBox(height: 16),
      ZCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('How it looks on the website', style: T.section.copyWith(fontSize: 17, color: c.fg)),
          const SizedBox(height: 14),
          World(
            division: group ? null : _division,
            child: Builder(builder: (context) {
              final c = C.of(context);
              Widget fact(String t, String x) => Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t, style: T.sm.copyWith(color: c.muted)),
                      Text(x.trim().isEmpty ? 'Not shown' : x.trim(), style: T.base.copyWith(fontSize: 15, color: x.trim().isEmpty ? c.muted : c.fg)),
                    ]),
                  );
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                AspectRatio(
                  aspectRatio: 4 / 3,
                  child: Stack(fit: StackFit.expand, children: [
                    _images.isEmpty
                        ? DecoratedBox(
                            decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(20)),
                            child: Center(child: ZIcon('image', size: 36, color: c.muted)))
                        : WebPicture(_images.first, radius: 20),
                    if (_images.length > 1)
                      Positioned(
                        right: 10,
                        bottom: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: c.band, borderRadius: BorderRadius.circular(999)),
                          child: Text('${_images.length} pictures', style: T.sm.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: c.onBand)),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 12),
                Text(_title.text.trim().isEmpty ? 'Name of the work' : _title.text.trim(),
                    style: T.base.copyWith(fontSize: 18, fontWeight: FontWeight.w600, height: 1.35, color: c.fg)),
                Text([if (name.isNotEmpty) name.replaceFirst('Zulhaco ', ''), if (kind.isNotEmpty) kind].join(' · '),
                    style: T.sm.copyWith(color: c.muted)),
                const SizedBox(height: 14),
                Divider(height: 1, color: c.line),
                fact('About it', _about.text),
                fact('Customer', _client.text),
                fact('Finished', _month(_date)),
              ]);
            }),
          ),
          if (url.isNotEmpty) ...[
            const SizedBox(height: 18),
            ZButton('See it on the website', block: true, variant: BtnVariant.outline, onPressed: () => openExternal(url)),
          ],
        ]),
      ),
    ]);
  }
}

const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// "2026-12-05" as "December 2026".
String _month(String iso) {
  final d = DateTime.tryParse(iso);
  return d == null ? '' : '${_months[d.month - 1]} ${d.year}';
}
