import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../ui/kit.dart';
import 'router.dart';

/// Home, exactly as the website's phone Home: greeting, view switch, figures, menu tiles and the panels below.
/// Content comes from /api/app/home, built by the same code as the website's dashboards.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, dynamic>? _d;
  Object? _err;
  String? _view;
  String? _arranging; // 'figures' or 'menu'

  Future<void> _saveOrder(String key, List<String> order) async {
    try {
      await ApiScope.read(context).post('/api/me/prefs', {'key': key, 'order': order});
      if (!mounted) return;
      setState(() => _arranging = null);
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load([String? view]) async {
    try {
      final d = await ApiScope.read(context).get('/api/app/home', {if ((view ?? _view) != null) 'view': (view ?? _view)!});
      if (!mounted) return;
      setState(() {
        _d = Map<String, dynamic>.from(d as Map);
        _err = null;
        _view = d['current'] as String?;
      });
    } catch (e) {
      if (mounted) setState(() => _err = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) {
      return _err == null
          ? const Center(child: CircularProgressIndicator())
          : Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('$_err', textAlign: TextAlign.center)));
    }
    final lenses = List<Map>.from(d['lenses'] ?? []);
    final notes = List<Map>.from(d['notes'] ?? []);
    final figures = List<Map>.from(d['figures'] ?? []);
    final menu = List<Map>.from(d['menu'] ?? []);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        PageHeader(
          title: d['hello'] ?? '',
          sub: d['date'],
          action: d['canCreate'] == true
              ? ZButton('New request', icon: 'plus', size: 'sm', onPressed: () => openHref(context, '/admin/requests/new'))
              : null,
        ),
        if (lenses.length > 1) ...[
          Segmented(
            items: [for (final l in lenses) (l['id'] as String, l['label'] as String)],
            current: d['current'],
            onChanged: (v) {
              setState(() => _view = v);
              _load(v);
            },
          ),
          const SizedBox(height: 16),
        ],
        if (notes.isNotEmpty) ...[_Notes(notes), const SizedBox(height: 16)],
        if (d['attention'] != null) ...[_Attention(List<Map>.from(d['attention'])), const SizedBox(height: 16)],
        Heading(d['figuresTitle'] ?? 'Jobs and orders',
            action: _arranging == 'figures' ? null : 'Arrange', onAction: () => setState(() => _arranging = 'figures')),
        if (_arranging == 'figures')
          Arranger(
            items: [for (final f in figures) (key: '${f['label']}', label: '${f['label']}')],
            onSave: (keys) => _saveOrder('figures:${d['current']}', keys),
            onCancel: () => setState(() => _arranging = null),
          )
        else
          FigureRows(items: [
            for (final f in figures)
              Figure(
                label: f['label'],
                value: '${f['text'] ?? f['value']}',
                icon: f['icon'] ?? 'chart',
                hint: f['hint'],
                tone: f['tone'],
                onTap: f['href'] != null ? () => openHref(context, f['href']) : null,
              ),
          ]),
        const SizedBox(height: 16),
        Heading('Menu', action: _arranging == 'menu' ? null : 'Arrange', onAction: () => setState(() => _arranging = 'menu')),
        if (_arranging == 'menu')
          Arranger(
            items: [for (final m in menu) (key: '${m['href']}', label: '${m['label']}')],
            onSave: (keys) => _saveOrder('menu', keys),
            onCancel: () => setState(() => _arranging = null),
          )
        else
          MenuTiles(items: [
            for (final m in menu) (label: m['label'] as String, icon: m['icon'] as String, onTap: () => openHref(context, m['href'])),
          ]),
        for (final p in List<Map>.from(d['panels'] ?? [])) ...[const SizedBox(height: 16), HomePanel(p)],
      ]),
    );
  }
}

/// "Needs attention": the navy hero card.
class _Attention extends StatelessWidget {
  const _Attention(this.items);
  final List<Map> items;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final live = items.where((i) => (i['n'] as num? ?? 0) > 0).toList();
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: c.band, borderRadius: BorderRadius.circular(24), boxShadow: c.shadowMd),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          ZIcon('bell', size: 16, color: c.onBand.withValues(alpha: .75)),
          const SizedBox(width: 8),
          Text('Needs attention', style: T.sm.copyWith(color: c.onBand.withValues(alpha: .75))),
        ]),
        if (live.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Nothing is late. Good work.', style: T.xl.copyWith(fontWeight: FontWeight.w600, color: c.onBand)),
          )
        else ...[
          const SizedBox(height: 12),
          for (var k = 0; k < live.length; k++) ...[
            if (k > 0) Divider(height: 1, color: c.onBand.withValues(alpha: .15)),
            InkWell(
              onTap: () => openHref(context, live[k]['href']),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(children: [
                  Expanded(child: Text(live[k]['label'], style: T.base.copyWith(color: c.onBand))),
                  Text('${live[k]['n']}', style: T.lg.copyWith(fontWeight: FontWeight.w600, color: c.onBand, fontFeatures: T.tabular)),
                  const SizedBox(width: 8),
                  ZIcon('right', size: 16, color: c.onBand.withValues(alpha: .7)),
                ]),
              ),
            ),
          ],
        ],
      ]),
    );
  }
}

