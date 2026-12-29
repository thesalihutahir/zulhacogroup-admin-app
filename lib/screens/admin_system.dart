import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'page.dart';
import 'records.dart' show gapCol, mutedText;
import 'router.dart' show openHref;

// Company details, Who did what and System health, as the website's phone admin shows them.

Color _dangerFg(BuildContext context) => toneColorsOf(context, 'danger').$2;

// ───────────────────────────── /admin/activity (ActivityList.jsx) ─────────────────────────────

/// The latest 200 actions as slim cards; tap one for the details. Data: GET /api/app/activity.
class ActivityPage extends StatelessWidget {
  const ActivityPage({super.key});

  static Future<void> open(BuildContext context, Map r) => showZSheet<void>(
    context,
    title: 'Activity',
    body: (ctx) {
      final c = C.of(ctx);
      Widget line(String k, Widget v) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 96,
              child: Text(k, style: T.sm.copyWith(color: c.muted)),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: DefaultTextStyle.merge(
                style: T.sm.copyWith(color: c.fg),
                child: v,
              ),
            ),
          ],
        ),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${r['text'] ?? ''}', style: T.base.copyWith(color: c.fg)),
          const SizedBox(height: 16),
          line('Who', Text('${r['actor'] ?? ''}')),
          line('When', Text('${r['whenFull'] ?? ''}')),
          line('Action', Text('${r['actionText'] ?? ''}')),
          if (r['record'] != null)
            line(
              'Record',
              r['href'] != null
                  ? InkWell(
                      onTap: () {
                        Navigator.of(ctx).pop();
                        openHref(context, '${r['href']}');
                      },
                      child: Text(
                        '${r['record']}',
                        style: TextStyle(color: c.link, decoration: TextDecoration.underline, decorationColor: c.link),
                      ),
                    )
                  : Text('${r['record']}'),
            ),
          for (final l in List<List>.from(r['lines'] ?? const []))
            line('${l[0]}', Text('${l[1]}')),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/activity',
    load: (ctx) async => Map<String, dynamic>.from(
      await ApiScope.read(ctx).get('/api/app/activity') as Map,
    ),
    builder: (context, d, reload) {
      final rows = List<Map>.from(d['rows'] ?? const []);
      return [
        const PageTitle(
          'Activity log',
          sub: 'The latest 200 actions. Tap one for the details. Entries cannot be edited or deleted from the website.',
        ),
        ActivityRows(rows),
      ];
    },
  );
}

/// ActivityList.jsx: slim cards (text, time on the right, 6px apart); tap one for the full entry.
class ActivityRows extends StatelessWidget {
  const ActivityRows(this.rows, {super.key, this.empty = 'No activity yet.'});
  final List<Map> rows;
  final String empty;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    if (rows.isEmpty) return mutedText(context, empty);
    return gapCol([
      for (final r in rows)
        ZCard(
          radius: 16,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          onTap: () => ActivityPage.open(context, r),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  '${r['text'] ?? ''}',
                  style: T.sm.copyWith(color: c.fg, height: 1.375),
                ),
              ),
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '${r['when'] ?? ''}',
                  style: TextStyle(
                    fontSize: 11,
                    color: c.muted,
                    fontFeatures: T.tabular,
                  ),
                ),
              ),
            ],
          ),
        ),
    ], 6);
  }
}

// ───────────────────────────── /admin/system (system page + TestDataPanel.jsx) ─────────────────────────────

/// One block of system rows (lib/core/home-blocks.js): a name, a few words and a figure or a status.
class _SystemPanel extends StatelessWidget {
  const _SystemPanel(this.p);
  final Map p;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context), body = p['body'] as Map? ?? const {};
    final rows = List<Map>.from(body['rows'] ?? const []), note = '${p['note'] ?? ''}';
    return Panel(
      title: '${p['title']}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (rows.isEmpty) Text('${body['empty'] ?? 'Nothing yet.'}', style: T.sm.copyWith(color: c.muted)),
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) Divider(height: 1, color: c.line),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(children: [
              Expanded(
                child: Text(['${r['ref'] ?? r['label'] ?? ''}', '${r['text'] ?? ''}'].where((x) => x.isNotEmpty).toSet().join(', '),
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: T.base.copyWith(color: c.fg)),
              ),
              const SizedBox(width: 12),
              if ((r['right'] as Map?)?['badge'] case final Map b)
                StatusPill('${b['label'] ?? ''}', tone: '${b['tone'] ?? 'neutral'}')
              else
                Text('${(r['right'] as Map?)?['value'] ?? (r['right'] as Map?)?['text'] ?? r['value'] ?? ''}',
                    style: T.base.copyWith(fontWeight: FontWeight.w500, color: c.fg, fontFeatures: T.tabular)),
            ]),
          ),
        ],
        if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(note, style: T.sm.copyWith(color: c.muted))),
      ]),
    );
  }
}

