import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../main.dart';
import '../ui/doc.dart';
import '../ui/forms.dart';
import '../ui/doc_pdf.dart';
import '../ui/print_buttons.dart';
import '../ui/rows.dart';
import '../ui/kit.dart';
import 'page.dart';
import 'router.dart';

/// /admin/finance: income and expenses. With ?view= it is one of the printable statements opened from Reports.
/// Data: GET /api/app/finance (the same loader as the website page).
class FinancePage extends StatefulWidget {
  const FinancePage({super.key, this.query = const {}});
  final Map<String, String> query;
  @override
  State<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends State<FinancePage> {
  final _page = GlobalKey<DataPageState>();
  late Map<String, String> _q = Map.of(widget.query);

  @override
  void didUpdateWidget(FinancePage old) {
    super.didUpdateWidget(old);
    if (old.query.toString() != widget.query.toString()) _q = Map.of(widget.query);
  }

  void _go(Map<String, String> patch, {bool reset = false}) {
    setState(() => _q = {if (!reset) ..._q, ...patch}..removeWhere((_, v) => v.isEmpty));
    _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/finance',
        gap: _q['view'] == null ? 0 : 12,
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/finance', _q) as Map),
        builder: (context, d, reload) {
          if (d['statement'] != null) {
            final s = Map.from(d['statement'] as Map);
            return [PageHeader(title: '${(s['sheet'] as Map?)?['title'] ?? 'Statement'}'), _Statement(s: s, go: _go)];
          }
          return _income(context, d, reload);
        },
      );

  /// What came in, what went out and what is left, for this month, last month or the year.
  List<Widget> _income(BuildContext context, Map d, Future<void> Function() reload) {
    final c = C.of(context), groups = List<Map>.from(d['groups'] ?? const []);
    Future<void> go(String href) async {
      await openHref(context, href);
      await reload();
    }

    return [
      PageHeader(title: 'Income and expenses', actions: [
        if (d['canAdd'] == true) ZButton('Add expense', icon: 'plus', onPressed: () => go('/admin/finance/expenses/new')),
      ]),
      Segmented(
        items: [for (final p in List<Map>.from(d['periods'] ?? const [])) ('${p['id']}', '${p['label']}')],
        current: '${d['period'] ?? ''}',
        onChanged: (v) => _go({'p': v}),
      ),
      const SizedBox(height: 12),
      HeroCard(
        label: '${d['title']}',
        amount: d['left'] as num?,
        child: Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Wrap(spacing: 32, runSpacing: 12, children: [
            for (final (k, v) in [('Came in', d['came']), ('Went out', d['went'])])
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(k, style: T.sm.copyWith(fontSize: 13, color: c.onHeroSoft)),
                Text(naira(v as num?),
                    style: T.section.copyWith(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -.6, color: c.onHero, fontFeatures: T.tabular)),
              ]),
          ]),
        ),
      ),
      Head('What we spent on', link: d['canAdd'] == true ? 'See all' : null, onLink: () => go('/admin/finance/expenses')),
      if (groups.isEmpty)
        const EmptyState(icon: 'receipt', title: 'Nothing spent yet', body: 'Every expense, transfer and pay run shows here by itself.')
      else
        Items(children: [for (final g in groups) Item(icon: '${g['icon']}', title: '${g['name']}', value: naira(g['amount'] as num?))]),
      if (d['canStatements'] == true) ...[
        const SizedBox(height: 16),
        const Hint('Came in is what customers have paid. Reports, Profit and loss also counts work billed but not paid yet.'),
      ],
    ];
  }
}

/// A table cell: text, bold, red when negative.
class ZCell {
  const ZCell(this.text, {this.strong = false, this.danger = false});
  final String text;
  final bool strong, danger;
}

/// `.table` (globals.css): rounded outline, filled header, striped rows; scrolls sideways when wider than the card.
class ZTable extends StatelessWidget {
  const ZTable({super.key, required this.columns, required this.rows, this.minWidth = 0});
  final List<(String, bool)> columns; // label, right-aligned
  final List<List<ZCell>> rows;
  final double minWidth;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final danger = toneColorsOf(context, 'danger').$2;
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth < minWidth ? minWidth : box.maxWidth;
      final table = Container(
        width: w,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: c.card, border: Border.all(color: c.line), borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            color: c.band,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(children: [
              for (final (i, (label, right)) in columns.indexed)
                Expanded(
                  flex: i == 0 ? 2 : 1,
                  child: Text(label.toUpperCase(),
                      textAlign: right ? TextAlign.right : TextAlign.left,
                      style: T.xs.copyWith(fontWeight: FontWeight.w600, letterSpacing: .3, color: c.onBand)),
                ),
            ]),
          ),
          for (final (n, r) in rows.indexed)
            Container(
              decoration: BoxDecoration(color: n.isOdd ? c.tint : null, border: Border(top: BorderSide(color: c.line.withValues(alpha: .7)))),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final (i, cell) in r.indexed)
                  Expanded(
                    flex: i == 0 ? 2 : 1,
                    child: Text(cell.text,
                        textAlign: columns[i].$2 ? TextAlign.right : TextAlign.left,
                        style: T.sm.copyWith(
                            fontWeight: cell.strong ? FontWeight.w500 : FontWeight.w400,
                            fontFeatures: T.tabular,
                            color: cell.danger ? danger : c.fg)),
                  ),
              ]),
            ),
        ]),
      );
      if (w <= box.maxWidth) return table;
      return SingleChildScrollView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, child: table);
    });
  }
}

class _Statement extends StatelessWidget {
  const _Statement({required this.s, required this.go});
  final Map s;
  final void Function(Map<String, String>, {bool reset}) go;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final months = optsFrom(s['months']);
    final blocks = List<Map>.from(s['blocks'] ?? const []);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Live from the ledger. Divisions and the Group update the moment something is posted.',
          style: T.base.copyWith(color: c.muted, height: 1.5)),
      const SizedBox(height: 20),
      ZSelect(value: '${s['division']}', title: 'Division', options: optsFrom(s['divisions']), onChanged: (v) => go({'division': v})),
      const SizedBox(height: 12),
      ZSelect(value: '${s['from']}', title: 'From month', options: months, onChanged: (v) => go({'from': v})),
      const SizedBox(height: 12),
      ZSelect(value: '${s['to']}', title: 'To month', options: months, onChanged: (v) => go({'to': v})),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerLeft,
        child: PrintButtons(
          fileName: '${Map.from(s['sheet'] ?? const {})['fileName'] ?? 'Statement.pdf'}',
          build: () => buildDocPdf(Map.from(s['sheet'] ?? const {}), statementParts(blocks)),
        ),
      ),
      const SizedBox(height: 20),
      DocSheet(sheet: Map.from(s['sheet'] ?? const {}), children: [
        for (final b in blocks)
          switch ('${b['kind']}') {
            'totals' => DocTotals(totals: [
                for (final t in List<List>.from(b['totals'] ?? const [])) ('${t[0]}', '${t[1]}', t[2] == true),
              ]),
            'badge' => Align(alignment: Alignment.centerLeft, child: StatusPill('${b['label']}', tone: '${b['tone']}')),
            _ => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (b['heading'] != null) DocHeading('${b['heading']}'),
                DocTable(
                  columns: [for (final x in List.from(b['columns'] ?? const [])) '$x'],
                  rows: [
                    for (final r in List<List>.from(b['rows'] ?? const [])) [for (final x in r) '$x'],
                  ],
                  totalRows: {for (final i in List.from(b['totalRows'] ?? const [])) (i as num).toInt()},
                ),
              ]),
          },
      ]),
    ]);
  }
}
