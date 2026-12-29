import 'package:material_ui/material_ui.dart';

import '../ui/forms.dart';
import '../ui/kit.dart';
import 'records.dart';

export 'records_cash.dart';

TextInputType get _money => const TextInputType.numberWithOptions(decimal: true);

String _addMonths(String ym, int n) {
  final y = int.parse(ym.substring(0, 4)), m = int.parse(ym.substring(5, 7)) - 1 + n;
  final yy = y + (m ~/ 12), mm = m % 12 + 1;
  return '$yy-${'$mm'.padLeft(2, '0')}';
}

/// lib/core/records.js murabahaSchedule: equal instalments, the last one takes what rounding left over.
List<({int n, String due, int amountKobo})> murabahaSchedule({required num cost, num profit = 0, required num count, required String firstDue}) {
  final n = count.round() < 1 ? 1 : count.round();
  final totalK = (cost * 100).round() + (profit * 100).round();
  final each = totalK ~/ n;
  final day = firstDue.length >= 10 ? firstDue.substring(8, 10) : '01';
  return [
    for (var i = 0; i < n; i++)
      (n: i + 1, due: '${_addMonths(firstDue.substring(0, 7), i)}-$day', amountKobo: i == n - 1 ? totalK - each * (n - 1) : each),
  ];
}

// ───────────────────────────── Murabaha and loans ─────────────────────────────

const _kinds = <Opt>[
  (value: 'murabaha', label: 'Murabaha (the bank buys the items and sells them to us)'),
  (value: 'qard', label: 'Interest-free loan of money (Qard)'),
];

class LoansTab extends StatelessWidget {
  const LoansTab({super.key, required this.loans, required this.x});
  final List<Map> loans;
  final RecordsCtx x;