/// Background jobs, email, uploads, configuration and (owner only) test data. Data: GET /api/app/system.
class SystemPage extends StatelessWidget {
  const SystemPage({super.key});
  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/system',
    gap: 24,
    load: (ctx) async => Map<String, dynamic>.from(
      await ApiScope.read(ctx).get('/api/app/system') as Map,
    ),
    builder: (context, d, reload) {
      final c = C.of(context);
      final figures = List<Map>.from(d['figures'] ?? const []);
      final config = List<Map>.from(d['config'] ?? const []);
      return [
        const PageTitle(
          'System health',
          sub: 'Background jobs, email delivery, uploads and which services are configured. Values of keys are never shown.',
        ),
        for (final rows in [
          [
            for (final x in List<Map>.from(d['attention'] ?? const []))
              if (((x['n'] as num?) ?? 0) > 0)
                Item(
                  icon: 'alert',
                  tone: 'warning',
                  title: '${x['label']}',
                  value: '${x['n']}',
                  onTap: x['href'] == null ? null : () => openHref(context, '${x['href']}'),
                ),
          ],
          [
            for (final f in figures)
              Item(
                icon: '${f['icon'] ?? 'chart'}',
                tone: {'danger', 'warning'}.contains(f['tone']) ? '${f['tone']}' : null,
                title: '${f['label']}',
                sub: f['hint'] as String?,
                value: '${f['text'] ?? f['value']}',
                onTap: f['href'] == null ? null : () => openHref(context, '${f['href']}'),
              ),
          ],
        ])
          if (rows.isNotEmpty) Items(children: rows),
        for (final p in List<Map>.from(d['panels'] ?? const [])) _SystemPanel(p),
        Panel(
          title: 'Configuration',
          child: Column(
            children: [
              for (final (i, x) in config.indexed) ...[
                if (i > 0) Divider(height: 1, color: c.line),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      ZIcon(
                        x['ok'] == true
                            ? 'success'
                            : (x['need'] == true ? 'error' : 'info'),
                        size: 20,
                        color: x['ok'] == true
                            ? toneColorsOf(context, 'success').$2
                            : (x['need'] == true
                                  ? _dangerFg(context)
                                  : c.muted),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: '${x['label']}'),
                              if ('${x['note'] ?? ''}'.isNotEmpty)
                                TextSpan(
                                  text: '  ${x['note']}',
                                  style: T.sm.copyWith(color: c.muted),
                                ),
                            ],
                          ),
                          style: T.base.copyWith(color: c.fg),
                        ),
                      ),
                      const SizedBox(width: 12),
                      StatusPill(
                        x['ok'] == true
                            ? 'Set'
                            : (x['need'] == true ? 'Missing' : 'Not set'),
                        tone: x['ok'] == true
                            ? 'success'
                            : (x['need'] == true ? 'danger' : 'neutral'),
                        dot: false,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (d['owner'] == true && d['testdata'] != null)
          _TestData(Map<String, dynamic>.from(d['testdata'] as Map), reload),
      ];
    },
  );
}

const _divShort = {
  '*': 'All',
  'prints': 'Prints',
  'multimedia': 'Multimedia',
  'apparel': 'Apparel',
  'aid': 'Aid',
};

/// Super Admin only: add test logins and fake records, clear them, and the one-way go-live clear-out.
class _TestData extends StatefulWidget {
  const _TestData(this.s, this.reload);
  final Map<String, dynamic> s;
  final Future<void> Function() reload;
  @override
  State<_TestData> createState() => _TestDataState();
}

class _TestDataState extends State<_TestData> {
  final _confirm = TextEditingController();
  String? _mode; // 'clear' | 'golive'
  bool _busy = false;

