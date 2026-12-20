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

// ───────────────────────────── Online payments ─────────────────────────────

const _payTone = {
  'success': 'success', 'pending': 'info', 'failed': 'danger', 'abandoned': 'neutral', 'amount_mismatch': 'danger',
  'needs_review': 'warning', 'resolved': 'neutral', 'processed': 'success', 'reversed': 'danger',
};
const _payLabel = {
  'success': 'Paid', 'pending': 'Waiting', 'failed': 'Failed', 'abandoned': 'Abandoned', 'amount_mismatch': 'Wrong amount',
  'needs_review': 'Needs a person', 'resolved': 'Resolved', 'processed': 'Refunded', 'reversed': 'Reversed',
};
Widget _payTag(dynamic s) => StatusPill('${_payLabel[s] ?? s}', tone: _payTone[s] ?? 'neutral');

/// /admin/finance/payments (PaymentsDesk.jsx): Paystack attempts, ones that need a person, refunds, disputes, settlements.
class PaymentsPage extends StatefulWidget {
  const PaymentsPage({super.key});
  @override
  State<PaymentsPage> createState() => _PaymentsPageState();
}

class _PaymentsPageState extends State<PaymentsPage> {
  String? _tab;
  final _page = GlobalKey<DataPageState>();

  Future<void> _post(Map<String, dynamic> body, {String? done}) async {
    if (await act(context, () => ApiScope.read(context).post('/api/admin/payments', body), done: done)) {
      _page.currentState?.reload();
    }
  }

  Future<void> _refund(Map p) async {
    final value = TextEditingController(), reason = TextEditingController();
    final ok = await actionDrawer(context,
        title: 'Refund a payment',
        submit: 'Request refund',
        body: (ctx, set) => _gap([
              Text('Order ${p['ref']}: ${naira(p['amount'] as num?)} paid online. The refund goes back to the customer\'s card or '
                  'account through Paystack. A credit note is created when it completes.',
                  style: T.sm.copyWith(color: C.of(ctx).muted)),
              Field(
                  label: 'Amount (leave empty for the full amount)',
                  child: ZInput(controller: value, keyboard: const TextInputType.numberWithOptions(decimal: true))),
              Field(label: 'Reason', required: true, child: ZInput(controller: reason, lines: 3)),
            ]),
        run: (ctx) => act(
            ctx,
            () => ApiScope.read(ctx).post('/api/admin/payments', {
                  'action': 'refund',
                  'paymentId': p['id'],
                  'amount': value.text.trim().isEmpty ? null : _num(value.text),
                  'reason': reason.text,
                })));
    disposeLater([value, reason]);
    if (ok) _page.currentState?.reload();
  }

