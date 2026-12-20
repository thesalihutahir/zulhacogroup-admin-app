import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/statement.dart';
import '../core/widgets.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'records.dart';

String _signed(num v) => v < 0 ? '(${nn(-v)})' : nn(v);
String _signedK(num v) => v < 0 ? '(${kn(-v)})' : kn(v);

// ───────────────────────────── Bank reconciliation ─────────────────────────────

const _cols = [
  ('date', 'Date'),
  ('description', 'Description'),
  ('money_in', 'Money in'),
  ('money_out', 'Money out'),
  ('amount', 'Amount (+ in, - out)'),
  ('balance', 'Balance'),
  ('reference', 'Reference'),
];

class BankTab extends StatelessWidget {
  const BankTab({super.key, required this.bank, required this.x, this.accounts = const [], this.postAccounts = const []});
  final Map bank;
  final RecordsCtx x;
  final List<Opt> accounts, postAccounts;

  List<Map> get _statement => List<Map>.from(bank['statement'] ?? const []);
  List<Map> get _ledger => List<Map>.from(bank['ledger'] ?? const []);
  String get _month => '${bank['month']}';
  String get _account => '${bank['account']}';

  Future<void> _import(BuildContext context) async {
    final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['csv']);
    if (file == null || !context.mounted) return;
    final bytes = await file.xFile.readAsBytes();
    final rows = parseCsv(utf8.decode(bytes, allowMalformed: true));
    final det = detectColumns(rows);
    if (!context.mounted) return;
    if (det.headerRow < 0) {
      toast(context, 'No header row with a Date column was found. Export the statement as CSV (Excel) and try again.', error: true);
      return;
    }
    final map = Map<String, int>.of(det.map);
    final f = RecordForm({'bank': 'Moniepoint'});
    final colOpts = <Opt>[
      (value: '', label: 'Not in this file'),
      for (final (i, h) in det.header.indexed) (value: '$i', label: h.isEmpty ? 'Column ${i + 1}' : h),
    ];
    List<Map<String, dynamic>> lines() => statementLines(rows, det.headerRow, map);
    await actionDrawer(context,
        title: 'Import ${file.name}',
        submit: 'Import',
        ready: () => lines().isNotEmpty && f.s('bank').isNotEmpty,
        body: (ctx, set) {
          final c = C.of(ctx);
          final l = lines();
          return gapCol([
            Field(label: 'Bank', child: ZInput(controller: f.t('bank'), onChanged: (_) => set(() {}))),
            mutedText(ctx, 'Check that each column is right. Use either Money in and Money out, or one Amount column.'),
            for (final (k, label) in _cols)
              Field(
                label: label,
                child: ZSelect(
                  value: map[k] == null ? '' : '${map[k]}',
                  title: label,
                  options: colOpts,
                  onChanged: (v) => set(() => v.isEmpty ? map.remove(k) : map[k] = int.parse(v)),
                ),
              ),
            Text('${l.length} line(s) read${l.isNotEmpty ? ', from ${l.first['date']} to ${l.last['date']}' : ''}.', style: T.sm.copyWith(color: c.fg)),
            for (final s in l.take(5))
              mutedText(ctx,
                  '${s['date']} · ${_signed(s['amount'] as num)} · ${'${s['description']}'.length > 60 ? '${s['description']}'.substring(0, 60) : s['description']}'),
          ]);
        },
        run: (ctx) async =>
            await recordsCall(ctx, 'bank.import', {
              'statement': {'bank': f.s('bank'), 'account': _account, 'lines': lines()},
            }, done: 'Imported.') !=
            null);
    f.dispose();
    await x.reload();
  }

  Future<void> _post(BuildContext context, Map line) async {
    final out = (line['amount'] as num) < 0;
    final f = RecordForm({'account': out ? '6160' : '4900', 'division': 'group', 'memo': line['description'] ?? ''});
    await recordDrawer(context, x,
        title: 'Record a bank line',
        f: f,
        submit: 'Record',
        body: (ctx, set) {
          final c = C.of(ctx);
          return gapCol([
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${line['date']} · ${out ? '${nn(-(line['amount'] as num))} out' : '${nn(line['amount'])} in'}', style: T.sm.copyWith(color: c.fg)),
              Text('${line['description'] ?? ''}', style: T.sm.copyWith(color: c.muted)),
            ]),
            mutedText(ctx,
                'A customer paying an invoice is better recorded on the invoice, and a supplier bill on the bill. Use this for anything else: bank charges, interest-free money from an owner, a cost with no bill.'),
            Field(
                label: out ? 'What the money paid for' : 'Where the money came from',
                child: ZSelect(value: '${f.v['account']}', title: 'Account', options: postAccounts, onChanged: (v) => set(() => f.v['account'] = v))),
            Field(label: 'Division', child: ZSelect(value: '${f.v['division']}', title: 'Division', options: x.divisions, onChanged: (v) => set(() => f.v['division'] = v))),
            Field(label: 'Description in the books', child: ZInput(controller: f.t('memo'))),
          ]);
        },
        run: (ctx) => recordsCall(ctx, 'bank.post', {'lineId': line['id'], 'account': f.v['account'], 'division': f.v['division'], 'memo': f.s('memo')},
            done: 'Recorded.'));
  }

  Future<void> _link(BuildContext context, Map line, List<Map> onlyBooks) async {
    final f = RecordForm({'journalId': ''});
    final sign = (line['amount'] as num).sign;
    final opts = <Opt>[
      for (final l in onlyBooks.where((l) => (l['amountKobo'] as num).sign == sign))
        (
          value: '${l['id']}',
          label: '${l['date']} · ${kn((l['amountKobo'] as num).abs())} · ${'${l['memo']}'.length > 50 ? '${l['memo']}'.substring(0, 50) : l['memo']}',
        ),
    ];
    await recordDrawer(context, x,
        title: 'Match to an entry in the books',
        f: f,
        submit: 'Match',
        ready: () => '${f.v['journalId']}'.isNotEmpty,
        body: (ctx, set) => gapCol([
              Text('${line['date']} · ${nn(line['amount'])} · ${line['description'] ?? ''}', style: T.sm.copyWith(color: C.of(ctx).fg)),
              Field(
                  label: 'Entry in the books',
                  child: ZSelect(value: '${f.v['journalId']}', title: 'Entry', options: opts, onChanged: (v) => set(() => f.v['journalId'] = v))),
            ]),
        run: (ctx) => recordsCall(ctx, 'bank.link', {'lineId': line['id'], 'journalId': f.v['journalId']}, done: 'Matched.'));
  }

  Future<void> _call(BuildContext context, String action, Map<String, dynamic> body, String done) async {
    if (await recordsCall(context, action, body, done: done) != null) await x.reload();
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final statement = _statement, ledger = _ledger;
    final matched = {for (final s in statement) if (s['matched'] != null) '${s['matched']}'};
    final onlyBooks = ledger.where((l) => !matched.contains('${l['id']}')).toList();
    final unmatched = statement.where((s) => s['matched'] == null).toList();
    final closing = statement.reversed.where((s) => s['balance'] != null).firstOrNull?['balance'] as num?;
    final memo = {for (final l in ledger) '${l['id']}': '${l['memo'] ?? ''}'};
    final rec = bank['rec'] as Map?;
    return gapCol([
      Row(children: [
        Expanded(child: ZSelect(value: _account, title: 'Bank account', options: accounts, onChanged: (a) => x.go({'month': _month, 'bank': a}))),
        const SizedBox(width: 12),
        Expanded(child: ZSelect(value: _month, title: 'Month', options: optsFrom(bank['months']), onChanged: (m) => x.go({'month': m, 'bank': _account}))),
      ]),
      ZButton('Match automatically',
          size: 'sm',
          variant: BtnVariant.soft,
          onPressed: unmatched.isEmpty ? null : () => _call(context, 'bank.match', {'month': _month, 'account': _account}, 'Done.')),
      ZButton(rec != null ? 'Save again' : 'Mark as reconciled',
          size: 'sm',
          onPressed: statement.isEmpty ? null : () => _call(context, 'bank.close', {'month': _month, 'account': _account}, 'Reconciliation saved.')),
      RecordStat('Bank statement closing', closing == null ? 'No balance column' : nn(closing)),
      RecordStat('Books closing (${_account == '1010' ? 'Jaiz' : 'Moniepoint'})', kn(bank['booksClosingKobo'])),
      RecordStat('On the statement, not in the books', '${unmatched.length}'),
      RecordStat('In the books, not on the statement', '${onlyBooks.length}'),
      if (rec != null)
        () {
          final at = DateTime.fromMillisecondsSinceEpoch(((rec['at'] ?? 0) as num).toInt(), isUtc: true).add(const Duration(hours: 1));
          final open = ((rec['unmatchedBank'] ?? 0) as num) + ((rec['unmatchedBooks'] ?? 0) as num);
          return mutedText(context,
              'Reconciled by ${rec['by']} on ${at.day}/${at.month}/${at.year}${open > 0 ? ', with $open item(s) still open' : ', fully matched'}.');
        }(),
      ZDropzone(
        onTap: () => _import(context),
        label: 'Drop the bank statement (CSV) here',
        hint: 'Download it from the bank app as CSV or Excel saved as CSV. Importing the same statement twice adds nothing.',
      ),
      mutedText(context,
          'Each month, every line on the bank statement should match an entry in the books. Lines that match by amount and date (within 3 days) pair up automatically. Anything left on the statement is something not yet recorded: record it here. Anything left in the books did not reach the bank.'),
      Text('Bank statement', style: T.base.copyWith(fontWeight: FontWeight.w600, color: c.ink)),
      DataCards<Map>(
        rows: statement,
        empty: const EmptyState(icon: 'file', title: 'No statement imported for this month'),
        columns: [
          (label: 'Date', cell: (s) => Text('${s['date'] ?? ''}')),
          (label: 'Description', cell: (s) => Text('${s['description'] ?? ''}', style: T.sm)),
          (label: 'Amount', cell: (s) => Text(_signed(s['amount'] as num))),
          (
            label: '',
            cell: (s) {
              if (s['matched'] != null) {
                final m = memo['${s['matched']}'] ?? '';
                return SizedBox(width: double.infinity, child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  StatusPill(m.isNotEmpty ? 'Matched: ${m.length > 32 ? m.substring(0, 32) : m}' : 'Matched', tone: 'success'),
                  ZButton('Undo', size: 'sm', variant: BtnVariant.outline, onPressed: () => _call(context, 'bank.unlink', {'lineId': s['id']}, 'Unmatched.')),
                ]));
              }
              final sign = (s['amount'] as num).sign;
              return SizedBox(width: double.infinity, child: Wrap(spacing: 8, runSpacing: 8, children: [
                ZButton('Record', size: 'sm', variant: BtnVariant.soft, onPressed: () => _post(context, s)),
                if (onlyBooks.any((l) => (l['amountKobo'] as num).sign == sign))
                  ZButton('Match to an entry', size: 'sm', variant: BtnVariant.outline, onPressed: () => _link(context, s, onlyBooks)),
              ]));
            },
          ),
        ],
      ),
      if (onlyBooks.isNotEmpty) ...[
        Text('In the books, not on the statement', style: T.base.copyWith(fontWeight: FontWeight.w600, color: c.ink)),
        DataCards<Map>(rows: onlyBooks, columns: [
          (label: 'Date', cell: (l) => Text('${l['date'] ?? ''}')),
          (label: 'Entry', cell: (l) => Text('${l['memo'] ?? ''}')),
          (label: 'Amount', cell: (l) => Text(_signedK(l['amountKobo'] as num))),
        ]),
      ],
    ]);
  }
}

