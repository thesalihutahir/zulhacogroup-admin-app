import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../ui/doc.dart';
import '../ui/forms.dart';
import '../ui/doc_pdf.dart';
import '../ui/print_buttons.dart';
import '../ui/kit.dart';
import 'page.dart';
import 'router.dart';

/// /admin/finance: the overview first, then Profit and loss, Trial balance and Balance sheet as tabs.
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
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/finance', _q) as Map),
        builder: (context, d, _) {
          final tabs = List<Map>.from(d['tabs'] ?? const []);
          final view = '${d['view']}';
          return [
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Finance', style: T.title.copyWith(color: C.of(context).fg, height: 1.02)),
              if (tabs.length > 1) ...[
                const SizedBox(height: 16),
                Segmented(
                  items: [for (final t in tabs) ('${t['id']}', '${t['label']}')],
                  current: view,
                  onChanged: (id) => id == view ? null : _go({'view': id == 'overview' ? '' : id}, reset: true),
                ),
              ],
            ]),
            if (d['overview'] != null) _Overview(o: Map.from(d['overview']), go: _go),
            if (d['statement'] != null) _Statement(s: Map.from(d['statement']), go: _go),
          ];
        },
      );
}

class _Overview extends StatelessWidget {
  const _Overview({required this.o, required this.go});
  final Map o;
  final void Function(Map<String, String>, {bool reset}) go;

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final kpis = List<Map>.from(o['kpis'] ?? const []);
    final divisions = optsFrom(o['divisions']);
    final gap = const SizedBox(height: 16);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('${o['periodLabel']}', style: T.lg.copyWith(fontWeight: FontWeight.w500, color: c.fg)),
      Text('Figures come from the ledger; balances include bank, cash and Paystack.', style: T.base.copyWith(color: c.muted, height: 1.5)),
      gap,
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(999), boxShadow: c.shadowSm),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final p in optsFrom(o['presets']))
              Material(
                color: p.value == o['preset'] ? c.band : Colors.transparent,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => go({'p': p.value == 'month' ? '' : p.value}),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Text(p.label,
                        style: T.sm.copyWith(fontWeight: FontWeight.w500, color: p.value == o['preset'] ? c.onBand : c.muted)),
                  ),
                ),
              ),
          ]),
        ),
        ),
        if (divisions.length > 1) _PillSelect(value: '${o['division']}', options: divisions, onChanged: (v) => go({'d': v})),
      ]),
      gap,
      LayoutBuilder(builder: (context, box) {
        final w = (box.maxWidth - 12) / 2;
        return Wrap(spacing: 12, runSpacing: 12, children: [for (final k in kpis) SizedBox(width: w, child: _Kpi(k: k))]);
      }),
      gap,
      _Section(
        title: 'Month by month',
        child: List.from(o['months'] ?? const []).isEmpty
            ? Text('No ledger entries in this period.', style: T.sm.copyWith(color: c.muted))
            : ZTable(
                minWidth: 420,
                columns: const [('Month', false), ('Income', true), ('Expenses', true), ('Profit', true)],
                rows: [
                  for (final r in List<Map>.from(o['months']))
                    [
                      ZCell('${r['month']}'),
                      ZCell('${r['income']}'),
                      ZCell('${r['expenses']}'),
                      ZCell('${r['profit']}', strong: true, danger: r['negative'] == true),
                    ],
                ],
              ),
      ),
      gap,
      _spend(context, c, Map.from(o['spend'] ?? const {})),
      gap,
      _txns(context, c, List<Map>.from(o['txns'] ?? const [])),
      gap,
      _budgets(context, c),
    ]);
  }

  Widget _spend(BuildContext context, C c, Map s) {
    final parts = List<Map>.from(s['parts'] ?? const []);
    return _Section(
      title: 'Where the money went',
      titleGap: 4,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        s['total'] == null
            ? Text('No expenses in this period.', style: T.sm.copyWith(color: c.muted))
            : Text.rich(TextSpan(style: T.sm.copyWith(color: c.muted), children: [
                const TextSpan(text: 'Total spending '),
                TextSpan(text: '${s['total']}', style: TextStyle(fontWeight: FontWeight.w600, color: c.fg, fontFeatures: T.tabular)),
              ])),
        if (parts.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final (i, p) in parts.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: c.line))),
              child: Row(children: [
                Expanded(child: Text('${p['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.base.copyWith(color: c.fg))),
                const SizedBox(width: 12),
                Text('${p['share']}', style: T.sm.copyWith(color: c.muted, fontFeatures: T.tabular)),
                const SizedBox(width: 12),
                SizedBox(
                  width: 112,
                  child: Text('${p['amount']}',
                      textAlign: TextAlign.right,
                      style: T.base.copyWith(fontWeight: FontWeight.w500, color: c.fg, fontFeatures: T.tabular)),
                ),
              ]),
            ),
        ],
      ]),
    );
  }

  Widget _txns(BuildContext context, C c, List<Map> items) {
    final (okBg, okFg) = toneColorsOf(context, 'success');
    return _Section(
      title: 'Recent money in and out',
      link: ('Ledger', () => openHref(context, '/admin/finance/ledger')),
      child: items.isEmpty
          ? Text('Payments received and expenses paid will appear here.', style: T.sm.copyWith(color: c.muted))
          : Column(children: [
              for (final (i, t) in items.indexed)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: c.line))),
                  child: Row(children: [
                    Semantics(
                      label: t['in'] == true ? 'Money in' : 'Money out',
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(color: t['in'] == true ? okBg : c.panel, shape: BoxShape.circle),
                        alignment: Alignment.center,
                        child: ZIcon(t['in'] == true ? 'arrow-in' : 'arrow-out', size: 16, color: t['in'] == true ? okFg : c.fg),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${t['memo'] ?? 'Journal'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.sm.copyWith(fontWeight: FontWeight.w500, color: c.fg)),
                        Text('${t['sub']}', style: T.xs.copyWith(color: c.muted)),
                      ]),
                    ),
                    const SizedBox(width: 12),
                    Text('${t['amountText']}',
                        style: T.sm.copyWith(fontWeight: FontWeight.w600, fontFeatures: T.tabular, color: t['in'] == true ? okFg : c.fg)),
                  ]),
                ),
            ]),
    );
  }

  Widget _budgets(BuildContext context, C c) {
    final lines = List<Map>.from(o['budgets'] ?? const []);
    final canManage = o['canManageBudgets'] == true;
    return _Section(
      titleWidget: Text.rich(TextSpan(children: [
        TextSpan(text: 'Budget status ', style: _h2(c)),
        TextSpan(text: '${o['budgetMonth']}', style: T.sm.copyWith(color: c.muted)),
      ])),
      link: canManage ? ('Budgets', () => openHref(context, '/admin/finance/budgets')) : null,
      child: lines.isEmpty
          ? Text('No budget set for this month. ${canManage ? 'Set one to see spending against plan.' : ''}'.trim(),
              style: T.sm.copyWith(color: c.muted))
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, b) in lines.indexed) ...[
                if (i > 0) const SizedBox(height: 16),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(child: Text('${b['category']}', style: T.sm.copyWith(fontWeight: FontWeight.w500, color: c.fg))),
                  const SizedBox(width: 12),
                  Text.rich(TextSpan(style: T.sm.copyWith(color: c.muted, fontFeatures: T.tabular), children: [
                    TextSpan(text: '${b['spentText']}', style: TextStyle(color: c.fg)),
                    TextSpan(text: ' of ${b['budgetText']}'),
                  ])),
                ]),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: Container(
                    height: 8,
                    color: c.panel,
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: (((b['pct'] as num?) ?? 0) / 100).clamp(0, 1).toDouble(),
                      child: Container(
                        decoration: BoxDecoration(
                          color: switch ('${b['tone']}') { 'danger' => c.dangerSolid, 'warning' => c.warningSolid, _ => c.primary },
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                  ),
                ),
                if (b['note'] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Builder(builder: (context) {
                      final fg = toneColorsOf(context, b['tone'] == 'danger' ? 'danger' : 'warning').$2;
                      return Row(children: [
                        ZIcon('alert', size: 13, color: fg),
                        const SizedBox(width: 4),
                        Text('${b['note']}', style: T.xs.copyWith(fontWeight: FontWeight.w500, color: fg)),
                      ]);
                    }),
                  ),
              ],
            ]),
    );
  }
}