  Future<void> _resolve(Map a) async {
    final note = TextEditingController();
    final ok = await actionDrawer(context,
        title: 'Resolve payment',
        submit: 'Save decision',
        body: (ctx, set) => _gap([
              Text('${naira(a['amount'] as num?)} for ${a['number']}. ${a['error'] ?? ''}', style: T.sm.copyWith(color: C.of(ctx).muted)),
              Text('Usually: record the payment on the order (or as a deposit), or refund it. Then write what you did here.',
                  style: T.sm.copyWith(color: C.of(ctx).muted)),
              Field(label: 'What was done', required: true, child: ZInput(controller: note, lines: 3)),
            ]),
        run: (ctx) => act(ctx,
            () => ApiScope.read(ctx).post('/api/admin/payments', {'action': 'resolve', 'reference': a['reference'], 'note': note.text})));
    disposeLater([note]);
    if (ok) _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/finance/payments',
        load: (ctx) => _load(ctx, 'payments'),
        builder: (context, d, _) {
          final c = C.of(context);
          const title = PageTitle('Online payments',
              sub: 'Every Paystack payment attempt, refunds, disputes and bank settlements. Money settles straight to the company '
                  'bank account.');
          if (d['paystackOn'] != true) {
            return [title, toneNote(context, 'Paystack is not configured yet. Add the keys in the hosting settings (see the README).')];
          }
          final attempts = List<Map>.from(d['attempts'] ?? const []);
          final refunds = List<Map>.from(d['refunds'] ?? const []);
          final disputes = List<Map>.from(d['disputes'] ?? const []);
          final settlements = d['settlements'] == null ? null : List<Map>.from(d['settlements']);
          final refundable = List<Map>.from(d['refundable'] ?? const []);
          final canResolve = d['canResolve'] == true;
          final review = attempts.where((a) => a['status'] == 'needs_review' || a['status'] == 'amount_mismatch').toList();
          final tab = _tab ?? (review.isNotEmpty ? 'review' : 'attempts');
          Widget? action(Map a) => a['status'] == 'pending'
              ? ZButton('Check now', size: 'sm', variant: BtnVariant.soft, onPressed: () => _post({'action': 'check', 'reference': a['reference']}))
              : a['status'] == 'needs_review' && canResolve
                  ? ZButton('Resolve', size: 'sm', variant: BtnVariant.soft, onPressed: () => _resolve(a))
                  : null;
          final cols = <Col<Map>>[
            (label: 'When', cell: (a) => Text('${a['when'] ?? ''}')),
            (label: 'For', cell: (a) => Text('${a['number'] ?? a['reference'] ?? ''}')),
            (label: 'Method', cell: (a) => Text('${a['method'] ?? ''}')),
            (label: 'Amount', cell: (a) => Text(naira(a['amount'] as num?))),
            (label: 'Fee', cell: (a) => Text((a['fees'] ?? 0) == 0 ? '' : naira(a['fees'] as num?), style: TextStyle(color: c.muted))),
            (label: 'Status', cell: (a) => _payTag(a['status'])),
            (label: '', cell: (a) => action(a) ?? const SizedBox.shrink()),
          ];
          return [
            title,
            Align(
              alignment: Alignment.centerLeft,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Segmented(
                  items: [
                    ('attempts', 'Payments'),
                    if (review.isNotEmpty) ('review', 'Needs a person (${review.length})'),
                    if (refundable.isNotEmpty) ('refunds', 'Refunds'),
                    ('disputes', 'Disputes${disputes.isNotEmpty ? ' (${disputes.length})' : ''}'),
                    if (settlements != null) ('settlements', 'Settlements'),
                  ],
                  current: tab,
                  onChanged: (v) => setState(() => _tab = v),
                ),
              ),
            ),
            if (tab == 'attempts')
              DataCards<Map>(
                columns: cols,
                rows: attempts,
                empty: const EmptyState(icon: 'card', title: 'No online payments yet', body: 'Payments customers make on the website appear here.'),
              ),
            if (tab == 'review') ...[
              Text(
                  'The money reached Paystack but could not be applied automatically (for example, the invoice was paid another way '
                  'first, or the amount differed). Decide what happens, then record your decision.',
                  style: T.sm.copyWith(color: c.muted)),
              DataCards<Map>(columns: [...cols.take(4), (label: 'Why', cell: (a) => Text('${a['error'] ?? ''}')), cols[6]], rows: review),
            ],
            if (tab == 'refunds') ...[
              DataCards<Map>(columns: [
                (label: 'Paid', cell: (p) => Text('${p['when'] ?? ''}')),
                (label: 'Order', cell: (p) => Text('${p['ref'] ?? ''}')),
                (label: 'Amount', cell: (p) => Text(naira(p['amount'] as num?))),
                (label: '', cell: (p) => ZButton('Refund', size: 'sm', variant: BtnVariant.soft, onPressed: () => _refund(p))),
              ], rows: refundable),
              if (refunds.isNotEmpty) ...[
                Text('Refund history', style: T.h.copyWith(color: c.ink)),
                DataCards<Map>(columns: [
                  (label: 'When', cell: (r) => Text('${r['when'] ?? ''}')),
                  (label: 'Payment', cell: (r) => Text('${r['reference'] ?? ''}')),
                  (label: 'Amount', cell: (r) => Text(naira(r['amount'] as num?))),
                  (label: 'Reason', cell: (r) => Text('${r['reason'] ?? ''}')),
                  (label: 'Credit note', cell: (r) => Text('${r['creditNote'] ?? ''}')),
                  (label: 'Status', cell: (r) => _payTag(r['status'])),
                ], rows: refunds),
              ],
            ],
            if (tab == 'disputes')
              disputes.isEmpty
                  ? const EmptyState(
                      icon: 'shield',
                      title: 'No disputes',
                      body: 'If a customer disputes a card payment, it appears here and the people who handle refunds are alerted. '
                          'Respond in the Paystack dashboard before the deadline.')
                  : DataCards<Map>(columns: [
                      (label: 'Payment', cell: (x) => Text('${x['reference'] ?? ''}')),
                      (label: 'Amount', cell: (x) => Text(x['amount'] == null ? '' : naira(x['amount'] as num?))),
                      (label: 'Status', cell: (x) => Text('${x['status'] ?? ''}')),
                      (label: 'Respond by', cell: (x) => Text('${x['dueAt'] ?? ''}')),
                    ], rows: disputes),
            if (tab == 'settlements') ...[
              Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(
                    'Paystack pays your balance into the bank, minus its fees. Check each one against the bank statement, then '
                    'confirm it to move the money from Paystack clearing to Bank in the books.',
                    style: T.sm.copyWith(color: c.muted)),
                ZButton('Fetch from Paystack', size: 'sm', onPressed: () => _post({'action': 'settlements'})),
              ]),
              DataCards<Map>(
                columns: [
                  (label: 'Date', cell: (s) => Text('${s['date'] ?? ''}')),
                  (label: 'Payments', cell: (s) => Text(naira(s['gross'] as num?))),
                  (label: 'Fees', cell: (s) => Text(naira(s['fees'] as num?))),
                  (label: 'Paid to bank', cell: (s) => Text(naira(s['amount'] as num?), style: const TextStyle(fontWeight: FontWeight.w600))),
                  (label: 'Status', cell: (s) => _payTag(s['status'])),
                  (
                    label: '',
                    cell: (s) => s['confirmed'] == true
                        ? const StatusPill('In the books', tone: 'success', dot: false)
                        : s['status'] == 'success'
                            ? ZButton('Confirm', size: 'sm', onPressed: () => _post({'action': 'confirmSettlement', 'id': s['id']}))
                            : const SizedBox.shrink(),
                  ),
                ],
                rows: settlements ?? const [],
                empty: const EmptyState(icon: 'bank', title: 'No settlements fetched yet', body: 'Use “Fetch from Paystack”.'),
              ),
            ],
          ];
        },
      );
}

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
            const PageTitle('Ledger', sub: 'Every invoice, payment, expense and donation is posted here automatically, with a balanced double entry.'),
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

