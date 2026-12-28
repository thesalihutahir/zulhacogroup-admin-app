import 'package:material_ui/material_ui.dart';

import '../ui/forms.dart';
import '../ui/kit.dart';
import 'records.dart';

export 'records_count.dart';

TextInputType get _money => const TextInputType.numberWithOptions(decimal: true);
num _amt(Map e) => num.tryParse('${e['amount'] ?? 0}') ?? 0;

// ───────────────────────────── Owners' money ─────────────────────────────

const ownerTypes = <Opt>[
  (value: 'in_loan', label: 'Put money into the company (to be paid back)'),
  (value: 'paid_expense', label: 'Paid a company cost from their own pocket'),
  (value: 'out', label: 'Took money out of the company'),
  (value: 'in_capital', label: 'Paid for shares'),
  (value: 'dividend', label: 'Received a dividend (share of profit)'),
];
const _sign = {'in_loan': 1, 'paid_expense': 1, 'out': -1};

class OwnersTab extends StatelessWidget {
  const OwnersTab({super.key, required this.entries, required this.x});
  final List<Map> entries;
  final RecordsCtx x;

  Future<void> _new(BuildContext context, List<String> owners) async {
    final f = RecordForm({
      'owner': owners.firstOrNull ?? '', 'type': 'in_loan', 'amount': '', 'date': x.today, 'method': 'transfer',
      'category': 'Materials and supplies', 'division': 'group', 'note': '',
    });
    await recordDrawer(context, x,
        title: "Record owners' money",
        f: f,
        submit: 'Record',
        ready: () => f.s('owner').isNotEmpty && f.n('amount') != 0,
        body: (ctx, set) {
          final c = C.of(ctx);
          final type = '${f.v['type']}';
          return gapCol([
            Field(
              label: 'Owner',
              required: true,
              hint: 'Use the same spelling every time.',
              child: ZInput(controller: f.t('owner'), onChanged: (_) => set(() {})),
            ),
            if (owners.isNotEmpty)
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final o in owners)
                  Material(
                    color: c.tint,
                    shape: const StadiumBorder(),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () => set(() => f.t('owner').text = o),
                      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), child: Text(o, style: T.sm.copyWith(color: c.ink))),
                    ),
                  ),
              ]),
            Field(label: 'What happened', child: ZSelect(value: type, title: 'What happened', options: ownerTypes, onChanged: (v) => set(() => f.v['type'] = v))),
            Field(label: 'Amount (₦)', required: true, child: ZInput(controller: f.t('amount'), keyboard: _money, onChanged: (_) => set(() {}))),
            Field(label: 'Date', child: ZDatePicker(value: '${f.v['date']}', onChanged: (v) => set(() => f.v['date'] = v))),
            if (type == 'paid_expense') ...[
              Field(label: 'Spent on', child: ZSelect(value: '${f.v['category']}', title: 'Spent on', options: x.categories, onChanged: (v) => set(() => f.v['category'] = v))),
              Field(label: 'Division', child: ZSelect(value: '${f.v['division']}', title: 'Division', options: x.divisions, onChanged: (v) => set(() => f.v['division'] = v))),
            ] else
              Field(
                label: type == 'out' || type == 'dividend' ? 'Paid from' : 'Paid into',
                child: ZSelect(value: '${f.v['method']}', title: 'Account', options: recordMethods, onChanged: (v) => set(() => f.v['method'] = v)),
              ),
            Field(label: 'Note', child: ZInput(controller: f.t('note'))),
            if (type == 'dividend')
              mutedText(ctx, "A dividend should follow a directors' resolution and only come out of profit. Record the resolution in Governance."),
          ]);
        },
        run: (ctx) => recordsCall(ctx, 'owner.record', {
              'entry': {...f.values, 'amount': f.n('amount'), 'category': f.v['type'] == 'paid_expense' ? f.v['category'] : null},
            }, done: 'Recorded.'));
  }

  @override
  Widget build(BuildContext context) {
    final owners = {for (final e in entries) '${e['owner']}'}.toList()..sort();
    final summary = [
      for (final o in owners)
        () {
          final mine = entries.where((e) => e['owner'] == o);
          num sum(String t) => mine.where((e) => e['type'] == t).fold<num>(0, (s, e) => s + _amt(e));
          return {
            'owner': o,
            'balance': mine.fold<num>(0, (s, e) => s + (_sign[e['type']] ?? 0) * _amt(e)),
            'capital': sum('in_capital'),
            'dividends': sum('dividend'),
          };
        }(),
    ];
    return gapCol([
      Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        mutedText(context,
            'Every naira an owner puts in or takes out. Money taken out is not profit: it reduces what the company owes them, and if it goes past that, the owner owes the company.'),
        ZButton("Record owners' money", icon: 'plus', size: 'sm', onPressed: () => _new(context, owners)),
      ]),
      if (summary.isNotEmpty)
        DataCards<Map>(rows: summary, columns: [
          (label: 'Owner', cell: (s) => Text('${s['owner']}')),
          (
            label: 'Where they stand',
            cell: (s) {
              final b = s['balance'] as num;
              return Text(b > 0 ? 'Company owes them ${nn(b)}' : b < 0 ? 'They owe the company ${nn(-b)}' : 'Even');
            },
          ),
          (label: 'Paid for shares', cell: (s) => Text((s['capital'] as num) != 0 ? nn(s['capital']) : '')),
          (label: 'Dividends', cell: (s) => Text((s['dividends'] as num) != 0 ? nn(s['dividends']) : '')),
        ]),
      DataCards<Map>(
        rows: entries,
        empty: const EmptyState(icon: 'users', title: 'Nothing recorded yet'),
        columns: [
          (label: 'Date', cell: (e) => Text('${e['date'] ?? ''}')),
          (label: 'Owner', cell: (e) => Text('${e['owner'] ?? ''}')),
          (
            label: 'What',
            cell: (e) => TwoLine(
                '${ownerTypes.where((t) => t.value == e['type']).firstOrNull?.label ?? ''}${e['type'] == 'paid_expense' && '${e['category'] ?? ''}'.isNotEmpty ? ' · ${e['category']}' : ''}',
                '${e['note'] ?? ''}'),
          ),
          (label: 'Amount', cell: (e) => Text(nn(e['amount']))),
        ],
      ),
    ]);
  }
}

