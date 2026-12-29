import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../core/format.dart';
import '../ui/paper_buttons.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'books.dart' show saveDownload;
import 'page.dart';
import 'records_more.dart';

// ───────────────────────────── shared parts (components/admin/records/parts.jsx) ─────────────────────────────

/// Kobo as naira with two decimals (parts.jsx kn).
String kn(dynamic k) => naira2(((k as num?) ?? 0) / 100);

/// Naira with two decimals (parts.jsx nn).
String nn(dynamic n) => naira2(n is num ? n : (num.tryParse('${n ?? 0}') ?? 0));

/// What is typed in an amount box, as a number (0 when empty).
num numOf(String v) => moneyOf(v);

const recordMethods = <Opt>[
  (value: 'transfer', label: 'Moniepoint'),
  (value: 'jaiz', label: 'Jaiz'),
  (value: 'petty', label: 'Petty cash'),
  (value: 'paystack', label: 'Paystack balance'),
];
const assetTypes = <Opt>[
  (value: 'Printing machine', label: 'Printing machine'),
  (value: 'Computer', label: 'Computer'),
  (value: 'Power and solar', label: 'Power and solar'),
  (value: 'Furniture', label: 'Furniture'),
  (value: 'Vehicle', label: 'Vehicle'),
  (value: 'Tools', label: 'Tools'),
  (value: 'Other', label: 'Other'),
];

/// Typical useful lives, the starting value on the form (parts.jsx LIFE).
const assetLife = {'Printing machine': 5, 'Computer': 3, 'Power and solar': 5, 'Furniture': 5, 'Vehicle': 4, 'Tools': 3, 'Other': 3};

/// A drawer form's values: text boxes get controllers on first use, freed when the drawer has closed.
class RecordForm {
  RecordForm(this.v);
  final Map<String, dynamic> v;
  final _c = <String, TextEditingController>{};
  TextEditingController t(String k) => _c[k] ??= TextEditingController(text: '${v[k] ?? ''}');
  String s(String k) => _c[k]?.text ?? '${v[k] ?? ''}';
  num n(String k) => numOf(s(k));

  /// Every value, with what was typed in the text boxes.
  Map<String, dynamic> get values => {...v, for (final e in _c.entries) e.key: e.value.text};
  void dispose() => disposeLater(_c.values.toList());
}

/// Posts a records action (POST /api/admin/records) with a toast; returns the answer, or null when it failed.
Future<Map?> recordsCall(BuildContext context, String action, Map<String, dynamic> body, {String done = 'Saved.'}) async {
  Map? r;
  final ok = await act(context, () async => r = Map.from(await ApiScope.read(context).post('/api/admin/records', {'action': action, ...body}) as Map),
      done: done);
  return ok ? (r ?? {}) : null;
}

/// `rounded-2xl bg-card p-4 shadow-sm` figure: a muted label over a semibold number.
class RecordStat extends StatelessWidget {
  const RecordStat(this.label, this.value, {super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return ZCard(
      radius: 16,
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label, style: T.sm.copyWith(color: c.muted)),
        Text(value, style: T.lg.copyWith(fontWeight: FontWeight.w600, color: c.ink, fontFeatures: T.tabular)),
      ]),
    );
  }
}

/// `<dl class="grid grid-cols-2 gap-3 text-sm">`: muted labels over values, two to a row.
class KvGrid extends StatelessWidget {
  const KvGrid(this.items, {super.key});
  final List<(String, String)> items;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return LayoutBuilder(builder: (context, box) {
      final w = (box.maxWidth - 12) / 2;
      return Wrap(spacing: 12, runSpacing: 12, children: [
        for (final (l, v) in items)
          SizedBox(
            width: w,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l, style: T.sm.copyWith(color: c.muted)),
              Text(v, style: T.sm.copyWith(color: c.fg, fontFeatures: T.tabular)),
            ]),
          ),
      ]);
    });
  }
}

/// A muted paragraph (`text-sm text-muted`).
Widget mutedText(BuildContext context, String t) => Text(t, style: T.sm.copyWith(color: C.of(context).muted));

/// A text button that opens a record (`text-left underline`) with a smaller muted line under it.
Widget recordLink(BuildContext context, String title, String sub, VoidCallback onTap) => GestureDetector(
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(decoration: TextDecoration.underline)),
        if (sub.isNotEmpty)
          Text(sub, style: T.xs.copyWith(color: C.of(context).muted)),
      ]),
    );

