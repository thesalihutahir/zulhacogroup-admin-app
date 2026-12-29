import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'finance.dart' show ZCell, ZTable;
import 'page.dart';

/// Number typed in a money box ("12,500" → 12500).
num _num(String v) => num.tryParse(v.replaceAll(',', '').trim()) ?? 0;

/// `rounded-2xl p-4` (or `rounded-xl p-3 text-sm`) note in a tone's colours.
Widget toneNote(BuildContext context, String text, {String tone = 'warning', bool small = false}) {
  final (bg, fg) = toneColorsOf(context, tone);
  return Container(
    padding: EdgeInsets.all(small ? 12 : 16),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(small ? 12 : 16)),
    child: Text(text, style: (small ? T.sm : T.base.copyWith(height: 1.5)).copyWith(color: fg)),
  );
}

Widget _gap(List<Widget> l, [double h = 16]) =>
    Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (i, w) in l.indexed) ...[if (i > 0) SizedBox(height: h), w]]);

Future<Map<String, dynamic>> _load(BuildContext ctx, String section, [Map<String, String>? q]) async =>
    Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/finance/$section', q) as Map);

// ───────────────────────────── Ledger ─────────────────────────────

/// /admin/finance/ledger (LedgerView.jsx): closing months, manual journals, every journal with its lines and a reverse.
class LedgerPage extends StatefulWidget {
  const LedgerPage({super.key});
  @override
  State<LedgerPage> createState() => _LedgerPageState();
}

class _LedgerPageState extends State<LedgerPage> {
  final _page = GlobalKey<DataPageState>();
  String? _lock;

  Future<void> _view(Map j, Map d) async {
    final c = C.of(context);
    final names = {for (final a in List<Map>.from(d['accounts'] ?? const [])) '${a['value']}': '${a['label']}'};
    final canReverse = d['canPost'] == true && j['reversed'] != true && !'${j['id']}'.startsWith('reverse-');
    String m(dynamic v) => (v ?? 0) == 0 ? '' : naira((v as num) / 100);
    await showZDrawer<void>(context,
        title: '${j['memo'] ?? ''}',
        body: (ctx) => _gap([
              Text('${webDate(j['date'] as int?)} · ${j['by'] ?? ''}', style: T.sm.copyWith(color: c.muted)),
              ZTable(
                columns: const [('Account', false), ('Division', false), ('Debit', true), ('Credit', true)],
                rows: [
                  for (final l in List<Map>.from(j['lines'] ?? const []))
                    [ZCell(names['${l['account']}'] ?? '${l['account']}'), ZCell('${l['division'] ?? ''}'), ZCell(m(l['debit'])), ZCell(m(l['credit']))],
                ],
              ),
            ], 12),
        footer: canReverse
            ? (ctx) => [
                  ZButton('Reverse journal', size: 'sm', variant: BtnVariant.danger, onPressed: () async {
                    final reason = await promptSheet(ctx, title: 'Reverse this journal?', label: 'Reason', confirmLabel: 'Reverse');
                    if (reason == null || !ctx.mounted) return;
                    if (await act(ctx, () => ApiScope.read(ctx).post('/api/admin/ledger', {'action': 'reverse', 'id': j['id'], 'reason': reason}),
                            done: 'Journal reversed.') &&
                        ctx.mounted) {
                      Navigator.of(ctx).pop();
                      _page.currentState?.reload();
                    }
                  }),
                ]
            : null);
  }