  Future<void> _new(BuildContext context) async {
    final f = RecordForm({
      'lender': '', 'kind': 'murabaha', 'division': x.divisions.where((d) => d.value == 'prints').firstOrNull?.value ?? x.divisions.firstOrNull?.value,
      'reference': '', 'startedOn': x.today, 'firstDue': x.today, 'count': '12', 'profit': '', 'amount': '', 'method': 'transfer',
      'guarantor': '', 'notes': '',
    });
    final items = <RecordForm>[];
    RecordForm item() => RecordForm({'name': '', 'category': 'Printing machine', 'cost': '', 'lifeYears': '5', 'serial': ''});
    items.add(item());
    num cost() => f.v['kind'] == 'murabaha' ? items.fold<num>(0, (t, i) => t + i.n('cost')) : f.n('amount');
    final pct = TextEditingController();
    await recordDrawer(context, x,
        title: 'Record financing',
        f: f,
        submit: 'Record',
        ready: () => f.s('lender').isNotEmpty && cost() != 0,
        body: (ctx, set) {
          final c = C.of(ctx);
          final murabaha = f.v['kind'] == 'murabaha';
          final total = cost();
          final preview = total > 0 && f.n('count') > 0
              ? murabahaSchedule(cost: total, profit: murabaha ? f.n('profit') : 0, count: f.n('count'), firstDue: '${f.v['firstDue']}')
              : null;
          Widget text(RecordForm g, String k, String label, {bool req = false, String? hint, bool money = false, String? help}) => Field(
              label: label,
              required: req,
              hint: help,
              child: ZInput(controller: g.t(k), hint: hint, money: money, onChanged: (_) => set(() {})));
          return gapCol([
            Field(label: 'Kind', child: ZSelect(value: '${f.v['kind']}', title: 'Kind', options: _kinds, onChanged: (v) => set(() => f.v['kind'] = v))),
            text(f, 'lender', 'Lender', req: true, hint: 'Quantum Microfinance Bank'),
            text(f, 'reference', 'Their reference'),
            Field(label: 'Division', child: ZSelect(value: '${f.v['division']}', title: 'Division', options: x.divisions, onChanged: (v) => set(() => f.v['division'] = v))),
            Field(
                label: murabaha ? 'Date we took the items' : 'Date the money came in',
                required: true,
                child: ZDatePicker(value: '${f.v['startedOn']}', onChanged: (v) => set(() => f.v['startedOn'] = v))),
            if (murabaha)
              gapCol([
                Text('What the bank is buying for us (at the price the bank paid)', style: T.sm.copyWith(color: c.muted)),
                for (final (i, it) in items.indexed)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(16)),
                    child: gapCol([
                      ZInput(controller: it.t('name'), hint: '6 ft flex printer', onChanged: (_) => set(() {})),
                      ZSelect(
                          value: '${it.v['category']}',
                          title: 'Type',
                          options: assetTypes,
                          onChanged: (v) => set(() {
                                it.v['category'] = v;
                                it.t('lifeYears').text = '${assetLife[v] ?? 3}';
                              })),
                      ZInput(controller: it.t('cost'), hint: 'Cost ₦', money: true, onChanged: (_) => set(() {})),
                      ZInput(controller: it.t('lifeYears'), hint: 'Years', keyboard: _money),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: ZButton('Remove',
                            size: 'sm', variant: BtnVariant.outline, onPressed: items.length == 1 ? null : () => set(() => items.removeAt(i).dispose())),
                      ),
                    ], 8),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ZButton('Add an item', size: 'sm', variant: BtnVariant.soft, icon: 'plus', onPressed: () => set(() => items.add(item()))),
                ),
                text(f, 'profit', "Bank's agreed profit (₦)", money: true, help: total != 0 ? 'Cost of items: ${nn(total)}' : null),
                Field(
                  label: 'Profit as a percentage of cost',
                  child: ZInput(
                    controller: pct,
                    hint: 'e.g. 15',
                    keyboard: _money,
                    onChanged: (v) => set(() => f.t('profit').text = total != 0 ? '${(total * numOf(v)).round() / 100}' : ''),
                  ),
                ),
              ], 12)
            else ...[
              text(f, 'amount', 'Amount received (₦)', req: true, money: true),
              Field(label: 'Received into', child: ZSelect(value: '${f.v['method']}', title: 'Received into', options: recordMethods, onChanged: (v) => set(() => f.v['method'] = v))),
            ],
            text(f, 'count', 'Number of monthly instalments', money: true),
            Field(label: 'First instalment due', child: ZDatePicker(value: '${f.v['firstDue']}', onChanged: (v) => set(() => f.v['firstDue'] = v))),
            if (preview != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(16)),
                child: Text(
                    'Total to pay ${kn(preview.fold<int>(0, (t, s) => t + s.amountKobo))}: ${preview.length} instalments of '
                    '${kn(preview.first.amountKobo)}, from ${preview.first.due} to ${preview.last.due}.',
                    style: T.sm.copyWith(color: c.fg)),
              ),
            text(f, 'guarantor', 'Guarantor'),
            Field(label: 'Notes', child: ZInput(controller: f.t('notes'), lines: 2)),
          ]);
        },
        run: (ctx) => recordsCall(ctx, 'loan.create', {
              'loan': {
                ...f.values,
                'count': f.n('count'),
                'profit': f.n('profit'),
                'amount': f.n('amount'),
                'items': f.v['kind'] == 'murabaha'
                    ? [
                        for (final i in items)
                          if (i.s('name').isNotEmpty) {...i.values, 'cost': i.n('cost'), 'lifeYears': i.n('lifeYears')},
                      ]
                    : [],
              },
            }, done: 'Recorded.'));
    for (final i in items) {
      i.dispose();
    }
    disposeLater([pct]);
  }

  Future<void> _pay(BuildContext context, Map l) async {
    final next = (l['position'] as Map?)?['next'] as Map?;
    final f = RecordForm({'amount': next != null ? '${(next['owingKobo'] as num) / 100}' : '', 'date': x.today, 'method': 'transfer', 'reference': ''});
    final ok = await recordDrawer(context, x,
        title: 'Record a payment',
        f: f,
        submit: 'Record',
        ready: () => f.n('amount') != 0,
        body: (ctx, set) => gapCol([
              Field(label: 'Amount paid (₦)', required: true, child: ZInput(controller: f.t('amount'), money: true, onChanged: (_) => set(() {}))),
              Field(label: 'Paid on', child: ZDatePicker(value: '${f.v['date']}', onChanged: (v) => set(() => f.v['date'] = v))),
              Field(label: 'Paid from', child: ZSelect(value: '${f.v['method']}', title: 'Paid from', options: recordMethods, onChanged: (v) => set(() => f.v['method'] = v))),
              Field(label: 'Reference', child: ZInput(controller: f.t('reference'))),
            ]),
        run: (ctx) => recordsCall(ctx, 'loan.pay', {
              'id': l['id'],
              'payment': {'amount': f.n('amount'), 'date': f.v['date'], 'method': f.v['method'], 'reference': f.s('reference')},
            }));
    if (ok && context.mounted) Navigator.of(context).pop();
  }

  Future<void> _open(BuildContext context, Map l) async {
    final pos = Map.from(l['position'] ?? const {});
    final schedule = List<Map>.from(l['schedule'] ?? const []);
    final paid = (pos['paidKobo'] as num?) ?? 0;
    await showZDrawer<void>(context,
        title: '${l['lender']}${'${l['reference'] ?? ''}'.isNotEmpty ? ' · ${l['reference']}' : ''}',
        body: (ctx) {
          final c = C.of(ctx);
          return gapCol([
            KvGrid([('Cost', nn(l['cost'])), ("Bank's profit", nn(l['profit'])), ('Paid', kn(pos['paidKobo'])), ('Left', kn(pos['leftKobo']))]),
            if (List.from(l['items'] ?? const []).isNotEmpty)
              Text('Items: ${[for (final i in List<Map>.from(l['items'])) i['name']].join(', ')}', style: T.sm.copyWith(color: c.fg)),
            if ('${l['guarantor'] ?? ''}'.isNotEmpty) Text('Guarantor: ${l['guarantor']}', style: T.sm.copyWith(color: c.fg)),
            DataCards<Map>(
              rows: schedule,
              columns: [
                (label: 'No.', cell: (s) => Text('${s['n']}')),
                (label: 'Due', cell: (s) => Text('${s['due']}')),
                (label: 'Instalment', cell: (s) => Text(kn(s['amountKobo']))),
                (
                  label: '',
                  cell: (s) {
                    final before = schedule.where((y) => (y['n'] as num) < (s['n'] as num)).fold<num>(0, (t, y) => t + (y['amountKobo'] as num));
                    final covered = paid - before;
                    final amt = s['amountKobo'] as num;
                    if (covered >= amt) return const StatusPill('Paid', tone: 'success');
                    if ('${s['due']}'.compareTo(x.today) < 0) return StatusPill(covered > 0 ? 'Part paid, late' : 'Late', tone: 'danger');
                    if (covered > 0) return const StatusPill('Part paid', tone: 'warning');
                    return const SizedBox.shrink();
                  },
                ),
              ],
            ),
            if (List.from(l['payments'] ?? const []).isNotEmpty)
              gapCol([
                Text('Payments', style: T.sm.copyWith(color: c.muted)),
                for (final p in List<Map>.from(l['payments']))
                  Text('${p['date']}: ${nn(p['amount'])}${'${p['reference'] ?? ''}'.isNotEmpty ? ' · ${p['reference']}' : ''} · ${p['by'] ?? ''}',
                      style: T.sm.copyWith(color: c.fg)),
              ], 4),
            RecordFiles(scope: 'loan', id: '${l['id']}', files: List.from(l['files'] ?? const []), mayEdit: x.canEdit),
          ]);
        },
        footer: x.canEdit && l['status'] == 'active' ? (ctx) => [ZButton('Record a payment', size: 'sm', onPressed: () => _pay(ctx, l))] : null);
  }

  @override
  Widget build(BuildContext context) => gapCol([
        Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          mutedText(context,
              'Each Murabaha or loan: the agreed price, the instalments and what is left. A Murabaha adds its items to the asset register and a charge to the Governance registers, and its profit becomes a cost month by month.'),
          if (x.canEdit) ZButton('Record financing', icon: 'plus', size: 'sm', onPressed: () => _new(context)),
        ]),
        DataCards<Map>(
          rows: loans,
          empty: const EmptyState(icon: 'coins', title: 'No financing recorded'),
          columns: [
            (
              label: 'Lender',
              cell: (l) => recordLink(context, '${l['lender']}',
                  '${l['kind'] == 'murabaha' ? 'Murabaha' : 'Interest-free loan'}${'${l['reference'] ?? ''}'.isNotEmpty ? ' · ${l['reference']}' : ''}', () => _open(context, l)),
            ),
            (label: 'Total to pay', cell: (l) => Text(kn((l['position'] as Map?)?['totalKobo']))),
            (label: 'Left', cell: (l) => Text(kn((l['position'] as Map?)?['leftKobo']))),
            (
              label: 'Next',
              cell: (l) {
                final pos = Map.from(l['position'] ?? const {});
                final next = pos['next'] as Map?;
                if (l['status'] == 'settled') return const StatusPill('Paid off', tone: 'success');
                if (next == null) return const SizedBox.shrink();
                return Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
                  Text('${kn(next['owingKobo'])} on ${next['due']}'),
                  if (((pos['late'] ?? 0) as num) > 0) StatusPill('${pos['late']} late', tone: 'danger'),
                ]);
              },
            ),
          ],
        ),
      ]);
}

