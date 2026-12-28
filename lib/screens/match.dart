// Match with the bank (MatchDesk.jsx on the website, approved 27 Dec 2026): a statement as PDF or CSV, one likely pair
// at a time, then what is left and what is done.
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/pdf_words.dart';
import '../core/sound.dart';
import '../core/spend.dart';
import '../core/statement.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'money_parts.dart';
import 'page.dart';
import 'router.dart';

const _cols = [
  ('date', 'Date'),
  ('description', 'Description'),
  ('money_in', 'Money in'),
  ('money_out', 'Money out'),
  ('amount', 'Amount, + in and - out'),
  ('balance', 'Balance'),
  ('reference', 'Reference'),
];
const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String _day(String iso) => '${int.parse(iso.substring(8, 10))} ${_mon[int.parse(iso.substring(5, 7)) - 1]}';

/// "5 Dec to 28 Dec", whichever way round the file runs; a statement of several years names them.
String spanOf(List<Map> lines) {
  final d = [for (final l in lines) '${l['date']}']..sort();
  final years = d.first.substring(0, 4) != d.last.substring(0, 4);
  return {for (final x in [d.first, d.last]) '${_day(x)}${years ? ' ${x.substring(0, 4)}' : ''}'}.join(' to ');
}

String _arrow(Map x) => x['in'] == true ? 'arrow-in' : 'arrow-out';

class MatchPage extends StatefulWidget {
  const MatchPage({super.key, this.query = const {}});
  final Map<String, String> query; // bank, month
  @override
  State<MatchPage> createState() => _MatchPageState();
}

class _MatchPageState extends State<MatchPage> {
  final _page = GlobalKey<DataPageState>();
  String _first = '', _busy = ''; // the row the person tapped, shown on the card; the button that is working
  bool _reading = false;

  Future<void> _reload() async => _page.currentState?.reload();

  Future<bool> _call(BuildContext ctx, String action, Map<String, dynamic> body, String done) async {
    final ok = await send(ctx, '/api/admin/records', {'action': action, ...body}, done) != null;
    if (ok) await _reload();
    return ok;
  }

  Future<void> _press(String action, Map<String, dynamic> body, String done) async {
    setState(() => _busy = action);
    await _call(context, action, body, done);
    if (mounted) setState(() => _busy = '');
  }

  void _refuse(String words) {
    Sound.play('error');
    toast(context, words, error: true);
  }

