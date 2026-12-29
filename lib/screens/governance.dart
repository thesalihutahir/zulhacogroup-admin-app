import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/paper_buttons.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'books.dart' show saveDownload;
import 'page.dart';
import 'records.dart' show gapCol, mutedText, RecordForm, RecordFiles;

// ───────────────────────────── /admin/governance (GovernanceView.jsx) ─────────────────────────────

Opt _o(String v) => (value: v, label: v);

final _fKinds = [
  'Company registration (CAC) filing',
  'Tax return or payment',
  'VAT return',
  'PAYE remittance',
  'Pension remittance',
  'Licence or permit renewal',
  'Other',
].map(_o).toList();
final _dKinds = [
  'Certificate of incorporation',
  'Memorandum and Articles',
  'Tax clearance',
  'Licence or permit',
  'Registration (e.g. SMEDAN)',
  'Insurance',
  'Contract or agreement',
  'Other',
].map(_o).toList();
const _rTypes = <Opt>[
  (value: 'board', label: 'Board of directors'),
  (value: 'members', label: 'Members (shareholders)'),
  (value: 'written', label: 'Written resolution'),
];
const _rec = <Opt>[
  (value: 'none', label: 'Does not repeat'),
  (value: 'monthly', label: 'Every month'),
  (value: 'quarterly', label: 'Every 3 months'),
  (value: 'annual', label: 'Every year'),
];
const _rStatus = <Opt>[
  (value: 'draft', label: 'Draft'),
  (value: 'passed', label: 'Passed'),
  (value: 'rejected', label: 'Not passed'),
];
const _fTone = {'filed': 'success', 'overdue': 'danger', 'soon': 'warning', 'upcoming': 'neutral'};
const _statutory = ['members', 'directors', 'psc', 'charges'];

/// POST /api/admin/{path} with a toast; returns the answer, or null when it failed.
Future<Map?> _call(BuildContext context, String path, Map<String, dynamic> body, String done) async {
  try {
    final r = Map.from(await ApiScope.read(context).post(path, body) as Map);
    if (context.mounted) toast(context, '${r['message'] ?? done}');
    return r;
  } catch (e) {
    if (context.mounted) toast(context, e.toString(), error: true);
    return null;
  }
}

/// `flex flex-wrap items-center justify-between gap-3`: a muted intro (max-w-xl) and the add button.
Widget _introBar(BuildContext context, String text, Widget button) => Wrap(
  spacing: 12,
  runSpacing: 12,
  alignment: WrapAlignment.spaceBetween,
  crossAxisAlignment: WrapCrossAlignment.center,
  children: [
    ConstrainedBox(constraints: const BoxConstraints(maxWidth: 576), child: mutedText(context, text)),
    button,
  ],
);

/// Danger "Delete" button for a drawer footer: confirms, posts, then closes the drawer with true.
Widget Function(BuildContext) _deleteLead(String title, Future<bool> Function(BuildContext ctx) del, {String? message}) => (ctx) => ZButton(
  'Delete',
  size: 'sm',
  variant: BtnVariant.danger,
  onPressed: () async {
    if (await confirmSheet(ctx, title: title, message: message, confirmLabel: 'Delete', danger: true) && ctx.mounted && await del(ctx) && ctx.mounted) {
      Navigator.of(ctx).pop(true);
    }
  },
);

class GovernancePage extends StatefulWidget {
  const GovernancePage({super.key, this.tab});
  final String? tab; // ?tab=filings|tax|res|minutes|registers|contracts|docs
  @override
  State<GovernancePage> createState() => _GovernancePageState();
}