// ───────────────────────────── Supplier bills ─────────────────────────────

(String, String) _billTone(Map b, String today) => b['status'] == 'paid'
    ? ('success', 'Paid')
    : b['status'] == 'void'
        ? ('neutral', 'Cancelled')
        : '${b['dueDate'] ?? ''}'.isNotEmpty && '${b['dueDate']}'.compareTo(today) < 0
            ? ('danger', 'Overdue')
            : b['status'] == 'part'
                ? ('warning', 'Part paid')
                : ('neutral', 'Unpaid');

num _owed(Map b) => (num.tryParse('${b['amount'] ?? 0}') ?? 0) - (num.tryParse('${b['paid'] ?? 0}') ?? 0);

class BillsTab extends StatefulWidget {
  const BillsTab({super.key, required this.bills, required this.suppliers, required this.x});
  final List<Map> bills, suppliers;
  final RecordsCtx x;
  @override
  State<BillsTab> createState() => _BillsTabState();
}

class _BillsTabState extends State<BillsTab> {
  String _show = 'open';
  RecordsCtx get x => widget.x;

  Future<void> _new() async {
    final sup = widget.suppliers;
    final f = RecordForm({
      'supplierId': sup.firstOrNull?['id'] ?? '', 'supplierName': sup.firstOrNull?['name'] ?? '',
      'division': x.divisions.where((d) => d.value == 'prints').firstOrNull?.value ?? x.divisions.firstOrNull?.value,
      'category': 'Materials and supplies', 'description': '', 'amount': '', 'billDate': x.today, 'dueDate': '', 'reference': '',
    });
    final opts = <Opt>[for (final s in sup) (value: '${s['id']}', label: '${s['name']}'), (value: '', label: 'Someone else (type the name)')];
    await recordDrawer(context, x,
        title: 'Record a supplier bill',
        f: f,
        submit: 'Record',
        ready: () => f.s('supplierName').isNotEmpty && f.s('description').isNotEmpty && f.n('amount') != 0,
        body: (ctx, set) => gapCol([
              Field(
                  label: 'Supplier',
                  child: ZSelect(
                      value: '${f.v['supplierId']}',
                      title: 'Supplier',
                      options: opts,
                      onChanged: (v) => set(() {
                            f.v['supplierId'] = v;
                            f.t('supplierName').text = '${sup.where((s) => s['id'] == v).firstOrNull?['name'] ?? ''}';
                          }))),
              if ('${f.v['supplierId']}'.isEmpty)
                Field(label: 'Supplier name', required: true, child: ZInput(controller: f.t('supplierName'), onChanged: (_) => set(() {}))),
              Field(
                  label: 'What for',
                  required: true,
                  child: ZInput(controller: f.t('description'), hint: 'Printing 100 jotters for ZG-PR-0012', onChanged: (_) => set(() {}))),
              Field(label: 'Amount (₦)', required: true, child: ZInput(controller: f.t('amount'), money: true, onChanged: (_) => set(() {}))),
              Field(label: 'Kind of cost', child: ZSelect(value: '${f.v['category']}', title: 'Kind of cost', options: x.categories, onChanged: (v) => set(() => f.v['category'] = v))),
              Field(label: 'Division', child: ZSelect(value: '${f.v['division']}', title: 'Division', options: x.divisions, onChanged: (v) => set(() => f.v['division'] = v))),
              Field(label: 'Their invoice number', child: ZInput(controller: f.t('reference'))),
              Field(label: 'Bill date', required: true, child: ZDatePicker(value: '${f.v['billDate']}', onChanged: (v) => set(() => f.v['billDate'] = v))),
              Field(label: 'Pay by', child: ZDatePicker(value: '${f.v['dueDate']}', onChanged: (v) => set(() => f.v['dueDate'] = v))),
            ]),
        run: (ctx) {
          final v = f.values;
          return recordsCall(ctx, 'bill.create', {
            'bill': {...v, 'supplierId': '${v['supplierId']}'.isEmpty ? null : v['supplierId'], 'amount': f.n('amount')},
          }, done: 'Bill recorded.');
        });
  }