Widget gapCol(List<Widget> l, [double h = 16]) =>
    Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (i, w) in l.indexed) ...[if (i > 0) SizedBox(height: h), w]]);

/// Files kept with a record (parts.jsx Attach): links to download, then a drop zone that uploads and attaches.
class RecordFiles extends StatefulWidget {
  const RecordFiles(
      {super.key,
      required this.scope,
      required this.id,
      this.files = const [],
      this.attach,
      this.mayEdit = true,
      this.title = 'Documents',
      this.label = 'Drop a receipt, invoice or agreement',
      this.hint = 'PDF or photo'});
  final String scope, id;
  final List files;
  /// Posts the uploaded file to its record and returns the answer (with the new file `id` when there is one).
  /// Default: POST /api/admin/records {action: attach, scope, id, path, name}.
  final Future<Map> Function(Api api, String path, String name)? attach;
  final String title, label, hint;

  /// False: the files are listed, and none can be added.
  final bool mayEdit;
  @override
  State<RecordFiles> createState() => _RecordFilesState();
}

class _RecordFilesState extends State<RecordFiles> {
  late final _list = [for (final f in widget.files) Map.from(f as Map)];
  bool _busy = false;
  int _pct = 0;

  Future<void> _take() async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg']);
    if (f == null || !mounted) return;
    final api = ApiScope.read(context);
    setState(() => _busy = true);
    Map? r;
    await act(context, () async {
      final size = await f.xFile.length();
      final path = await api.uploadFile(
          name: f.name, size: size, bytes: f.readAsByteStream(), contentType: f.xFile.mimeType, onProgress: (p) => setState(() => _pct = p));
      r = widget.attach != null
          ? await widget.attach!(api, path, f.name)
          : Map.from(await api.post('/api/admin/records', {'action': 'attach', 'scope': widget.scope, 'id': widget.id, 'path': path, 'name': f.name}) as Map);
    }, done: 'File attached.');
    if (!mounted) return;
    setState(() {
      if (r?['id'] != null) _list.add({'id': r!['id'], 'name': f.name});
      _busy = false;
      _pct = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    if (!widget.mayEdit && _list.isEmpty) return const SizedBox.shrink();
    return gapCol([
      Text(widget.title, style: T.sm.copyWith(color: c.muted)),
      for (final f in _list)
        GestureDetector(
          onTap: () => saveDownload(context, '/api/files/${f['id']}'),
          child: Row(children: [
            ZIcon('download', size: 16, color: c.link),
            const SizedBox(width: 8),
            Expanded(child: Text('${f['name']}', style: T.sm.copyWith(color: c.link, decoration: TextDecoration.underline, decorationColor: c.link))),
          ]),
        ),
      if (widget.mayEdit) ZDropzone(onTap: _take, disabled: _busy, label: widget.label, hint: widget.hint),
      if (_pct > 0) Text('Uploading $_pct%', style: T.sm.copyWith(color: c.muted)),
    ], 8);
  }
}

// ───────────────────────────── the page ─────────────────────────────

/// /admin/finance/records (RecordsView.jsx): assets, financing, supplier bills, owners' money, cash, stock count.
/// Data: GET /api/app/finance/records?tab=… (loadRecords, the same as the website page).
class RecordsPage extends StatefulWidget {
  const RecordsPage({super.key, this.query = const {}});
  final Map<String, String> query;
  @override
  State<RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends State<RecordsPage> {
  final _page = GlobalKey<DataPageState>();
  late Map<String, String> _q = {for (final k in ['tab', 'month']) if (widget.query[k] != null) k: widget.query[k]!};

  void go(Map<String, String> q) {
    setState(() => _q = q);
    _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/finance/records',
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/finance/records', _q) as Map),
        builder: (context, d, reload) {
          final tab = '${d['tab']}';
          final data = Map<String, dynamic>.from(d['data'] ?? const {});
          final ctx = RecordsCtx(
            divisions: optsFrom(d['divisions']),
            today: '${d['today']}',
            canEdit: d['canEdit'] != false,
            categories: [for (final x in List.from(d['categories'] ?? const [])) (value: '$x', label: '$x')],
            reload: reload,
            go: (q) => go({'tab': tab, ...q}),
          );
          return [
            PageTitle('Bills, loans and assets',
                // Money in cash is on the cash book of the month.
                action: const ['assets', 'loans', 'bills', 'owners'].contains(tab)
                    ? paperRound(
                        context,
                        title: '${List<Map>.from(d['tabs'] ?? const []).where((t) => t['id'] == tab).firstOrNull?['label'] ?? 'Bills, loans and assets'}',
                        href: '/api/papers/list/$tab')
                    : null,
                sub: 'Everything here also goes into the books.'),
            Align(
              alignment: Alignment.centerLeft,
              child: Segmented(
                items: [for (final t in List<Map>.from(d['tabs'] ?? const [])) ('${t['id']}', '${t['label']}')],
                current: tab,
                onChanged: (t) => t == tab ? null : go({'tab': t}),
              ),
            ),
            switch (tab) {
              'assets' => AssetsTab(assets: List<Map>.from(data['assets'] ?? const []), x: ctx),
              'loans' => LoansTab(loans: List<Map>.from(data['loans'] ?? const []), x: ctx),
              'bills' => BillsTab(bills: List<Map>.from(data['bills'] ?? const []), suppliers: List<Map>.from(data['suppliers'] ?? const []), x: ctx),
              'owners' => OwnersTab(entries: List<Map>.from(data['owner'] ?? const []), x: ctx),
              'cash' => CashTab(moves: List<Map>.from(data['moves'] ?? const []), balances: Map.from(data['balances'] ?? const {}), x: ctx),
              'count' => CountTab(stock: List<Map>.from(data['stock'] ?? const []), counts: List<Map>.from(data['counts'] ?? const []), x: ctx),
              _ => const SizedBox.shrink(),
            },
          ];
        },
      );
}

/// What every tab needs from the page.
class RecordsCtx {
  const RecordsCtx({required this.divisions, required this.today, this.canEdit = true, required this.categories, required this.reload, required this.go});
  final List<Opt> divisions, categories;
  final String today;