// ───────────────────────────── Expenses ─────────────────────────────

const _expTone = {'pending': 'warning', 'approved': 'info', 'rejected': 'danger', 'paid': 'success'};

/// /admin/finance/expenses (ExpensesView.jsx): request, approve or reject, and record payment of spending.
class ExpensesPage extends StatefulWidget {
  const ExpensesPage({super.key});
  @override
  State<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends State<ExpensesPage> {
  final _page = GlobalKey<DataPageState>();
  String? _tab;
  String _q = '';

  Future<void> _post(Map<String, dynamic> body, String done) async {
    if (await act(context, () => ApiScope.read(context).post('/api/admin/expenses', body), done: done)) _page.currentState?.reload();
  }

  Future<void> _decide(Map r, String action) async {
    var note = '';
    if (action == 'reject') {
      final x = await promptSheet(context, title: 'Reject this expense?', label: 'Reason (shown to the requester)', confirmLabel: 'Reject', multiline: true);
      if (x == null) return;
      note = x;
    }
    if (!mounted) return;
    await _post({'action': action, 'id': r['id'], 'note': note}, action == 'approve' ? 'Expense approved.' : 'Expense rejected.');
  }

  Future<void> _pay(Map r) async {
    var method = 'transfer';
    final ref = TextEditingController();
    final ok = await actionDrawer(context,
        sheet: true,
        title: 'Record payment',
        submit: 'Mark paid',
        body: (ctx, set) => _gap([
              Text('${naira(r['amount'] as num?)} for ${r['description']}', style: T.base.copyWith(color: C.of(ctx).fg)),
              Field(
                label: 'Method',
                child: ZSelect(
                  value: method,
                  title: 'Method',
                  options: const [
                    (value: 'transfer', label: 'Bank transfer'),
                    (value: 'cash', label: 'Cash'),
                    (value: 'petty', label: 'Petty cash'),
                    (value: 'other', label: 'Other'),
                  ],
                  onChanged: (v) => set(() => method = v),
                ),
              ),
              Field(label: 'Reference (optional)', child: ZInput(controller: ref)),
            ]),
        run: (ctx) => act(ctx,
            () => ApiScope.read(ctx).post('/api/admin/expenses', {'action': 'paid', 'id': r['id'], 'method': method, 'reference': ref.text}),
            done: 'Marked as paid.'));
    disposeLater([ref]);
    if (ok) _page.currentState?.reload();
  }

  Future<void> _new(Map d) async {
    final divs = [for (final x in List<Map>.from(d['divisions'] ?? const [])) (value: '${x['slug']}', label: '${x['name']}')];
    final cats = [for (final x in List.from(d['categories'] ?? const [])) (value: '$x', label: '$x')];
    final funds = [for (final x in List.from(d['funds'] ?? const [])) (value: '$x', label: '$x')];
    var division = divs.isNotEmpty ? divs.first.value : 'group', category = cats.isNotEmpty ? cats.first.value : '', neededBy = '', fund = 'General';
    final desc = TextEditingController(), amount = TextEditingController(), vendor = TextEditingController();
    final ok = await actionDrawer(context,
        title: 'Request an expense',
        submit: 'Submit',
        ready: () => desc.text.isNotEmpty && _num(amount.text) > 0,
        body: (ctx, set) => _gap([
              Field(label: 'Division', child: ZSelect(value: division, title: 'Division', options: divs, onChanged: (v) => set(() => division = v))),
              Field(label: 'Category', child: ZSelect(value: category, title: 'Category', options: cats, onChanged: (v) => set(() => category = v))),
              Field(label: 'What is it for?', required: true, child: ZInput(controller: desc, onChanged: (_) => set(() {}))),
              Field(
                  label: 'Amount (₦)',
                  required: true,
                  child: ZInput(controller: amount, keyboard: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => set(() {}))),
              Field(label: 'Needed by', child: ZDatePicker(value: neededBy, title: 'Needed by', onChanged: (v) => set(() => neededBy = v))),
              if (division == 'aid')
                Field(label: 'Charge to fund', child: ZSelect(value: fund, title: 'Fund', options: funds, onChanged: (v) => set(() => fund = v))),
              Field(label: 'Vendor or supplier', child: ZInput(controller: vendor)),
            ]),
        run: (ctx) => act(
            ctx,
            () => ApiScope.read(ctx).post('/api/admin/expenses', {
                  'action': 'submit',
                  'expense': {
                    'division': division,
                    'category': category,
                    'description': desc.text,
                    'amount': _num(amount.text),
                    'vendor': vendor.text,
                    'fund': division == 'aid' ? fund : null,
                    'neededBy': neededBy.isEmpty ? null : neededBy,
                  },
                }),
            done: 'Expense submitted.'));
    disposeLater([desc, amount, vendor]);
    if (ok) _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/finance/expenses',
        load: (ctx) => _load(ctx, 'expenses'),
        builder: (context, d, _) {
          final c = C.of(context);
          final rows = List<Map>.from(d['rows'] ?? const []);
          final me = '${d['me']}';
          final canApprove = d['canApprove'] == true, canPay = d['canPay'] == true;
          final statuses = Map.from(d['statuses'] ?? const {});
          final tab = _tab ?? (canApprove ? 'pending' : 'mine');
          final list = rows
              .where((r) =>
                  (tab == 'all' || (tab == 'mine' ? r['submittedBy'] == me : r['status'] == tab)) &&
                  (_q.isEmpty || '${r['description']} ${r['vendor']} ${r['submittedByName']}'.toLowerCase().contains(_q.toLowerCase())))
              .toList();
          return [
            const PageTitle('Expenses', sub: 'Request spending, get it approved, and record when it is paid.'),
            Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Segmented(
                items: [if (canApprove) ...[('pending', 'To approve'), ('approved', 'To pay')], ('mine', 'Mine'), ('all', 'All')],
                badges: {'pending': rows.where((r) => r['status'] == 'pending').length},
                current: tab,
                onChanged: (v) => setState(() => _tab = v),
              ),
              ZButton('New expense', icon: 'plus', size: 'sm', onPressed: () => _new(d)),
            ]),
            ZSearchField(hint: 'Search expenses…', onChanged: (v) => setState(() => _q = v.trim())),
            DataCards<Map>(
              rows: list,
              empty: const EmptyState(icon: 'receipt', title: 'No expenses here'),
              columns: [
                (
                  label: 'Expense',
                  cell: (r) => TwoLine('${r['description']}', '${r['category']}${'${r['vendor'] ?? ''}'.isNotEmpty ? ' · ${r['vendor']}' : ''}', end: false),
                ),
                (label: 'Division', cell: (r) => Text('${r['divisionLabel'] ?? ''}')),
                (label: 'Amount', cell: (r) => Text(naira(r['amount'] as num?))),
                (label: 'Requested by', cell: (r) => TwoLine('${r['submittedByName'] ?? ''}', webDate(r['createdMs'] as int?))),
                (
                  label: 'Status',
                  cell: (r) => Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    StatusPill('${statuses[r['status']] ?? r['status']}', tone: _expTone[r['status']] ?? 'neutral'),
                    if ('${r['needs'] ?? ''}'.isNotEmpty)
                      Padding(padding: const EdgeInsets.only(top: 4), child: Text('${r['needs']}', style: T.xs.copyWith(color: c.muted))),
                  ]),
                ),
                (
                  label: '',
                  cell: (r) => Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.end, children: [
                    if (canApprove && r['status'] == 'pending') ...[
                      ZButton('Approve', size: 'sm', onPressed: () => _decide(r, 'approve')),
                      ZButton('Reject', size: 'sm', variant: BtnVariant.outline, onPressed: () => _decide(r, 'reject')),
                    ],
                    if (canPay && r['status'] == 'approved') ZButton('Mark paid', size: 'sm', variant: BtnVariant.soft, onPressed: () => _pay(r)),
                    if (r['submittedBy'] == me && r['status'] == 'pending')
                      ZButton('Withdraw', size: 'sm', variant: BtnVariant.ghost, onPressed: () => _post({'action': 'delete', 'id': r['id']}, 'Request withdrawn.')),
                  ]),
                ),
              ],
            ),
          ];
        },
      );
}