  Future<void> _pay(BuildContext context, Map b) async {
    final f = RecordForm({'amount': '${_owed(b)}', 'date': x.today, 'method': 'transfer', 'reference': ''});
    final ok = await recordDrawer(context, x,
        title: 'Pay a bill',
        f: f,
        submit: 'Record',
        ready: () => f.n('amount') != 0,
        body: (ctx, set) => gapCol([
              Field(label: 'Amount paid (₦)', required: true, child: ZInput(controller: f.t('amount'), money: true, onChanged: (_) => set(() {}))),
              Field(label: 'Paid on', child: ZDatePicker(value: '${f.v['date']}', onChanged: (v) => set(() => f.v['date'] = v))),
              Field(label: 'Paid from', child: ZSelect(value: '${f.v['method']}', title: 'Paid from', options: recordMethods, onChanged: (v) => set(() => f.v['method'] = v))),
              Field(label: 'Reference', child: ZInput(controller: f.t('reference'))),
            ]),
        run: (ctx) => recordsCall(ctx, 'bill.pay', {
              'id': b['id'],
              'payment': {'amount': f.n('amount'), 'date': f.v['date'], 'method': f.v['method'], 'reference': f.s('reference')},
            }, done: 'Payment recorded.'));
    if (ok && context.mounted) Navigator.of(context).pop();
  }