  Future<void> _manual(Map d) async {
    final accounts = [for (final a in List<Map>.from(d['accounts'] ?? const []).where((a) => a['retired'] != true)) (value: '${a['value']}', label: '${a['label']}')];
    final divs = <Opt>[(value: '', label: 'No division'), for (final x in List<Map>.from(d['divisions'] ?? const [])) (value: '${x['slug']}', label: '${x['name']}')];
    final now = DateTime.now();
    var date = '${now.year}-${'${now.month}'.padLeft(2, '0')}-${'${now.day}'.padLeft(2, '0')}';
    final memo = TextEditingController();
    final made = <TextEditingController>[memo];
    TextEditingController ctl() => (made..add(TextEditingController())).last;
    final lines = [
      for (final a in ['1000', '4900']) {'account': a, 'division': '', 'debit': ctl(), 'credit': ctl()},
    ];
    int tot(String k) => lines.fold(0, (s, l) => s + (_num((l[k] as TextEditingController).text) * 100).round());
    bool balanced() => tot('debit') == tot('credit') && tot('debit') > 0;
    final ok = await actionDrawer(context,
        title: 'Manual journal',
        submit: 'Post journal',
        ready: () => balanced() && memo.text.length >= 3,
        lead: (ctx) {
          final good = balanced();
          return Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(good ? 'Balanced' : 'Debits ${naira(tot('debit') / 100)} · Credits ${naira(tot('credit') / 100)}',
                style: T.sm.copyWith(color: toneColorsOf(ctx, good ? 'success' : 'danger').$2)),
          );
        },
        body: (ctx, set) => _gap([
              toneNote(ctx, 'Manual journals change your books. Use them for adjustments your accountant has agreed, and write a clear description.',
                  small: true),
              Field(label: 'Date', child: ZDatePicker(value: date, title: 'Date', onChanged: (v) => set(() => date = v))),
              Field(label: 'Description', required: true, child: ZInput(controller: memo, onChanged: (_) => set(() {}))),
              _gap([
                for (final (i, l) in lines.indexed)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: C.of(ctx).panel.withValues(alpha: .5), borderRadius: BorderRadius.circular(16)),
                    child: _gap([
                      ZSelect(value: '${l['account']}', title: 'Account', options: accounts, onChanged: (v) => set(() => l['account'] = v)),
                      ZSelect(value: '${l['division']}', title: 'Division', options: divs, onChanged: (v) => set(() => l['division'] = v)),
                      ZInput(
                          controller: l['debit'] as TextEditingController,
                          hint: 'Debit ₦',
                          keyboard: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (v) => set(() {
                                if (v.isNotEmpty) (l['credit'] as TextEditingController).clear();
                              })),
                      ZInput(
                          controller: l['credit'] as TextEditingController,
                          hint: 'Credit ₦',
                          keyboard: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (v) => set(() {
                                if (v.isNotEmpty) (l['debit'] as TextEditingController).clear();
                              })),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: ZButton('', size: 'sm', variant: BtnVariant.ghost, icon: 'trash', onPressed: lines.length <= 2 ? null : () => set(() => lines.removeAt(i))),
                      ),
                    ], 8),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ZButton('Add a line',
                      size: 'sm',
                      variant: BtnVariant.soft,
                      icon: 'plus',
                      onPressed: () => set(() => lines.add({'account': '1000', 'division': '', 'debit': ctl(), 'credit': ctl()}))),
                ),
              ], 12),
            ]),
        run: (ctx) => act(
            ctx,
            () => ApiScope.read(ctx).post('/api/admin/ledger', {
                  'action': 'manual',
                  'date': date,
                  'memo': memo.text,
                  'lines': [
                    for (final l in lines)
                      if (_num((l['debit'] as TextEditingController).text) != 0 || _num((l['credit'] as TextEditingController).text) != 0)
                        {
                          'account': l['account'],
                          'debit': _num((l['debit'] as TextEditingController).text),
                          'credit': _num((l['credit'] as TextEditingController).text),
                          'division': '${l['division']}'.isEmpty ? null : l['division'],
                        },
                  ],
                }),
            done: 'Journal posted.'));
    disposeLater(made);
    if (ok) _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/finance/ledger',
        load: (ctx) => _load(ctx, 'ledger'),
        builder: (context, d, reload) {
          final journals = List<Map>.from(d['journals'] ?? const []);
          final locked = '${d['lockedThrough'] ?? ''}';
          final lock = _lock ?? locked;
          return [
            const PageTitle('Full ledger', sub: 'Both sides of every payment, bill and expense, written here by itself.'),
            if (d['canClose'] == true)
              ZCard(
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(
                    child: Field(
                      label: 'Books are closed through',
                      hint: 'Nothing can be posted into closed months.',
                      child: ZSelect(
                        value: lock,
                        title: 'Closed through',
                        options: [(value: '', label: 'Nothing closed'), ...optsFrom(d['months'])],
                        onChanged: (v) => setState(() => _lock = v),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Padding(
                    padding: EdgeInsets.zero,
                    child: ZButton('Save',
                        size: 'sm',
                        variant: BtnVariant.soft,
                        onPressed: lock == locked
                            ? null
                            : () async {
                                if (await act(context, () => ApiScope.read(context).post('/api/admin/ledger', {'action': 'lock', 'month': lock}),
                                    done: 'Period updated.')) {
                                  _lock = null;
                                  await reload();
                                }
                              }),
                  ),
                ]),
              ),
            if (d['canPost'] == true)
              Align(alignment: Alignment.centerRight, child: ZButton('Manual journal', icon: 'plus', size: 'sm', onPressed: () => _manual(d))),
            DataCards<Map>(
              rows: journals,
              empty: const EmptyState(icon: 'book', title: 'No journals yet', body: 'Invoices, payments, expenses and donations post here automatically.'),
              columns: [
                (label: 'Date', cell: (j) => Text(webDate(j['date'] as int?).split(',').first)),
                (label: 'Description', cell: (j) => LinkText('${j['memo'] ?? ''}', align: TextAlign.left, onTap: () => _view(j, d))),
                (label: 'Source', cell: (j) => Text('${(j['source'] as Map?)?['type'] ?? ''}')),
                (label: 'Amount', cell: (j) => Text(naira(((j['total'] as num?) ?? 0) / 100))),
                (
                  label: '',
                  cell: (j) => j['reversed'] == true
                      ? const StatusPill('Reversed', tone: 'neutral', dot: false)
                      : '${j['id']}'.startsWith('reverse-')
                          ? const StatusPill('Reversal', tone: 'info', dot: false)
                          : const SizedBox.shrink(),
                ),
              ],
            ),
          ];
        },
      );
}