  /// False for someone who may only read this tab (the CEO): nothing to add, change or attach. The website refuses it too.
  final bool canEdit;
  final Future<void> Function() reload;
  final void Function(Map<String, String> q) go;
  String divisionLabel(dynamic v) => divisions.where((d) => d.value == '$v').firstOrNull?.label ?? '${v ?? ''}';
}

/// Opens a records drawer whose main button runs a records action; reloads the page when it went through.
Future<bool> recordDrawer(BuildContext context, RecordsCtx x,
    {required String title,
    required RecordForm f,
    required Widget Function(BuildContext ctx, StateSetter set) body,
    required String submit,
    required Future<Map?> Function(BuildContext ctx) run,
    bool Function()? ready}) async {
  final ok = await actionDrawer(context, title: title, body: body, submit: submit, ready: ready, run: (ctx) async => await run(ctx) != null);
  f.dispose();
  if (ok) await x.reload();
  return ok;
}

// ───────────────────────────── Assets ─────────────────────────────

const _funding = <Opt>[
  (value: 'transfer', label: 'Paid from Moniepoint'),
  (value: 'jaiz', label: 'Paid from Jaiz'),
  (value: 'cash', label: 'Paid from petty cash'),
  (value: 'credit', label: 'Not paid yet (we owe the supplier)'),
  (value: 'owner', label: 'Paid by an owner personally'),
  (value: 'opening', label: 'Already owned when the books started'),
];
const _assetStatus = {'in_use': ('success', 'In use'), 'sold': ('neutral', 'Sold'), 'written_off': ('warning', 'Written off')};

class AssetsTab extends StatelessWidget {
  const AssetsTab({super.key, required this.assets, required this.x});
  final List<Map> assets;
  final RecordsCtx x;