  Future<void> _open(Map b) async {
    final open = b['status'] != 'paid' && b['status'] != 'void';
    await showZDrawer<void>(context,
        title: '${b['supplierName']}: ${nn(b['amount'])}',
        body: (ctx) {
          final c = C.of(ctx);
          return gapCol([
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${b['description'] ?? ''}', style: T.sm.copyWith(color: c.fg)),
              Text(
                  '${b['category']} · ${x.divisionLabel(b['division'])} · ${b['billDate']}${'${b['reference'] ?? ''}'.isNotEmpty ? ' · ${b['reference']}' : ''}',
                  style: T.sm.copyWith(color: c.muted)),
            ]),
            for (final p in List<Map>.from(b['payments'] ?? const []))
              Text('Paid ${nn(p['amount'])} on ${p['date']}${'${p['reference'] ?? ''}'.isNotEmpty ? ' · ${p['reference']}' : ''} · ${p['by'] ?? ''}',
                  style: T.sm.copyWith(color: c.fg)),
            RecordFiles(scope: 'bill', id: '${b['id']}', files: List.from(b['files'] ?? const []), mayEdit: x.canEdit),
          ]);
        },
        footer: open && x.canEdit
            ? (ctx) => [
                  if (((num.tryParse('${b['paid'] ?? 0}') ?? 0)) == 0)
                    ZButton('Cancel the bill', size: 'sm', variant: BtnVariant.danger, onPressed: () async {
                      final reason = await promptSheet(ctx, title: 'Why is this bill cancelled?', label: '', confirmLabel: 'Cancel the bill', danger: true);
                      if (reason == null || !ctx.mounted) return;
                      if (await recordsCall(ctx, 'bill.void', {'id': b['id'], 'reason': reason}, done: 'Bill cancelled.') != null && ctx.mounted) {
                        Navigator.of(ctx).pop();
                        await x.reload();
                      }
                    }),
                  ZButton('Record a payment', size: 'sm', onPressed: () => _pay(ctx, b)),
                ]
            : null);
  }

  @override
  Widget build(BuildContext context) {
    final bills = widget.bills;
    final open = bills.where((b) => b['status'] == 'unpaid' || b['status'] == 'part').toList();
    final owed = open.fold<num>(0, (t, b) => t + _owed(b));
    final overdue = open.where((b) => '${b['dueDate'] ?? ''}'.isNotEmpty && '${b['dueDate']}'.compareTo(x.today) < 0).fold<num>(0, (t, b) => t + _owed(b));
    final rows = _show == 'open' ? open : bills;
    return gapCol([
      RecordStat('We owe suppliers', nn(owed)),
      RecordStat('Of which overdue', nn(overdue)),
      Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Wrap(spacing: 8, children: [
          for (final (v, l) in const [('open', 'Not paid'), ('all', 'All bills')])
            ZButton(l, size: 'sm', variant: _show == v ? BtnVariant.primary : BtnVariant.soft, onPressed: () => setState(() => _show = v)),
        ]),
        if (x.canEdit) ZButton('Record a bill', icon: 'plus', size: 'sm', onPressed: _new),
      ]),
      mutedText(context,
          'A bill is recorded when the supplier or outside printer does the work, even if you pay later, so what the company owes is always visible.'),
      DataCards<Map>(
        rows: rows,
        empty: EmptyState(icon: 'receipt', title: _show == 'open' ? 'Nothing owed to suppliers' : 'No bills yet'),
        columns: [
          (label: 'Supplier', cell: (b) => recordLink(context, '${b['supplierName']}', '${b['description'] ?? ''}', () => _open(b))),
          (label: 'Date', cell: (b) => Text('${b['billDate'] ?? ''}')),
          (label: 'Amount', cell: (b) => Text(nn(b['amount']))),
          (label: 'Still owed', cell: (b) => Text(b['status'] == 'void' ? '' : nn(_owed(b)))),
          (
            label: '',
            cell: (b) {
              final (t, l) = _billTone(b, x.today);
              final due = '${b['dueDate'] ?? ''}'.isNotEmpty && b['status'] != 'paid' && b['status'] != 'void' ? ' · due ${b['dueDate']}' : '';
              return StatusPill('$l$due', tone: t);
            },
          ),
        ],
      ),
    ]);
  }
}