// ───────────────────────────── Stock count ─────────────────────────────

class CountTab extends StatelessWidget {
  const CountTab({super.key, required this.stock, required this.counts, required this.x});
  final List<Map> stock, counts;
  final RecordsCtx x;

  Future<void> _start(BuildContext context) async {
    final f = RecordForm({'date': x.today, 'countedBy': '', 'checkedBy': '', 'notes': '', 'adjust': true});
    final counted = {for (final s in stock) '${s['id']}': TextEditingController(text: '${s['quantity']}')};
    await recordDrawer(context, x,
        title: 'Stock count',
        f: f,
        submit: 'Save the count',
        ready: () => f.s('countedBy').length >= 2,
        body: (ctx, set) {
          final c = C.of(ctx);
          return gapCol([
            Field(label: 'Date', child: ZDatePicker(value: '${f.v['date']}', onChanged: (v) => set(() => f.v['date'] = v))),
            Field(label: 'Counted by', required: true, child: ZInput(controller: f.t('countedBy'), onChanged: (_) => set(() {}))),
            Field(label: 'Checked by', child: ZInput(controller: f.t('checkedBy'))),
            gapCol([
              for (final s in stock)
                () {
                  final n = numOf(counted['${s['id']}']!.text), q = (s['quantity'] as num?) ?? 0;
                  final d = n - q;
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(12)),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${s['name']}', style: T.base.copyWith(fontWeight: FontWeight.w500, color: c.fg)),
                          Text('Books say $q ${s['unit'] ?? ''}${d != 0 ? ' · difference ${d > 0 ? '+' : ''}$d' : ''}', style: T.xs.copyWith(color: c.muted)),
                        ]),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 112,
                        child: ZInput(
                            controller: counted['${s['id']}'],
                            keyboard: const TextInputType.numberWithOptions(decimal: true),
                            onChanged: (_) => set(() {})),
                      ),
                    ]),
                  );
                }(),
            ], 8),
            ZCheckbox(value: f.v['adjust'] == true, label: 'Correct the stock levels to what was counted', onChanged: (v) => set(() => f.v['adjust'] = v)),
            Field(label: 'Notes', child: ZInput(controller: f.t('notes'), lines: 2)),
          ]);
        },
        run: (ctx) => recordsCall(ctx, 'stock.count', {
              'count': {
                'date': f.v['date'],
                'countedBy': f.s('countedBy'),
                'checkedBy': f.s('checkedBy'),
                'notes': f.s('notes'),
                'adjust': f.v['adjust'],
                'lines': [for (final s in stock) {'itemId': s['id'], 'counted': numOf(counted['${s['id']}']!.text)}],
              },
            }, done: 'Count saved.'));
    disposeLater(counted.values.toList());
  }

  Future<void> _view(BuildContext context, Map cnt) => showZDrawer<void>(context,
      title: 'Stock count, ${cnt['date']}',
      body: (ctx) {
        final c = C.of(ctx);
        return gapCol([
          Text(
              'Counted by ${cnt['countedBy']}${'${cnt['checkedBy'] ?? ''}'.isNotEmpty ? ', checked by ${cnt['checkedBy']}' : ''}. Value ${nn(cnt['value'])}.',
              style: T.sm.copyWith(color: c.fg)),
          DataCards<Map>(rows: List<Map>.from(cnt['lines'] ?? const []), columns: [
            (label: 'Item', cell: (l) => Text('${l['name'] ?? ''}')),
            (label: 'Books', cell: (l) => Text('${l['system'] ?? ''}')),
            (label: 'Counted', cell: (l) => Text('${l['counted'] ?? ''}')),
            (label: 'Value', cell: (l) => Text(nn(((l['counted'] ?? 0) as num) * ((l['unitCost'] ?? 0) as num)))),
          ]),
          if ('${cnt['notes'] ?? ''}'.isNotEmpty) Text('${cnt['notes']}', style: T.sm.copyWith(color: c.fg)),
        ]);
      });

  @override
  Widget build(BuildContext context) => gapCol([
        Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          mutedText(context,
              'Count everything in stock on 31 December (and any other time you want to check). The law asks for a signed year-end count where a company holds goods. Value is at the cost on each stock item.'),
          ZButton('Start a count', icon: 'plus', size: 'sm', onPressed: stock.isEmpty ? null : () => _start(context)),
        ]),
        if (stock.isEmpty) mutedText(context, 'Add your stock items in Stock first.'),
        DataCards<Map>(
          rows: counts,
          empty: const EmptyState(icon: 'grid', title: 'No stock counts yet'),
          columns: [
            (label: 'Date', cell: (cnt) => LinkText('${cnt['date']}', onTap: () => _view(context, cnt))),
            (label: 'Counted by', cell: (cnt) => Text('${cnt['countedBy'] ?? ''}')),
            (label: 'Checked by', cell: (cnt) => Text('${cnt['checkedBy'] ?? ''}')),
            (label: 'Value', cell: (cnt) => Text(nn(cnt['value']))),
            (label: 'Differences', cell: (cnt) => Text('${List<Map>.from(cnt['lines'] ?? const []).where((l) => l['counted'] != l['system']).length}')),
          ],
        ),
      ]);
}