  Future<void> _add(BuildContext context) async {
    final f = RecordForm({
      'name': '', 'category': 'Computer', 'division': x.divisions.firstOrNull?.value ?? 'group', 'serial': '', 'location': '',
      'boughtOn': x.today, 'cost': '', 'residual': '', 'lifeYears': '${assetLife['Computer']}', 'funding': 'transfer', 'supplier': '', 'notes': '',
    });
    await recordDrawer(context, x,
        title: 'Add an asset',
        f: f,
        submit: 'Add',
        ready: () => f.s('name').isNotEmpty && f.n('cost') != 0,
        body: (ctx, set) {
          final opening = f.v['funding'] == 'opening';
          Widget text(String k, String label, {bool req = false, String? hint, bool money = false, String? help}) => Field(
              label: label,
              required: req,
              hint: help,
              child: ZInput(
                  controller: f.t(k),
                  hint: hint,
                  money: money,
                  onChanged: (_) => set(() {})));
          return gapCol([
            text('name', 'What is it?', req: true, hint: 'HP laptop'),
            Field(
                label: 'Type',
                child: ZSelect(
                    value: '${f.v['category']}',
                    title: 'Type',
                    options: assetTypes,
                    onChanged: (v) => set(() {
                          f.v['category'] = v;
                          f.t('lifeYears').text = '${assetLife[v] ?? 3}';
                        }))),
            Field(label: 'Division', child: ZSelect(value: '${f.v['division']}', title: 'Division', options: x.divisions, onChanged: (v) => set(() => f.v['division'] = v))),
            Field(
                label: opening ? 'Date it enters the books' : 'Bought on',
                required: true,
                child: ZDatePicker(value: '${f.v['boughtOn']}', onChanged: (v) => set(() => f.v['boughtOn'] = v))),
            text('cost', opening ? 'What it is worth today (₦)' : 'Cost (₦)', req: true, money: true),
            text('lifeYears', 'Useful life (years)', money: true, help: '0 for land, which is not depreciated'),
            text('residual', 'Worth at the end of its life (₦)', money: true),
            Field(label: 'How was it paid for?', child: ZSelect(value: '${f.v['funding']}', title: 'Paid', options: _funding, onChanged: (v) => set(() => f.v['funding'] = v))),
            text('serial', 'Serial number'),
            text('location', 'Where it is kept'),
            text('supplier', 'Bought from'),
            if (f.n('cost') > 0 && f.n('lifeYears') > 0)
              mutedText(ctx,
                  'It will lose about ${nn((f.n('cost') - f.n('residual')) / (f.n('lifeYears') * 12))} of value a month, from the month after it is bought.'),
          ]);
        },
        run: (ctx) => recordsCall(ctx, 'asset.create', {
              'asset': {...f.values, 'cost': f.n('cost'), 'residual': f.n('residual'), 'lifeYears': f.n('lifeYears')},
            }, done: 'Asset added.'));
  }

  Future<void> _dispose(BuildContext context, Map a) async {
    final f = RecordForm({'date': x.today, 'proceeds': '', 'method': 'transfer', 'reason': ''});
    final ok = await recordDrawer(context, x,
        title: 'Sell or write off: ${a['name']}',
        f: f,
        submit: 'Record',
        ready: () => f.s('reason').isNotEmpty,
        body: (ctx, set) => gapCol([
              Field(label: 'Date', child: ZDatePicker(value: '${f.v['date']}', onChanged: (v) => set(() => f.v['date'] = v))),
              Field(
                  label: 'Sold for (₦), 0 if scrapped or lost',
                  child: ZInput(controller: f.t('proceeds'), money: true, onChanged: (_) => set(() {}))),
              if (f.n('proceeds') > 0)
                Field(
                    label: 'Money received into',
                    child: ZSelect(value: '${f.v['method']}', title: 'Received into', options: recordMethods, onChanged: (v) => set(() => f.v['method'] = v))),
              Field(label: 'Why', required: true, child: ZInput(controller: f.t('reason'), hint: 'Replaced, broken, stolen', onChanged: (_) => set(() {}))),
            ]),
        run: (ctx) => recordsCall(ctx, 'asset.dispose', {
              'id': a['id'],
              'disposal': {'date': f.v['date'], 'proceeds': f.n('proceeds'), 'method': f.v['method'], 'reason': f.s('reason')},
            }, done: 'Recorded.'));
    if (ok && context.mounted) Navigator.of(context).pop();
  }