// ───────────────────────────── Cash and petty cash ─────────────────────────────

String _place(dynamic v) => recordMethods.where((m) => m.value == v).firstOrNull?.label ?? '${v ?? ''}';

class CashTab extends StatelessWidget {
  const CashTab({super.key, required this.moves, required this.balances, required this.x});
  final List<Map> moves;
  final Map balances;
  final RecordsCtx x;

  Future<void> _move(BuildContext context) async {
    final f = RecordForm({'from': 'transfer', 'to': 'petty', 'amount': '', 'date': x.today, 'note': ''});
    await recordDrawer(context, x,
        title: 'Move money',
        f: f,
        submit: 'Record',
        ready: () => f.n('amount') != 0 && f.v['from'] != f.v['to'],
        body: (ctx, set) => gapCol([
              mutedText(ctx, 'For example: cash taken from Moniepoint to top up petty cash, or a profit share moved to Jaiz.'),
              Field(label: 'From', child: ZSelect(value: '${f.v['from']}', title: 'From', options: recordMethods, onChanged: (v) => set(() => f.v['from'] = v))),
              Field(label: 'To', child: ZSelect(value: '${f.v['to']}', title: 'To', options: recordMethods, onChanged: (v) => set(() => f.v['to'] = v))),
              Field(label: 'Amount (₦)', required: true, child: ZInput(controller: f.t('amount'), keyboard: _money, onChanged: (_) => set(() {}))),
              Field(label: 'Date', child: ZDatePicker(value: '${f.v['date']}', onChanged: (v) => set(() => f.v['date'] = v))),
              Field(label: 'Note', child: ZInput(controller: f.t('note'))),
            ]),
        run: (ctx) => recordsCall(ctx, 'cash.move', {
              'move': {...f.values, 'amount': f.n('amount')},
            }, done: 'Recorded.'));
  }

  Future<void> _spend(BuildContext context) async {
    final f = RecordForm({
      'division': x.divisions.where((d) => d.value == 'prints').firstOrNull?.value ?? x.divisions.firstOrNull?.value,
      'category': 'Transport and delivery', 'amount': '', 'date': x.today, 'description': '',
    });
    await recordDrawer(context, x,
        title: 'Petty cash spending',
        f: f,
        submit: 'Record',
        ready: () => f.n('amount') != 0 && f.s('description').length >= 3,
        body: (ctx, set) => gapCol([
              Field(
                  label: 'What for',
                  required: true,
                  child: ZInput(controller: f.t('description'), hint: 'Okada to deliver banners', onChanged: (_) => set(() {}))),
              Field(label: 'Amount (₦)', required: true, child: ZInput(controller: f.t('amount'), keyboard: _money, onChanged: (_) => set(() {}))),
              Field(label: 'Date', child: ZDatePicker(value: '${f.v['date']}', onChanged: (v) => set(() => f.v['date'] = v))),
              Field(label: 'Kind of cost', child: ZSelect(value: '${f.v['category']}', title: 'Kind of cost', options: x.categories, onChanged: (v) => set(() => f.v['category'] = v))),
              Field(label: 'Division', child: ZSelect(value: '${f.v['division']}', title: 'Division', options: x.divisions, onChanged: (v) => set(() => f.v['division'] = v))),
            ]),
        run: (ctx) => recordsCall(ctx, 'cash.petty', {
              'spend': {...f.values, 'amount': f.n('amount')},
            }, done: 'Recorded.'));
  }

  @override
  Widget build(BuildContext context) => gapCol([
        RecordStat('Moniepoint (in the books)', kn(balances['moniepoint'])),
        RecordStat('Jaiz (in the books)', kn(balances['jaiz'])),
        RecordStat('Petty cash (in the books)', kn(balances['petty'])),
        Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          mutedText(context,
              'Count the petty cash box now and then: it should hold what the books say. Larger spending goes through Expenses for approval; petty cash is for small, everyday costs.'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            ZButton('Move money', size: 'sm', variant: BtnVariant.soft, onPressed: () => _move(context)),
            ZButton('Petty cash spending', icon: 'plus', size: 'sm', onPressed: () => _spend(context)),
          ]),
        ]),
        DataCards<Map>(
          rows: moves,
          empty: const EmptyState(icon: 'coins', title: 'Nothing recorded yet'),
          columns: [
            (label: 'Date', cell: (m) => Text('${m['date'] ?? ''}')),
            (
              label: 'What',
              cell: (m) => m['type'] == 'move'
                  ? TwoLine('${_place(m['from'])} to ${_place(m['to'])}', '${m['note'] ?? ''}')
                  : TwoLine('${m['description'] ?? ''}', 'Petty cash · ${m['category'] ?? ''}'),
            ),
            (label: 'Amount', cell: (m) => Text(nn(m['amount']))),
            (label: 'By', cell: (m) => Text('${m['by'] ?? ''}')),
          ],
        ),
      ]);
}