class _GovernancePageState extends State<GovernancePage> {
  late String? _tab = widget.tab;
  String? _rk;

  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/governance',
    load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/governance') as Map),
    builder: (context, d, reload) {
      final filings = List<Map>.from(d['filings'] ?? const []);
      final resolutions = List<Map>.from(d['resolutions'] ?? const []);
      final docs = List<Map>.from(d['docs'] ?? const []);
      final registers = Map<String, dynamic>.from(d['registers'] ?? const {});
      final defs = Map<String, dynamic>.from(d['defs'] ?? const {});
      final canFilings = d['canFilings'] == true, canRes = d['canRes'] == true;
      final today = '${d['today'] ?? ''}';
      final regKinds = _statutory.where(registers.containsKey).toList();
      final tabs = <(String, String)>[
        if (canFilings) ('filings', 'Deadlines'),
        if (registers.containsKey('tax')) ('tax', 'Tax'),
        if (canRes) ('res', 'Resolutions'),
        if (registers.containsKey('minutes')) ('minutes', 'Minutes'),
        if (regKinds.isNotEmpty) ('registers', 'Registers'),
        if (registers.containsKey('contracts')) ('contracts', 'Contracts and insurance'),
        if (canFilings) ('docs', 'Documents and licences'),
      ];
      final tab = tabs.any((t) => t.$1 == _tab) ? _tab! : (tabs.isEmpty ? '' : tabs.first.$1);
      final rk = regKinds.contains(_rk) ? _rk! : (regKinds.isEmpty ? null : regKinds.first);
      RegisterView reg(String k) => RegisterView(
        key: ValueKey(k),
        kind: k,
        def: Map<String, dynamic>.from(defs[k] ?? const {}),
        entries: List<Map>.from(registers[k] ?? const []),
        reload: reload,
      );
      return [
        const PageTitle('Governance', sub: 'Deadlines, tax, resolutions, minutes, the company registers and documents, in one place.'),
        Segmented(
          items: tabs,
          badges: {'filings': filings.where((f) => f['status'] != 'filed' && (f['state'] == 'overdue' || f['state'] == 'soon')).length},
          current: tab,
          onChanged: (t) => setState(() => _tab = t),
        ),
        if (const ['tax', 'minutes', 'contracts'].contains(tab)) reg(tab),
        if (tab == 'registers')
          gapCol([
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final k in regKinds)
                  ZButton(
                    '${(defs[k] as Map?)?['label'] ?? k}',
                    size: 'sm',
                    variant: rk == k ? BtnVariant.primary : BtnVariant.soft,
                    onPressed: () => setState(() => _rk = k),
                  ),
              ],
            ),
            if (!registers.containsKey('members'))
              mutedText(context, "The registers of members, directors and significant control are seen only by the company's directors."),
            if (rk != null) reg(rk),
          ]),
        if (tab == 'filings') ..._filings(context, filings, today, reload),
        if (tab == 'res') ..._resolutions(context, resolutions, today, reload),
        if (tab == 'docs') ..._docs(context, docs, reload),
      ];
    },
  );

  // ── Deadlines ──
  List<Widget> _filings(BuildContext context, List<Map> filings, String today, Future<void> Function() reload) => [
    _introBar(
      context,
      'Add each filing, remittance or renewal with its due date. You are reminded by notification and email '
      '30, 14, 7 and 1 days before, on the day, and weekly once overdue. Check the actual due dates with your lawyer or accountant.',
      ZButton('Add a deadline', icon: 'plus', size: 'sm', onPressed: () => _filing(context, null, reload)),
    ),
    DataCards<Map>(
      rows: filings,
      empty: const EmptyState(icon: 'calendar', title: 'No deadlines yet'),
      columns: [
        (
          label: 'Deadline',
          cell: (f) => GestureDetector(
            onTap: () => _filing(context, f, reload),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${f['title']}', style: const TextStyle(decoration: TextDecoration.underline)),
                Text(
                  '${f['kind'] ?? ''}${f['recurring'] != null && f['recurring'] != 'none' ? ' · repeats ${f['recurring']}' : ''}',
                  // The website's sub-line sits inside the underlined button, so it is underlined too.
                  style: T.xs.copyWith(color: C.of(context).muted, decoration: TextDecoration.underline, decorationColor: C.of(context).muted),
                ),
              ],
            ),
          ),
        ),
        (label: 'Due', cell: (f) => TwoLine('${f['dueDate']}', f['status'] != 'filed' ? '${f['dayLabel'] ?? ''}' : '')),
        (label: 'Status', cell: (f) => StatusPill('${f['stateLabel']}', tone: _fTone['${f['state']}'] ?? 'neutral')),
        (label: 'Reference', cell: (f) => Text('${f['reference'] ?? ''}')),
        (
          label: '',
          cell: (f) => f['status'] == 'filed'
              ? const SizedBox()
              : ZButton('Mark filed', size: 'sm', variant: BtnVariant.soft, onPressed: () => _filed(context, f, today, reload)),
        ),
      ],
    ),
  ];

  Future<void> _filing(BuildContext context, Map? f, Future<void> Function() reload) async {
    final form = RecordForm({
      'title': f?['title'] ?? '',
      'kind': f?['kind'] ?? _fKinds.first.value,
      'dueDate': f?['dueDate'] ?? '',
      'recurring': f?['recurring'] ?? 'none',
      'notes': f?['notes'] ?? '',
    });
    final ok = await actionDrawer(
      context,
      title: f?['id'] != null ? 'Edit deadline' : 'New deadline',
      submit: 'Save',
      ready: () => form.s('title').isNotEmpty && '${form.v['dueDate']}'.isNotEmpty,
      lead: f?['id'] == null
          ? null
          : _deleteLead(
              'Delete this deadline?',
              (ctx) async => await _call(ctx, '/api/admin/governance', {'action': 'filing.delete', 'id': f!['id']}, 'Deleted.') != null,
            ),
      run: (ctx) async =>
          await _call(ctx, '/api/admin/governance', {
            'action': 'filing.save',
            'id': ?f?['id'],
            'filing': {
              'title': form.s('title'),
              'kind': form.v['kind'],
              'dueDate': form.v['dueDate'],
              'recurring': form.v['recurring'] ?? 'none',
              'notes': form.s('notes'),
            },
          }, 'Saved.') !=
          null,
      body: (ctx, set) => gapCol([
        Field(
          label: 'What is it?',
          required: true,
          child: ZInput(controller: form.t('title'), onChanged: (_) => set(() {})),
        ),
        Field(
          label: 'Type',
          child: ZSelect(value: '${form.v['kind']}', title: 'Type', options: _fKinds, onChanged: (v) => set(() => form.v['kind'] = v)),
        ),
        Field(
          label: 'Due date',
          required: true,
          child: ZDatePicker(value: '${form.v['dueDate']}', onChanged: (v) => set(() => form.v['dueDate'] = v)),
        ),
        Field(
          label: 'Repeats',
          child: ZSelect(value: '${form.v['recurring']}', title: 'Repeats', options: _rec, onChanged: (v) => set(() => form.v['recurring'] = v)),
        ),
        Field(
          label: 'Notes',
          child: ZInput(controller: form.t('notes'), lines: 3),
        ),
      ]),
    );
    form.dispose();
    if (ok) await reload();
  }

  Future<void> _filed(BuildContext context, Map f, String today, Future<void> Function() reload) async {
    final form = RecordForm({'filedOn': today, 'reference': ''});
    final ok = await actionDrawer(
      context,
      title: 'Filed: ${f['title']}',
      submit: 'Mark as filed',
      run: (ctx) async =>
          await _call(ctx, '/api/admin/governance', {
            'action': 'filing.filed',
            'id': f['id'],
            'filedOn': form.v['filedOn'],
            'reference': form.s('reference'),
          }, 'Saved.') !=
          null,
      body: (ctx, set) => gapCol([
        Field(
          label: 'Filed on',
          child: ZDatePicker(value: '${form.v['filedOn']}', onChanged: (v) => set(() => form.v['filedOn'] = v)),
        ),
        Field(
          label: 'Reference or receipt number (optional)',
          child: ZInput(controller: form.t('reference')),
        ),
      ]),
    );
    form.dispose();
    if (ok) await reload();
  }

  // ── Resolutions ──
  List<Widget> _resolutions(BuildContext context, List<Map> list, String today, Future<void> Function() reload) => [
    _introBar(
      context,
      'A register of decisions taken by the directors or members. Once a resolution is marked passed or not '
      'passed it is locked. This is a record, not legal advice.',
      ZButton('New resolution', icon: 'plus', size: 'sm', onPressed: () => _resolution(context, null, today, reload)),
    ),
    DataCards<Map>(
      rows: list,
      empty: const EmptyState(icon: 'file', title: 'No resolutions recorded'),
      columns: [
        (label: 'No.', cell: (r) => Text('${r['number'] ?? ''}')),
        (label: 'Resolution', cell: (r) => LinkText('${r['title']}', align: TextAlign.left, onTap: () => _resolution(context, r, today, reload))),
        (label: 'By', cell: (r) => Text(_rTypes.where((t) => t.value == r['type']).firstOrNull?.label ?? '')),
        (label: 'Date', cell: (r) => Text('${r['date'] ?? ''}')),
        (
          label: 'Status',
          cell: (r) => StatusPill(
            _rStatus.where((s) => s.value == r['status']).firstOrNull?.label ?? '',
            tone: r['status'] == 'passed'
                ? 'success'
                : r['status'] == 'rejected'
                ? 'danger'
                : 'neutral',
          ),
        ),
      ],
    ),
  ];

  Future<void> _resolution(BuildContext context, Map? r, String today, Future<void> Function() reload) async {
    final locked = r?['id'] != null && r?['status'] != 'draft'; // passed or not passed: read only
    final form = RecordForm({
      'title': r?['title'] ?? '',
      'type': r?['type'] ?? 'board',
      'date': r?['date'] ?? today,
      'text': r?['text'] ?? '',
      'status': r?['status'] ?? 'draft',
      'signatories': r?['signatories'] ?? '',
      'notes': r?['notes'] ?? '',
    });
    final title = r?['number'] != null ? '${r!['number']}' : 'New resolution';
    Widget body(BuildContext ctx, StateSetter set) => gapCol([
      if (locked)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: toneColorsOf(ctx, 'info').$1, borderRadius: BorderRadius.circular(12)),
          child: Text('This resolution is locked.', style: T.sm.copyWith(color: toneColorsOf(ctx, 'info').$2)),
        ),
      Field(
        label: 'Title',
        required: true,
        child: ZInput(controller: form.t('title'), enabled: !locked, onChanged: (_) => set(() {})),
      ),
      Field(
        label: 'Passed by',
        child: ZSelect(
          value: '${form.v['type']}',
          title: 'Passed by',
          options: _rTypes,
          enabled: !locked,
          onChanged: (v) => set(() => form.v['type'] = v),
        ),
      ),
      Field(
        label: 'Date',
        child: ZDatePicker(value: '${form.v['date']}', enabled: !locked, onChanged: (v) => set(() => form.v['date'] = v)),
      ),
      Field(
        label: 'Resolution text',
        required: true,
        child: ZInput(controller: form.t('text'), lines: 8, enabled: !locked, onChanged: (_) => set(() {})),
      ),
      Field(
        label: 'Signed or voted by',
        child: ZInput(controller: form.t('signatories'), enabled: !locked),
      ),
      if (!locked)
        Field(
          label: 'Outcome',
          hint: 'Choose Passed or Not passed only when the decision is final.',
          child: ZSelect(value: '${form.v['status']}', title: 'Outcome', options: _rStatus, onChanged: (v) => set(() => form.v['status'] = v)),
        ),
    ]);
    if (locked) {
      await showZDrawer<void>(
        context,
        title: title,
        body: (ctx) => body(ctx, (fn) => fn()),
        footer: (ctx) => [ZButton('Close', size: 'sm', variant: BtnVariant.outline, onPressed: () => Navigator.of(ctx).pop())],
      );
      form.dispose();
      return;
    }
    final ok = await actionDrawer(
      context,
      title: title,
      submit: 'Save',
      ready: () => form.s('title').isNotEmpty && form.s('text').isNotEmpty,
      lead: r?['id'] == null
          ? null
          : _deleteLead(
              'Delete this draft?',
              (ctx) async => await _call(ctx, '/api/admin/governance', {'action': 'resolution.delete', 'id': r!['id']}, 'Deleted.') != null,
            ),
      run: (ctx) async {
        final st = '${form.v['status']}';
        if (st != 'draft' &&
            !await confirmSheet(
              ctx,
              title: 'Record as ${st == 'passed' ? 'passed' : 'not passed'}?',
              message: 'It is locked after this and cannot be edited.',
              confirmLabel: 'Record',
            )) {
          return false;
        }
        if (!ctx.mounted) return false;
        return await _call(ctx, '/api/admin/governance', {
              'action': 'resolution.save',
              'id': ?r?['id'],
              'res': {
                'title': form.s('title'),
                'type': form.v['type'],
                'date': form.v['date'],
                'text': form.s('text'),
                'status': st,
                'signatories': form.s('signatories'),
                'notes': form.s('notes'),
              },
            }, 'Resolution saved.') !=
            null;
      },
      body: body,
    );
    form.dispose();
    if (ok) await reload();
  }

  // ── Documents and licences ──
  List<Widget> _docs(BuildContext context, List<Map> docs, Future<void> Function() reload) {
    final c = C.of(context);
    return [
      _introBar(
        context,
        'Certificates, licences and agreements, with expiry reminders by notification and email (60, 30, 14 and 7 days before). Files are '
        'private to staff who manage governance.',
        ZButton('Add a document', icon: 'plus', size: 'sm', onPressed: () => _doc(context, null, reload)),
      ),
      if (docs.isEmpty)
        const EmptyState(icon: 'file', title: 'No documents yet')
      else
        gapCol([
          for (final d in docs)
            ZCard(
              padding: const EdgeInsets.all(20),
              child: gapCol([
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${d['title']}', style: T.lg.copyWith(color: c.fg)),
                          Text(
                            [d['kind'], d['number'], d['issuer']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
                            style: T.sm.copyWith(color: c.muted),
                          ),
                        ],
                      ),
                    ),
                    if (d['docState'] is Map) ...[
                      const SizedBox(width: 12),
                      StatusPill('${d['docState']['label']}', tone: '${d['docState']['tone']}'),
                    ],
                  ],
                ),
                for (final f in List<Map>.from(d['files'] ?? const []))
                  GestureDetector(
                    onTap: () => saveDownload(context, '/api/files/${f['id']}'),
                    child: Row(
                      children: [
                        ZIcon('download', size: 16, color: c.link),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '${f['name']}',
                            style: T.base.copyWith(color: c.link, decoration: TextDecoration.underline, decorationColor: c.link),
                          ),
                        ),
                      ],
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ZButton('Edit', size: 'sm', variant: BtnVariant.soft, onPressed: () => _doc(context, d, reload)),
                ),
              ], 8),
            ),
        ]),
    ];
  }

  Future<void> _doc(BuildContext context, Map? d, Future<void> Function() reload) async {
    final form = RecordForm({
      'title': d?['title'] ?? '',
      'kind': d?['kind'] ?? _dKinds.first.value,
      'number': d?['number'] ?? '',
      'issuer': d?['issuer'] ?? '',
      'issuedOn': d?['issuedOn'] ?? '',
      'expiresOn': d?['expiresOn'] ?? '',
      'notes': d?['notes'] ?? '',
    });
    String? id = d?['id'] as String?;
    var changed = false;
    StateSetter? setBody;
    final ok = await actionDrawer(
      context,
      title: id != null ? 'Edit document' : 'New document',
      submit: 'Save',
      ready: () => form.s('title').isNotEmpty,
      lead: id == null
          ? null
          : _deleteLead(
              'Delete this record?',
              message: 'Attached files stay in storage but are no longer listed.',
              (ctx) async => await _call(ctx, '/api/admin/governance', {'action': 'doc.delete', 'id': id}, 'Deleted.') != null,
            ),
      run: (ctx) async {
        final r = await _call(ctx, '/api/admin/governance', {
          'action': 'doc.save',
          'id': ?id,
          'doc': {
            'title': form.s('title'),
            'kind': form.v['kind'],
            'number': form.s('number'),
            'issuer': form.s('issuer'),
            'issuedOn': form.v['issuedOn'],
            'expiresOn': form.v['expiresOn'],
            'notes': form.s('notes'),
          },
        }, 'Saved.');
        if (r == null) return false;
        if (id == null && r['id'] != null) {
          // As on the website: a new record stays open so files can be attached to it.
          id = '${r['id']}';
          changed = true;
          setBody?.call(() {});
          return false;
        }
        return true;
      },
      body: (ctx, set) {
        setBody = set;
        return gapCol([
          Field(
            label: 'Title',
            required: true,
            child: ZInput(controller: form.t('title'), onChanged: (_) => set(() {})),
          ),
          Field(
            label: 'Type',
            child: ZSelect(value: '${form.v['kind']}', title: 'Type', options: _dKinds, onChanged: (v) => set(() => form.v['kind'] = v)),
          ),
          Field(
            label: 'Number',
            child: ZInput(controller: form.t('number')),
          ),
          Field(
            label: 'Issued by',
            child: ZInput(controller: form.t('issuer')),
          ),
          Field(
            label: 'Issued on',
            child: ZDatePicker(value: '${form.v['issuedOn']}', onChanged: (v) => set(() => form.v['issuedOn'] = v)),
          ),
          Field(
            label: 'Expires on',
            hint: 'Leave empty if it does not expire.',
            child: ZDatePicker(value: '${form.v['expiresOn']}', onChanged: (v) => set(() => form.v['expiresOn'] = v)),
          ),
          Field(
            label: 'Notes',
            child: ZInput(controller: form.t('notes'), lines: 2),
          ),
          if (id != null)
            RecordFiles(
              scope: 'document',
              id: id!,
              files: List.from(d?['files'] ?? const []),
              title: 'Files',
              label: 'Drop a file or tap to choose',
              hint: 'PDF or image',
              attach: (api, path, name) async {
                changed = true;
                return Map.from(await api.post('/api/admin/governance', {'action': 'doc.attach', 'id': id, 'path': path, 'name': name}) as Map);
              },
            )
          else
            mutedText(ctx, 'Save first, then you can attach files.'),
        ]);
      },
    );
    form.dispose();
    if (ok || changed) await reload();
  }
}