// ───────────────────────────── Budgets ─────────────────────────────

/// /admin/finance/budgets (BudgetsView.jsx): a month, then each division's budget against approved and paid spending.
class BudgetsPage extends StatefulWidget {
  const BudgetsPage({super.key, this.month});
  final String? month;
  @override
  State<BudgetsPage> createState() => _BudgetsPageState();
}

class _BudgetsPageState extends State<BudgetsPage> {
  final _page = GlobalKey<DataPageState>();
  late String? _month = widget.month;

  Future<void> _edit(Map card, Map d) async {
    final cats = List<String>.from((d['categories'] as List? ?? const []).map((x) => '$x'));
    final lines = Map.from(card['lines'] ?? const {});
    final ctl = {for (final k in cats) k: TextEditingController(text: lines[k] == null || lines[k] == 0 ? '' : '${lines[k]}')};
    final ok = await actionDrawer(context,
        title: '${card['name']}: budget',
        submit: 'Save budget',
        body: (ctx, set) => _gap([
              Text('Amount planned for each category this month. Leave empty for none.', style: T.sm.copyWith(color: C.of(ctx).muted)),
              for (final k in cats)
                Field(label: '$k (₦)', child: ZInput(controller: ctl[k], keyboard: const TextInputType.numberWithOptions(decimal: true))),
            ]),
        run: (ctx) => act(
            ctx,
            () => ApiScope.read(ctx).post('/api/admin/budgets', {
                  'division': card['slug'],
                  'month': d['month'],
                  'lines': {for (final k in cats) k: _num(ctl[k]!.text)},
                }),
            done: 'Budget saved.'));
    disposeLater(ctl.values.toList());
    if (ok) _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/finance/budgets',
        load: (ctx) => _load(ctx, 'budgets', {'month': ?_month}),
        builder: (context, d, _) {
          final cats = List<String>.from((d['categories'] as List? ?? const []).map((x) => '$x'));
          final canManage = d['canManage'] == true;
          return [
            const PageTitle('Budgets', sub: 'Plan spending by category, then watch approved and paid expenses against it.'),
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: ZSelect(
                value: '${d['month']}',
                title: 'Month',
                options: optsFrom(d['months']),
                onChanged: (m) {
                  setState(() => _month = m);
                  _page.currentState?.reload();
                },
              ),
            ),
            ),
            _gap([
              for (final card in List<Map>.from(d['cards'] ?? const []))
                World(division: '${card['slug']}', child: Builder(builder: (context) => _card(context, card, cats, canManage, d))),
            ]),
          ];
        },
      );

  Widget _card(BuildContext context, Map card, List<String> cats, bool canManage, Map d) {
    final c = C.of(context);
    final lines = Map.from(card['lines'] ?? const {}), spent = Map.from(card['spent'] ?? const {});
    num sum(Map m) => m.values.fold<num>(0, (a, b) => a + ((b as num?) ?? 0));
    final shown = cats.where((k) => ((lines[k] ?? 0) as num) != 0 || ((spent[k] ?? 0) as num) != 0).toList();
    final totalB = sum(lines), totalS = sum(spent);
    final danger = toneColorsOf(context, 'danger').$2;
    return ZCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 32, height: 4, margin: const EdgeInsets.only(bottom: 8), decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(999))),
              Text('${card['name']}', style: T.h.copyWith(color: c.ink)),
              Text('Spent ${naira(totalS)}${totalB != 0 ? ' of ${naira(totalB)}' : ''} (approved and paid)', style: T.sm.copyWith(color: c.muted)),
            ]),
          ),
          if (canManage) ...[const SizedBox(width: 12), ZButton('Set budget', size: 'sm', variant: BtnVariant.soft, onPressed: () => _edit(card, d))],
        ]),
        const SizedBox(height: 16),
        if (shown.isEmpty)
          Text('No budget or spending for this month.', style: T.sm.copyWith(color: c.muted))
        else
          _gap([
            for (final k in shown)
              Builder(builder: (context) {
                final b = (lines[k] ?? 0) as num, s = (spent[k] ?? 0) as num;
                final over = b != 0 && s > b;
                final pct = b != 0 ? (s / b).clamp(0, 1).toDouble() : (s != 0 ? 1.0 : 0.0);
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: Text(k, style: T.sm.copyWith(color: c.ink))),
                    const SizedBox(width: 12),
                    Text('${naira(s)}${b != 0 ? ' of ${naira(b)}' : ' · no budget'}', style: T.sm.copyWith(color: over ? danger : c.muted)),
                  ]),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      height: 8,
                      color: c.panel,
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: pct,
                        child: Container(decoration: BoxDecoration(color: over ? c.dangerSolid : c.primary, borderRadius: BorderRadius.circular(999))),
                      ),
                    ),
                  ),
                ]);
              }),
          ], 12),
      ]),
    );
  }
}