  Future<void> _upload(Map d) async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['pdf', 'csv']);
    if (f == null || !mounted) return;
    setState(() => _reading = true);
    try {
      final bytes = await f.xFile.readAsBytes();
      if (!mounted) return;
      final pdf = f.name.toLowerCase().endsWith('.pdf') || (bytes.length > 4 && ascii.decode(bytes.sublist(0, 4), allowInvalid: true) == '%PDF');
      pdf ? await _pdf(d, f.name, bytes) : await _csv(d, f.name, bytes);
    } catch (_) {
      if (mounted) _refuse('This file could not be read. Download the statement again.');
    }
    if (mounted) setState(() => _reading = false);
  }

  /// The words are read here, on the phone; the website puts them back into payments and checks the balances.
  Future<void> _pdf(Map d, String name, Uint8List bytes) async {
    var lines = <Map>[];
    try {
      lines = await _pages(await pdfWords(bytes));
    } on PdfLocked {
      if (!mounted) return;
      setState(() => _reading = false);
      final got = await _password(bytes);
      if (got == null) return;
      lines = got;
    } on _Said catch (e) {
      return _refuse(e.words);
    } catch (_) {
      return _refuse('This PDF could not be opened. Download the statement again, or choose CSV.');
    }
    if (!mounted) return;
    setState(() => _reading = false);
    if (lines.isEmpty) return _refuse('No payments were found in this PDF. Download it as CSV.');
    await _check(d, name, () => lines, checked: true);
  }

  Future<List<Map>> _pages(List<List<List<Object>>> pages) async {
    if (!mounted) return const [];
    try {
      final r = await ApiScope.read(context).post('/api/app/finance/statement', {'pages': pages}, idempotent: false);
      return List<Map>.from(r['lines'] ?? const []);
    } catch (e) {
      throw _Said('$e');
    }
  }

  Future<List<Map>?> _password(Uint8List bytes) async {
    final pass = TextEditingController();
    String? error;
    final r = await workDrawer<List<Map>>(
      context,
      title: 'This PDF has a password',
      body: (ctx, w) => [
        SoftFields(
          child: Field(
            label: 'Password',
            hint: 'The bank gives it with the statement. It is used here only and is not kept.',
            error: error,
            child: ZInput(controller: pass, obscure: true, autofocus: true, onChanged: (_) => w.set(() => error = null)),
          ),
        ),
      ],
      foot: (ctx, w) => [
        ZButton('Open it',
            block: true,
            loading: w.busy,
            onPressed: pass.text.isEmpty
                ? null
                : () => w.hold(() async {
                      try {
                        final lines = await _pages(await pdfWords(bytes, password: pass.text));
                        if (ctx.mounted) Navigator.of(ctx).pop(lines);
                      } on PdfLocked {
                        Sound.play('error');
                        error = 'That password did not open the file.';
                      } on _Said catch (e) {
                        Sound.play('error');
                        error = e.words;
                      } catch (_) {
                        error = 'This PDF could not be opened. Download the statement again, or choose CSV.';
                      }
                    })),
      ],
    );
    disposeLater([pass]);
    return r;
  }

  Future<void> _csv(Map d, String name, Uint8List bytes) async {
    final rows = parseCsv(utf8.decode(bytes, allowMalformed: true)), det = detectColumns(rows);
    if (det.headerRow < 0) {
      return _refuse('No Date column was found. In the bank’s app, choose PDF or CSV when you download the statement.');
    }
    final map = Map<String, int>.of(det.map);
    setState(() => _reading = false);
    await _check(d, name, () => statementLines(rows, det.headerRow, map), header: det.header, map: map);
  }

  /// What was read, before it is added: how many, from when to when, and the first few. A CSV can have its columns changed.
  Future<void> _check(Map d, String name, List<Map> Function() read, {bool checked = false, List<String> header = const [], Map<String, int>? map}) async {
    await workDrawer<void>(
      context,
      title: 'Check the statement',
      body: (ctx, w) {
        final c = C.of(ctx), lines = read(), small = T.sm.copyWith(color: c.muted);
        return [
          Text('$name, for ${d['name']}${lines.isEmpty ? '' : ', ${spanOf(lines)}'}', style: T.base.copyWith(color: c.muted)),
          if (checked) Text('The payments add up to the balances printed on the statement.', style: small),
          if (lines.isNotEmpty)
            SoftItems(children: [
              for (final l in lines.take(3))
                Item(
                  compact: true,
                  title: '${l['description'] ?? ''}'.isEmpty ? 'No description' : '${l['description']}',
                  sub: _day('${l['date']}'),
                  value: '${(l['amount'] as num) < 0 ? '−' : '+'}${naira((l['amount'] as num).abs())}',
                ),
            ]),
          if (map != null) ...[
            Text('If something looks wrong, choose the right column for it.', style: small),
            SoftFields(
              child: Column(children: [
                for (var i = 0; i < _cols.length; i += 2)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      for (final j in [i, i + 1]) ...[
                        if (j > i) const SizedBox(width: 12),
                        Expanded(
                          child: j >= _cols.length
                              ? const SizedBox.shrink()
                              : Field(
                                  label: _cols[j].$2,
                                  child: ZSelect(
                                    title: _cols[j].$2,
                                    value: '${map[_cols[j].$1] ?? ''}',
                                    options: [
                                      (value: '', label: 'Not in this file'),
                                      for (final (n, h) in header.indexed) (value: '$n', label: h.isEmpty ? 'Column ${n + 1}' : h),
                                    ],
                                    onChanged: (v) => w.set(() => v.isEmpty ? map.remove(_cols[j].$1) : map[_cols[j].$1] = int.parse(v)),
                                  ),
                                ),
                        ),
                      ],
                    ]),
                  ),
              ]),
            ),
          ],
        ];
      },
      foot: (ctx, w) {
        final n = read().length;
        return [
          ZButton(n == 0 ? 'Nothing to add' : 'Add $n ${n == 1 ? 'payment' : 'payments'}',
              block: true,
              loading: w.busy,
              onPressed: n == 0
                  ? null
                  : () => w.hold(() async {
                        final r = await send(ctx, '/api/admin/records', {
                          'action': 'bank.import',
                          'statement': {'bank': d['name'], 'account': d['account'], 'lines': read()},
                        });
                        if (r == null) return;
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        await _reload();
                      })),
        ];
      },
    );
  }

  /// A payment our books do not have yet: record it from the bank's words.
  Future<void> _record(Map l, Map d) async {
    final incoming = l['in'] == true;
    final options = List<Map>.from((d['kinds'] as Map)[incoming ? 'in' : 'out'] ?? const []);
    var kind = incoming ? '' : (l['charge'] == true ? '6160' : expenseAccount[guessSpend('${l['text']}')] ?? '');
    final memo = TextEditingController(text: '${l['text']}');
    final ask = incoming ? 'Where it came from' : 'What it paid for';
    await workDrawer<void>(
      context,
      title: incoming ? 'Money we did not record' : 'Record it',
      body: (ctx, w) => [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          BigFigure(naira(l['amount'] as num?)),
          Text('${l['day']}, ${l['text']}', style: T.base.copyWith(color: C.of(ctx).muted)),
        ]),
        if (incoming)
          const Hint(
              'If a customer sent this, record the payment on their job. It then shows here as a match. Use the form below only for other money.'),
        SoftFields(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Field(
              label: ask,
              child: ZSelect(title: ask, placeholder: 'Choose', value: kind, options: optsFrom(options), onChanged: (v) => w.set(() => kind = v)),
            ),
            const SizedBox(height: 16),
            Field(label: 'Description', child: ZInput(controller: memo, onChanged: (_) => w.set())),
          ]),
        ),
      ],
      foot: (ctx, w) => [
        ZButton('Record it',
            block: true,
            loading: w.busy,
            onPressed: kind.isEmpty || memo.text.trim().length < 3
                ? null
                : () => w.hold(() async {
                      final o = options.where((x) => x['value'] == kind).firstOrNull;
                      final ok = await _call(
                          ctx,
                          'bank.post',
                          {'lineId': l['id'], 'account': kind, 'division': o?['division'] ?? 'group', 'memo': memo.text},
                          'Recorded and matched.');
                      if (ok && ctx.mounted) Navigator.of(ctx).pop();
                    })),
      ],
    );
    disposeLater([memo]);
  }

  Future<void> _list(List<Map> rows, {required bool missing}) => workDrawer<void>(
        context,
        title: missing ? 'In our books only' : 'Matched',
        body: (ctx, w) => [
          if (missing) const Hint('The money may not have reached the bank, or it was recorded twice or under the wrong account.'),
          SoftItems(children: [
            for (final r in rows)
              Item(
                icon: missing ? _arrow(r) : null,
                title: '${r['name']}',
                sub: '${r['sub']}',
                value: naira(r['amount'] as num?),
                trail: missing
                    ? null
                    : ZButton('Undo',
                        size: 'sm',
                        variant: BtnVariant.ghost,
                        onPressed: w.busy
                            ? null
                            : () => w.hold(() async {
                                  if (await _call(ctx, 'bank.unlink', {'lineId': r['id']}, 'Undone.')) w.set(() => rows.remove(r));
                                })),
              ),
          ]),
        ],
      );

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/finance/match',
        gap: 0,
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx)
            .get('/api/app/finance/match', {for (final k in ['bank', 'month']) if (widget.query[k] != null) k: widget.query[k]!}) as Map),
        builder: (context, d, _) {
          final c = C.of(context), small = T.sm.copyWith(fontSize: 13, color: c.muted);
          final left = List<Map>.from(d['left'] ?? const []), missing = List<Map>.from(d['missing'] ?? const []);
          final matched = d['matched'] as Map, other = d['other'] as Map, period = '${d['period'] ?? ''}', empty = d['empty'] == true;
          final n = ((matched['n'] as num?) ?? 0).toInt();
          final card = left.where((l) => l['id'] == _first && l['match'] != null).firstOrNull ?? left.where((l) => l['match'] != null).firstOrNull;
          final rest = [for (final l in left) if (l != card) l], m = card?['match'] as Map?;
          Widget figure(num? v) =>
              Text(naira(v), style: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: c.fg, fontFeatures: T.tabular));
          return [
            PageHeader(
              title: 'Match with the bank',
              sub: '${d['name']}${period.isEmpty ? '' : ', $period'}${empty ? '' : left.isEmpty ? ', all matched' : ', ${left.length} left'}',
              actions: [
                if (_reading)
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: c.card, shape: BoxShape.circle, boxShadow: c.shadowSm),
                    child: Semantics(
                        label: 'Reading the statement',
                        child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: c.link))),
                  )
                else
                  RoundButton('upload', label: 'Upload statement', filled: true, onTap: () => _upload(d)),
              ],
            ),
            if (card != null)
              ZCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('On the bank statement', style: small),
                  const SizedBox(height: 6),
                  Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                    Expanded(child: Text('${card['day']}, ${card['text']}', style: T.base.copyWith(color: c.muted))),
                    const SizedBox(width: 16),
                    figure(card['amount'] as num?),
                  ]),
                  const SizedBox(height: 20),
                  Text('Likely match in our books', style: small),
                  const SizedBox(height: 6),
                  Row(children: [
                    IconCircle(_arrow(m!), size: 42),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${m['name']}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: T.base.copyWith(fontSize: 15, height: 1.3, fontWeight: FontWeight.w600, color: c.fg)),
                        Text('${m['sub']}', style: small),
                      ]),
                    ),
                    const SizedBox(width: 12),
                    figure(m['amount'] as num?),
                  ]),
                  const SizedBox(height: 20),
                  Row(children: [
                    Expanded(
                      child: ZButton('Not this one',
                          block: true,
                          variant: BtnVariant.outline,
                          loading: _busy == 'bank.not',
                          onPressed: _busy.isEmpty ? () => _press('bank.not', {'lineId': card['id'], 'journalId': m['id']}, 'Left for later.') : null),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ZButton('Match',
                          block: true,
                          loading: _busy == 'bank.link',
                          onPressed: _busy.isEmpty ? () => _press('bank.link', {'lineId': card['id'], 'journalId': m['id']}, 'Matched.') : null),
                    ),
                  ]),
                ]),
              ),
            if (empty)
              EmptyState(
                icon: 'bank',
                title: 'No bank statement yet',
                body:
                    'Download the statement from the ${d['name']} app as a PDF or CSV file, then upload it here. Uploading the same one twice adds nothing.',
                action: ZButton('Upload statement', size: 'sm', icon: 'upload', loading: _reading, onPressed: () => _upload(d)),
              ),
            if (rest.isNotEmpty) ...[
              Head('Still to match', top: card == null ? 0 : 22),
              Items(children: [
                for (final l in rest)
                  Item(
                    icon: _arrow(l),
                    title: '${l['text']}',
                    sub: l['match'] != null || l['in'] != true ? '${l['day']}' : '${l['day']}, not in our books',
                    value: naira(l['amount'] as num?),
                    status: l['match'] != null ? 'Match found' : (l['in'] == true ? 'Find out' : 'Record it'),
                    statusTone: l['match'] != null ? 'info' : (l['in'] == true ? 'danger' : 'warning'),
                    onTap: () {
                      if (l['match'] == null) {
                        _record(l, d);
                      } else {
                        setState(() => _first = '${l['id']}');
                        final up = PrimaryScrollController.maybeOf(context);
                        if (up != null && up.hasClients) up.animateTo(0, duration: const Duration(milliseconds: 260), curve: Curves.easeOut);
                      }
                    },
                  ),
              ]),
            ],
            if (n > 0) ...[
              Head('Matched', top: left.isEmpty ? 0 : 22),
              Items(children: [
                Item(
                  icon: 'check',
                  tone: 'success',
                  title: '$n ${n == 1 ? 'payment' : 'payments'}',
                  sub: period.isEmpty ? 'This month and last' : period,
                  value: naira(matched['total'] as num?),
                  status: 'Matched',
                  statusTone: 'success',
                  onTap: () => _list(List<Map>.from(matched['rows'] ?? const []), missing: false),
                ),
                if (missing.isNotEmpty)
                  Item(
                    icon: 'alert',
                    tone: 'warning',
                    title: '${missing.length} in our books only',
                    sub: 'The bank statement does not show them',
                    value: naira(missing.fold<num>(0, (s, x) => s + ((x['amount'] as num?) ?? 0))),
                    status: 'Look into it',
                    statusTone: 'warning',
                    onTap: () => _list(missing, missing: true),
                  ),
              ]),
            ],
            const SizedBox(height: 12),
            moreItem(context,
                icon: 'bank',
                title: '${other['name']}',
                sub: 'Match this account',
                onTap: () => openHref(context, '/admin/finance/match?bank=${other['id']}')),
          ];
        },
      );
}

/// The website's own words for why it could not read a statement.
class _Said implements Exception {
  const _Said(this.words);
  final String words;
}