/// `h2` inside a card: 16px semibold, tight tracking.
TextStyle _h2(C c) => T.lg.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.48, height: 1.1, color: c.fg);

/// A card section with an h2 title, an optional "Link ▸" on the right, then its content.
class _Section extends StatelessWidget {
  const _Section({this.title, this.titleWidget, this.link, this.titleGap = 12, required this.child});
  final String? title;
  final Widget? titleWidget;
  final (String, VoidCallback)? link;
  final double titleGap;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return ZCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: titleWidget ?? Text(title ?? '', style: _h2(c))),
          if (link != null)
            InkWell(
              onTap: link!.$2,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(link!.$1, style: T.sm.copyWith(fontWeight: FontWeight.w500, color: c.link)),
                const SizedBox(width: 4),
                ZIcon('right', size: 14, color: c.link),
              ]),
            ),
        ]),
        SizedBox(height: titleGap),
        child,
      ]),
    );
  }
}

/// A figure card: icon and label, the amount, then the change against the period before.
class _Kpi extends StatelessWidget {
  const _Kpi({required this.k});
  final Map k;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final danger = toneColorsOf(context, 'danger').$2;
    final tone = '${k['changeTone']}';
    final chgColor = tone == 'success' ? toneColorsOf(context, 'success').$2 : (tone == 'danger' ? danger : c.muted);
    return ZCard(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(color: c.panel, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: ZIcon('${k['icon']}', size: 16, color: c.fg),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text('${k['label']}', style: T.sm.copyWith(fontWeight: FontWeight.w500, color: c.muted))),
        ]),
        const SizedBox(height: 12),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text('${k['value']}',
              style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 21.6,
                  height: 1,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.54,
                  fontFeatures: T.tabular,
                  color: k['negative'] == true ? danger : c.fg)),
        ),
        const SizedBox(height: 12),
        if (k['change'] == null)
          Text('${k['hint']}', style: T.xs.copyWith(color: c.muted))
        else
          Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              ZIcon('${k['changeIcon']}', size: 14, color: chgColor),
              const SizedBox(width: 2),
              Text('${k['change']}', style: T.xs.copyWith(fontWeight: FontWeight.w600, color: tone.isEmpty ? c.muted : chgColor)),
            ]),
            Text('${k['hint']}', style: T.xs.copyWith(color: c.muted)),
          ]),
      ]),
    );
  }
}

/// A rounded select pill (`input !rounded-full !min-h-[40px] text-sm font-medium`).
class _PillSelect extends StatelessWidget {
  const _PillSelect({required this.value, required this.options, required this.onChanged});
  final String value;
  final List<Opt> options;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final sel = options.where((o) => o.value == value).firstOrNull ?? options.first;
    return Material(
      color: c.card,
      shape: StadiumBorder(side: BorderSide(color: c.line)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () async {
          final v = await pickOption(context, title: 'Division', options: options, value: value);
          if (v != null) onChanged(v);
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.only(left: 16, right: 12),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(sel.label, style: T.sm.copyWith(fontWeight: FontWeight.w500, color: c.fg)),
              const SizedBox(width: 8),
              ZIcon('down', size: 16, color: c.muted),
            ]),
          ),
        ),
      ),
    );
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