  @override
  void dispose() {
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _run(Map<String, dynamic> body, String done) async {
    setState(() => _busy = true);
    final api = ApiScope.read(context);
    final ok = await act(
      context,
      () => api.post('/api/admin/testdata', body),
      done: done,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        _mode = null;
        _confirm.clear();
      }
    });
    if (ok) await widget.reload();
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final s = widget.s;
    final logins = List<Map>.from(s['logins'] ?? const []);
    final problems = List<String>.from(s['problems'] ?? const []);
    final preview = Map<String, dynamic>.from(s['preview'] ?? const {});
    final real = (preview['real'] as num?) ?? 0, blocked = '${preview['blocked'] ?? ''}'; // why clearing must wait
    if (s['locked'] == true) {
      return Panel(
        title: 'Test data',
        child: Row(
          children: [
            ZIcon('lock', size: 18, color: c.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'The site is live. Test data was cleared and is switched off for good.',
                style: T.base.copyWith(color: c.fg),
              ),
            ),
          ],
        ),
      );
    }
    final word = _mode == 'golive' ? 'GO LIVE' : 'CLEAR';
    final (dbg, dfg) = toneColorsOf(context, 'danger');
    final (wbg, wfg) = toneColorsOf(context, 'warning');
    return Panel(
      title: 'Test data',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (s['seededAt'] == null)
            gapCol([
              mutedText(
                context,
                'Adds a sign-in for every role (Staff for each division) and two test clients, then fake requests, quotes, '
                'orders, invoices, payments and tasks. No email is sent and no money moves. Takes about a minute.',
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: ZButton(
                  'Add test logins and data',
                  icon: 'plus',
                  loading: _busy && _mode == null,
                  onPressed: _busy
                      ? null
                      : () => _run({
                          'action': 'seed',
                        }, 'Test logins and data added.'),
                ),
              ),
            ], 12)
          else
            gapCol([
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'Password for every test sign-in: '),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: c.tint,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: SelectableText(
                          '${s['password'] ?? ''}',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            color: c.fg,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                style: T.base.copyWith(color: c.fg),
              ),
              Text(
                'Staff sign in at /admin/login, clients at /account/login.',
                style: T.sm.copyWith(color: c.muted),
              ),
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: c.line),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    for (final (i, l) in logins.indexed) ...[
                      if (i > 0) Divider(height: 1, color: c.line),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: _LoginRow(l),
                      ),
                    ],
                  ],
                ),
              ),
              if (problems.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: wbg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Theme(
                    data: Theme.of(context)
                        .copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        '${problems.length} test records could not be made',
                        style: T.sm.copyWith(color: wfg),
                      ),
                      children: [
                        for (final p in problems)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '•  $p',
                              style: T.sm.copyWith(color: wfg),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ], 12),
          const SizedBox(height: 24),
          Divider(height: 1, color: c.line),
          const SizedBox(height: 20),
          Text(
            'Clear',
            style: T.base.copyWith(fontWeight: FontWeight.w600, color: c.fg),
          ),
          const SizedBox(height: 4),
          Text(
            'Now: ${preview['records'] ?? 0} records and ${preview['accounts'] ?? 0} sign-in accounts would go (every client and '
            'every test login). Your account, other staff you added yourself, settings, roles and website content stay.'
            '${real > 0 ? ' $real records of real payments and transfers stay too, with their customers and the whole job each belongs to.' : ''}',
            style: T.sm.copyWith(color: c.muted),
          ),
          if (blocked.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: wbg, borderRadius: BorderRadius.circular(16)),
              child: Text(blocked, style: T.sm.copyWith(color: wfg)),
            ),
          ],
          const SizedBox(height: 12),
          if (_mode == null)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ZButton(
                  'Clear test data',
                  icon: 'refresh',
                  variant: BtnVariant.outline,
                  onPressed: _busy || blocked.isNotEmpty
                      ? null
                      : () => setState(() => _mode = 'clear'),
                ),
                ZButton(
                  'Clear and go live',
                  icon: 'flag',
                  variant: BtnVariant.danger,
                  onPressed: _busy || blocked.isNotEmpty
                      ? null
                      : () => setState(() => _mode = 'golive'),
                ),
              ],
            )
          else
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: dbg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: gapCol([
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: _mode == 'golive'
                            ? 'This deletes the records and accounts above and then switches test data off on this site for good. It cannot be undone. '
                            : 'This deletes the records and accounts above. It cannot be undone; you can add fresh test data afterwards. ',
                      ),
                      const TextSpan(text: 'Type '),
                      TextSpan(
                        text: word,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const TextSpan(text: ' to confirm.'),
                    ],
                  ),
                  style: T.sm.copyWith(color: dfg),
                ),
                ZInput(controller: _confirm, onChanged: (_) => setState(() {})),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ZButton(
                      _mode == 'golive'
                          ? 'Clear and go live'
                          : 'Clear test data',
                      variant: BtnVariant.danger,
                      loading: _busy,
                      onPressed:
                          _busy || _confirm.text.trim().toUpperCase() != word
                          ? null
                          : () => _run(
                              {'action': _mode, 'confirm': _confirm.text},
                              _mode == 'golive'
                                  ? 'Cleared. The site is live.'
                                  : 'Test data cleared.',
                            ),
                    ),
                    ZButton(
                      'Cancel',
                      variant: BtnVariant.ghost,
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _mode = null;
                              _confirm.clear();
                            }),
                    ),
                  ],
                ),
              ], 12),
            ),
        ],
      ),
    );
  }
}

/// One test login: role and email; the divisions badge on the right, or under them when it does not fit
/// (`flex-wrap` with `basis-52` on the website).
class _LoginRow extends StatelessWidget {
  const _LoginRow(this.l);
  final Map l;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final divs = List.from(l['divisions'] ?? const []);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${l['role']}',
          style: T.base.copyWith(fontWeight: FontWeight.w500, color: c.fg),
        ),
        Text('${l['email']}', style: T.sm.copyWith(color: c.muted)),
      ],
    );
    if (divs.isEmpty) return SizedBox(width: double.infinity, child: info);
    final pill = StatusPill(
      divs.map((x) => _divShort[x] ?? '$x').join(', '),
      dot: false,
    );
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 208),
            child: info,
          ),
          pill,
        ],
      ),
    );
  }
}