  Future<void> _open(BuildContext context, Map a) async {
    final f = RecordForm({'name': a['name'], 'serial': a['serial'] ?? '', 'location': a['location'] ?? '', 'notes': a['notes'] ?? ''});
    final inUse = a['status'] == 'in_use';
    final disposal = a['disposal'] as Map?;
    await showZDrawer<void>(context,
        title: '${a['name']}',
        body: (ctx) => gapCol([
              KvGrid([
                ('Type', '${a['category'] ?? ''}'),
                ('Division', x.divisionLabel(a['division'])),
                (a['funding'] == 'opening' ? 'Entered the books' : 'Bought', '${a['boughtOn'] ?? ''}'),
                ('Cost', nn(a['cost'])),
                ('Depreciation so far', kn(a['depreciatedKobo'])),
                ('Value now', kn(a['bookValueKobo'])),
                ('Useful life', '${a['lifeYears']} years'),
                ('Paid', _funding.where((o) => o.value == a['funding']).firstOrNull?.label ?? 'Through a Murabaha'),
              ]),
              if (disposal != null)
                Text(
                    '${a['status'] == 'sold' ? 'Sold on ${a['disposedOn']} for ${nn(disposal['proceeds'])}' : 'Written off on ${a['disposedOn']}'}'
                    '${'${disposal['reason'] ?? ''}'.isNotEmpty ? ': ${disposal['reason']}' : ''}',
                    style: T.sm.copyWith(color: C.of(ctx).fg)),
              if (x.canEdit) ...[
                Field(label: 'Name', child: ZInput(controller: f.t('name'))),
                Field(label: 'Serial number', child: ZInput(controller: f.t('serial'))),
                Field(label: 'Where it is kept', child: ZInput(controller: f.t('location'))),
                Field(label: 'Notes', child: ZInput(controller: f.t('notes'), lines: 2)),
              ] else
                for (final (k, l) in const [('serial', 'Serial number'), ('location', 'Where it is kept'), ('notes', 'Notes')])
                  if ('${a[k] ?? ''}'.isNotEmpty) Text('$l: ${a[k]}', style: T.sm.copyWith(color: C.of(ctx).fg)),
              RecordFiles(scope: 'asset', id: '${a['id']}', files: List.from(a['files'] ?? const []), mayEdit: x.canEdit),
            ]),
        footer: !x.canEdit ? null : (ctx) => [
              if (inUse) ZButton('Sell or write off', size: 'sm', variant: BtnVariant.soft, onPressed: () => _dispose(ctx, a)),
              if (inUse && a['loanId'] == null && ((a['depreciatedKobo'] ?? 0) as num) == 0)
                ZButton('Remove', size: 'sm', variant: BtnVariant.danger, onPressed: () async {
                  if (await confirmSheet(ctx,
                          title: 'Remove this asset?',
                          message: 'Use this only for an asset entered by mistake. Its ledger entry is reversed.',
                          confirmLabel: 'Remove',
                          danger: true) &&
                      ctx.mounted &&
                      await recordsCall(ctx, 'asset.remove', {'id': a['id']}, done: 'Removed.') != null &&
                      ctx.mounted) {
                    Navigator.of(ctx).pop();
                    await x.reload();
                  }
                }),
              ZButton('Save', size: 'sm', onPressed: () async {
                if (await recordsCall(ctx, 'asset.update', {
                          'id': a['id'],
                          'asset': {'name': f.s('name'), 'serial': f.s('serial'), 'location': f.s('location'), 'notes': f.s('notes')},
                        }) !=
                        null &&
                    ctx.mounted) {
                  Navigator.of(ctx).pop();
                  await x.reload();
                }
              }),
            ]);
    f.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final live = assets.where((a) => a['status'] == 'in_use');
    num sum(String k) => live.fold<num>(0, (t, a) => t + (num.tryParse('${a[k] ?? 0}') ?? 0));
    return gapCol([
      RecordStat('Cost of assets in use', nn(sum('cost'))),
      RecordStat('Value in the books today', kn(sum('bookValueKobo'))),
      RecordStat('Depreciation each month', kn(sum('monthlyKobo'))),
      Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        mutedText(context,
            'Every machine, computer and solar kit the company owns. Its value falls a little each month (depreciation), posted automatically when the month\'s books are prepared.'),
        if (x.canEdit) ZButton('Add an asset', icon: 'plus', size: 'sm', onPressed: () => _add(context)),
      ]),
      DataCards<Map>(
        rows: assets,
        empty: const EmptyState(icon: 'box', title: 'No assets recorded yet'),
        columns: [
          (
            label: 'Asset',
            cell: (a) => recordLink(context, '${a['name']}',
                '${a['category'] ?? ''}${'${a['serial'] ?? ''}'.isNotEmpty ? ' · ${a['serial']}' : ''}${a['loanId'] != null ? ' · Murabaha' : ''}', () => _open(context, a)),
          ),
          (label: 'Bought', cell: (a) => Text('${a['boughtOn'] ?? ''}')),
          (label: 'Cost', cell: (a) => Text(nn(a['cost']))),
          (label: 'Value now', cell: (a) => Text(a['status'] == 'in_use' ? kn(a['bookValueKobo']) : '')),
          (
            label: '',
            cell: (a) {
              final s = _assetStatus[a['status']];
              return s == null ? const SizedBox.shrink() : StatusPill(s.$2, tone: s.$1);
            },
          ),
        ],
      ),
    ], 16);
  }
}