// ───────────────────────────── RegisterView.jsx ─────────────────────────────

String _grp(num v) {
  final s = (v % 1 == 0 ? v.toInt() : v).toString();
  final parts = s.split('.');
  return parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',') + (parts.length > 1 ? '.${parts[1]}' : '');
}

/// One company register: cards of entries and a form built from its definition (lib/core/registers.js, sent as `defs`).
class RegisterView extends StatelessWidget {
  const RegisterView({super.key, required this.kind, required this.def, required this.entries, required this.reload});
  final String kind;
  final Map<String, dynamic> def;
  final List<Map> entries;
  final Future<void> Function() reload;

  List<Map> get _fields => List<Map>.from(def['fields'] ?? const []);
  Map get _byKey => {for (final f in _fields) f['key']: f};

  String _show(Map? f, dynamic v) {
    if (v == null || '$v'.isEmpty) return '';
    if (f?['type'] == 'number') {
      final n = v is num ? v : num.tryParse('$v') ?? 0;
      return '${f?['label']}'.contains('₦') ? naira(n) : _grp(n);
    }
    return '$v';
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final cols = List<String>.from(def['columns'] ?? const []);
    return gapCol([
      _introBar(context, '${def['intro'] ?? ''}', Row(mainAxisSize: MainAxisSize.min, children: [
        ZButton('Add an entry', icon: 'plus', size: 'sm', onPressed: () => _edit(context, null)),
        if (entries.isNotEmpty) ...[
          const SizedBox(width: 8),
          paperRound(context, title: '${def['label'] ?? 'Register'}', href: '/api/papers/list/register?id=$kind'),
        ],
      ])),
      DataCards<Map>(
        rows: entries,
        empty: const EmptyState(icon: 'book', title: 'Nothing recorded yet'),
        columns: [
          for (final (i, k) in cols.indexed)
            (
              label: '${_byKey[k]?['label'] ?? k}'.replaceAll(RegExp(r' \(₦\)| \(%\)'), ''),
              cell: (e) => i == 0
                  ? GestureDetector(
                      onTap: () => _edit(context, e),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(_show(_byKey[k], e[k]), style: const TextStyle(decoration: TextDecoration.underline)),
                          if (e['ended'] == true) Text('ended', style: T.xs.copyWith(color: c.muted)),
                          if (e['expiry'] is Map) StatusPill('${e['expiry']['label']}', tone: '${e['expiry']['tone']}'),
                        ],
                      ),
                    )
                  : Text(_show(_byKey[k], e[k])),
            ),
        ],
      ),
    ]);
  }

  Future<void> _edit(BuildContext context, Map? e) async {
    final statutory = def['statutory'] == true;
    final form = RecordForm({for (final f in _fields) '${f['key']}': e?[f['key']] ?? ''});
    String? id = e?['id'] as String?;
    var changed = false, showHistory = false;
    StateSetter? setBody;
    final history = List<Map>.from(e?['history'] ?? const []);
    final label = '${def['label'] ?? kind}';
    final ok = await actionDrawer(
      context,
      title: id != null ? (('${e?[def['title']] ?? ''}').isEmpty ? label : '${e![def['title']]}') : 'New entry: $label',
      submit: 'Save',
      lead: id == null || statutory
          ? null
          : _deleteLead(
              'Delete this entry?',
              (ctx) async => await _call(ctx, '/api/admin/registers', {'action': 'delete', 'kind': kind, 'id': id}, 'Deleted.') != null,
            ),
      run: (ctx) async {
        final entry = <String, dynamic>{
          for (final f in _fields)
            '${f['key']}': f['type'] == 'number'
                ? (form.s('${f['key']}').trim().isEmpty ? '' : num.tryParse(form.s('${f['key']}').replaceAll(',', '').trim()) ?? form.s('${f['key']}'))
                : (f['type'] == 'date' || f['type'] == 'select')
                ? form.v['${f['key']}']
                : form.s('${f['key']}'),
        };
        final r = await _call(ctx, '/api/admin/registers', {'action': 'save', 'kind': kind, 'id': ?id, 'entry': entry}, 'Saved.');
        if (r == null) return false;
        if (id == null && r['id'] != null) {
          // As on the website: a new entry stays open so a signed copy can be attached.
          id = '${r['id']}';
          changed = true;
          setBody?.call(() {});
          return false;
        }
        return true;
      },
      body: (ctx, set) {
        setBody = set;
        final c = C.of(ctx);
        return gapCol([
          for (final f in _fields)
            Field(
              label: '${f['label']}',
              required: f['required'] == true,
              child: switch ('${f['type']}') {
                'textarea' => ZInput(controller: form.t('${f['key']}'), lines: (f['rows'] as num?)?.toInt() ?? 3),
                'date' => ZDatePicker(value: '${form.v['${f['key']}'] ?? ''}', onChanged: (v) => set(() => form.v['${f['key']}'] = v)),
                'select' => ZSelect(
                  value: '${form.v['${f['key']}'] ?? ''}',
                  title: '${f['label']}',
                  options: optsFrom(f['options']),
                  onChanged: (v) => set(() => form.v['${f['key']}'] = v),
                ),
                _ => ZInput(
                  controller: form.t('${f['key']}'),
                  hint: f['placeholder'] as String?,
                  money: f['type'] == 'number' && '${f['label']}'.contains('₦'),
                  keyboard: f['type'] == 'number' ? const TextInputType.numberWithOptions(decimal: true) : null,
                ),
              },
            ),
          if (statutory) mutedText(ctx, 'Entries in this register are never deleted. When something ends, fill in the end date.'),
          if (id != null)
            RecordFiles(
              scope: kind,
              id: id!,
              files: List.from(e?['files'] ?? const []),
              title: 'Supporting documents',
              label: 'Drop a file or tap to choose',
              hint: 'PDF or photo',
              attach: (api, path, name) async {
                changed = true;
                return Map.from(await api.post('/api/admin/registers', {'action': 'attach', 'kind': kind, 'id': id, 'path': path, 'name': name}) as Map);
              },
            )
          else
            mutedText(ctx, 'Save first, then you can attach a signed copy or certificate.'),
          if (history.isNotEmpty)
            gapCol([
              GestureDetector(
                onTap: () => set(() => showHistory = !showHistory),
                child: Text(
                  '${showHistory ? 'Hide' : 'Show'} earlier versions (${history.length})',
                  style: T.sm.copyWith(color: c.link, decoration: TextDecoration.underline, decorationColor: c.link),
                ),
              ),
              if (showHistory)
                for (final h in history.reversed)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(12)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Before the change by ${h['by']} on ${h['when'] ?? ''}', style: T.sm.copyWith(color: c.muted)),
                        for (final f in _fields)
                          if ((h['before'] as Map?)?[f['key']] != null && '${(h['before'] as Map)[f['key']]}'.isNotEmpty)
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(text: '${f['label']}: ', style: TextStyle(color: c.muted)),
                                  TextSpan(text: _show(f, (h['before'] as Map)[f['key']])),
                                ],
                              ),
                              style: T.sm.copyWith(color: c.fg),
                            ),
                      ],
                    ),
                  ),
            ], 8),
        ]);
      },
    );
    form.dispose();
    if (ok || changed) await reload();
  }
}
