// Reports and closing the month (ReportsView.jsx on the website, approved 27 Dec 2026).
import 'package:material_ui/material_ui.dart';

import '../core/sound.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/paper_buttons.dart';
import '../ui/rows.dart';
import 'books.dart' show saveDownload;
import 'money_parts.dart';
import 'page.dart';
import 'router.dart';

/// /admin/finance/books: five reports for a period, then closing the month.
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key, this.query = const {}});
  final Map<String, String> query;
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  final _page = GlobalKey<DataPageState>();
  late Map<String, String> _q = {for (final k in ['p', 'from', 'to']) if (widget.query[k] != null) k: widget.query[k]!};

  void _go(Map<String, String> q) {
    setState(() => _q = q);
    _page.currentState?.reload();
  }

  Future<void> _close(Map x, Future<void> Function() reload) async {
    final done = await workDrawer<Object>(
      context,
      title: '${x['title']}',
      body: (ctx, _) => [
        if (x['problem'] != null)
          WarnCard('${x['problem']}')
        else
          Text('Every bank payment is matched and the books agree, so this month can be closed.', style: T.base.copyWith(color: C.of(ctx).fg)),
        const Hint('Once a month is closed, nothing can be added to it or changed in it. A mistake found later is corrected with a new entry in the month you find it.',
            icon: 'lock'),
      ],
      foot: (ctx, w) => x['ready'] == true
          ? [
              ZButton('${x['title']}', block: true, loading: w.busy, onPressed: () async {
                final r = await w.hold(() => send(ctx, '/api/admin/ledger', {'action': 'close', 'month': x['month']}));
                if (r != null && ctx.mounted) Navigator.of(ctx).pop(true);
              }),
            ]
          : x['match'] != null
              ? [ZButton('Match with the bank', block: true, onPressed: () => Navigator.of(ctx).pop('${x['match']}'))]
              : null,
    );
    if (!mounted) return;
    if (done is String) await openHref(context, done);
    if (done != null) await reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/finance/books',
        gap: 0,
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/finance/reports', _q) as Map),
        builder: (context, d, reload) {
          final c = C.of(context), from = '${d['from']}', to = '${d['to']}', period = '${d['period'] ?? ''}';
          final months = optsFrom(d['months']), x = d['close'] as Map?, closed = List<Map>.from(d['closed'] ?? const []);
          void pick(String a, String b) => _go({'p': 'pick', 'from': a, 'to': b});
          Widget report(Map r) {
            final view = r['view'] as String?;
            return Row(children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    Sound.play('tap');
                    view == null ? saveDownload(context, '${r['file']}') : openHref(context, view);
                  },
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 66),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 0, 12),
                      child: Row(children: [
                        IconCircle('${r['icon']}', size: 42),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${r['title']}',
                                style: T.base.copyWith(fontSize: 15, height: 1.3, fontWeight: FontWeight.w600, letterSpacing: -.15, color: c.fg)),
                            Text('${r['sub']}', style: T.sm.copyWith(fontSize: 13, height: 1.375, color: c.muted)),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
              if (r['paper'] is String)
                paperRound(context, href: '${r['paper']}', csv: '${r['file']}', title: '${r['title']}', label: 'Save or print ${'${r['title']}'.toLowerCase()}', filled: false)
              else
                RoundButton('download',
                    label: 'Download ${'${r['title']}'.toLowerCase()} as a spreadsheet', onTap: () => saveDownload(context, '${r['file']}')),
            ]);
          }

          return [
            const PageHeader(title: 'Reports'),
            Segmented(
              items: [for (final p in List<Map>.from(d['periods'] ?? const [])) ('${p['id']}', '${p['label']}')],
              current: period,
              onChanged: (v) => _go(v.isEmpty ? {} : {'p': v, if (v == 'pick') ...{'from': from, 'to': to}}),
            ),
            const SizedBox(height: 12),
            if (period == 'pick')
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SoftFields(
                  child: ZCard(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        child: Field(
                            label: 'From',
                            child: ZSelect(title: 'From', value: from, options: months, onChanged: (v) => pick(v, v.compareTo(to) > 0 ? v : to))),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Field(
                            label: 'To', child: ZSelect(title: 'To', value: to, options: months, onChanged: (v) => pick(v.compareTo(from) < 0 ? v : from, v))),
                      ),
                    ]),
                  ),
                ),
              ),
            Items(children: [for (final r in List<Map>.from(d['reports'] ?? const [])) report(r)]),
            if (x != null || closed.isNotEmpty) ...[
              const Head('Month end'),
              Items(children: [
                if (x != null)
                  Item(icon: 'lock', tone: 'warning', title: '${x['title']}', sub: '${x['sub']}', onTap: x['canClose'] == true ? () => _close(x, reload) : null),
                for (final m in closed)
                  Item(
                    icon: 'check',
                    tone: 'success',
                    title: '${m['title']}',
                    sub: '${m['sub']}',
                    status: 'Locked',
                    statusTone: 'success',
                    onTap: () => openHref(context, '${m['href']}'),
                  ),
              ]),
            ],
          ];
        },
      );
}