class _Notes extends StatelessWidget {
  const _Notes(this.notes);
  final List<Map> notes;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = toneColorsOf(context, 'warning');
    final errs = notes.where((n) => n['kind'] == 'error').map((n) => n['label']).join(', ');
    final lim = notes.where((n) => n['kind'] == 'limit').toList();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (errs.isNotEmpty)
          Text('Some figures could not be loaded ($errs). Refresh the page; if it continues, check System health.',
              style: T.sm.copyWith(color: fg)),
        if (lim.isNotEmpty)
          Text(
              'Counts use the most recent ${lim.first['limit']} records of: ${lim.map((n) => n['label']).join(', ')}. Older records are not included.',
              style: T.sm.copyWith(color: fg)),
      ]),
    );
  }
}

/// One Home panel: title (+ badge or link), then a list, three figures, rows or activity.
class HomePanel extends StatelessWidget {
  const HomePanel(this.p, {super.key});
  final Map p;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final body = Map<String, dynamic>.from(p['body'] as Map);
    final badge = p['badge'] as Map?;
    final action = p['action'] as Map?;
    Widget content;
    switch (body['kind']) {
      case 'bars':
        content = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${body['total']}',
              style: TextStyle(fontSize: 28, height: 1.25, fontWeight: FontWeight.w600, letterSpacing: -0.56, color: c.fg, fontFeatures: T.tabular)),
          const SizedBox(height: 12),
          Divider(height: 1, color: c.line),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _Dl('Last 7 days', '${body['recent']}')),
            const SizedBox(width: 12),
            Expanded(child: _Dl('7 days before', '${body['before']}')),
          ]),
        ]);
      case 'list':
        final rows = List<Map>.from(body['rows'] ?? []);
        content = rows.isEmpty
            ? Text(body['empty'] ?? 'Nothing yet.', style: T.sm.copyWith(color: c.muted))
            : Column(children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: c.line),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(children: [
                      Expanded(child: Text('${rows[i]['label']}', overflow: TextOverflow.ellipsis, style: T.base.copyWith(color: c.fg))),
                      const SizedBox(width: 12),
                      Text('${rows[i]['text'] ?? rows[i]['value']}',
                          style: T.base.copyWith(fontWeight: FontWeight.w500, color: c.fg, fontFeatures: T.tabular)),
                    ]),
                  ),
                ],
              ]);
      case 'activity':
        final rows = List<Map>.from(body['rows'] ?? []);
        content = rows.isEmpty
            ? Text('No activity yet.', style: T.sm.copyWith(color: c.muted))
            : Column(children: [
                for (final r in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(12)),
                      child: Text('${r['text'] ?? ''}', style: T.sm.copyWith(color: c.fg)),
                    ),
                  ),
              ]);
      default:
        final rows = List<Map>.from(body['rows'] ?? []);
        content = rows.isEmpty
            ? Text(body['empty'] ?? '', style: T.sm.copyWith(color: c.muted))
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (body['big'] != null)
                  Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(body['big'], style: T.title.copyWith(fontWeight: FontWeight.w400, color: c.fg))),
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: c.line),
                  _BlockRow(Map<String, dynamic>.from(rows[i])),
                ],
              ]);
    }
    return Panel(
      title: p['title'],
      action: badge != null
          ? StatusPill(badge['label'], tone: badge['tone'] ?? 'neutral', dot: false)
          : action != null
              ? GestureDetector(
                  onTap: () => openHref(context, action['href']),
                  child: Text(action['label'], style: T.sm.copyWith(color: c.fg, decoration: TextDecoration.underline)),
                )
              : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        content,
        if (p['note'] != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(p['note'], style: T.sm.copyWith(color: c.muted))),
      ]),
    );
  }
}

class _Dl extends StatelessWidget {
  const _Dl(this.k, this.v);
  final String k, v;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(k, style: T.sm.copyWith(color: c.muted)),
      Text(v, style: T.sm.copyWith(fontWeight: FontWeight.w500, color: c.fg, fontFeatures: T.tabular)),
    ]);
  }
}

class _BlockRow extends StatelessWidget {
  const _BlockRow(this.r);
  final Map<String, dynamic> r;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final right = Map<String, dynamic>.from((r['right'] as Map?) ?? {});
    final toneColor = switch (right['tone']) {
      'danger' => toneColorsOf(context, 'danger').$2,
      'warning' => toneColorsOf(context, 'warning').$2,
      'muted' => c.muted,
      _ => c.fg,
    };
    final left = Text.rich(
      TextSpan(children: [
        TextSpan(
          text: '${r['ref'] ?? r['label'] ?? ''}',
          style: r['href'] != null ? const TextStyle(decoration: TextDecoration.underline) : null,
        ),
        if ((r['text'] ?? '') != '') TextSpan(text: '  ${r['text']}', style: TextStyle(color: c.muted)),
      ]),
      style: T.base.copyWith(color: c.fg),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
    final Widget rightW = right['badge'] != null
        ? StatusPill(right['badge']['label'] ?? '', tone: right['badge']['tone'] ?? 'neutral', dot: false)
        : right['value'] != null
            ? Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('${right['value']}', style: T.base.copyWith(color: c.fg)),
                if (right['sub'] != null) Text(right['sub'], style: T.xs.copyWith(color: c.muted)),
              ])
            : Text('${right['text'] ?? ''}', style: T.base.copyWith(color: toneColor));
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [Expanded(child: left), const SizedBox(width: 12), rightW]),
    );
    return r['href'] != null ? InkWell(onTap: () => openHref(context, r['href']), child: row) : row;
  }
}
