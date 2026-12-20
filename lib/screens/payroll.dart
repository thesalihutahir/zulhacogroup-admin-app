import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'books.dart' show saveDownload;
import 'page.dart';
import 'records.dart' show gapCol, mutedText, numOf;
import 'router.dart' show openHref;

// ───────────────────────────── shared (PayrollHome.jsx / RunView.jsx) ─────────────────────────────

const _runTone = {
  'draft': 'neutral',
  'pending_approval': 'warning',
  'approved': 'info',
  'paying': 'primary',
  'paid': 'success',
  'cancelled': 'danger',
};
const _runLabel = {
  'draft': 'Draft',
  'pending_approval': 'Awaiting approval',
  'approved': 'Approved',
  'paying': 'Paying',
  'paid': 'Paid',
  'cancelled': 'Cancelled',
};
const _lineTone = {'pending': 'neutral', 'queued': 'primary', 'paid': 'success', 'failed': 'danger', 'skipped': 'neutral'};
const _lineLabel = {'pending': 'To pay', 'queued': 'Sent to bank', 'paid': 'Paid', 'failed': 'Failed', 'skipped': 'Nothing to pay'};

/// Kobo as naira (the website's `naira(k(v))`).
String _k(dynamic kobo) => naira(((kobo as num?) ?? 0) / 100);

/// A number for a text box: "" for nothing, no ".0" on whole numbers.
String _box(dynamic v) {
  final n = v is num ? v : num.tryParse('${v ?? ''}');
  if (n == null) return '';
  return n == n.truncate() ? '${n.truncate()}' : '$n';
}

/// `rounded-2xl bg-{tone}-bg p-4 text-sm` (p-3 when [tight]).
Widget _note(BuildContext context, String text, String tone, {bool tight = false, double radius = 16}) {
  final (bg, fg) = toneColorsOf(context, tone);
  return Container(
    padding: EdgeInsets.all(tight ? 12 : 16),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(radius)),
    child: Text(text, style: T.sm.copyWith(color: fg)),
  );
}

/// `rounded-2xl bg-panel/50 p-3` box.
Widget _panel(BuildContext context, Widget child, {EdgeInsets padding = const EdgeInsets.all(12)}) => Container(
  padding: padding,
  decoration: BoxDecoration(color: C.of(context).panel.withValues(alpha: .5), borderRadius: BorderRadius.circular(16)),
  child: child,
);

/// `field-label`: the label above a group of boxes.
Widget _label(BuildContext context, String t) => Text(
  t,
  style: T.sm.copyWith(fontWeight: FontWeight.w500, color: C.of(context).fg),
);

/// Posts to a payroll endpoint and toasts the server's message (or [done]); returns the answer, or null when it failed.
Future<Map?> _post(BuildContext context, String path, Map<String, dynamic> body, [String done = 'Saved.']) async {
  try {
    final r = await ApiScope.read(context).post(path, body);
    final m = Map.from(r);
    if (context.mounted) toast(context, '${m['message'] ?? done}');
    return m;
  } catch (e) {
    if (context.mounted) toast(context, e.toString(), error: true);
    return null;
  }
}

// ───────────────────────────── /admin/payroll ─────────────────────────────

/// Payroll home: pay runs, staff pay profiles, rules. Data: GET /api/app/payroll (loadPayroll, as the website page).
class PayrollPage extends StatefulWidget {
  const PayrollPage({super.key, this.tab});
  final String? tab; // ?tab=profiles|rules opens that tab
  @override
  State<PayrollPage> createState() => _PayrollPageState();
}

class _Rule {
  _Rule(Map r)
    : id = '${r['id'] ?? 'r${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'}',
      label = TextEditingController(text: '${r['label'] ?? ''}'),
      value = TextEditingController(text: _box(r['value'])),
      kind = '${r['kind'] ?? 'percent'}',
      base = '${r['base'] ?? 'gross'}',
      side = '${r['side'] ?? 'employee'}',
      category = '${r['category'] ?? 'other'}',
      reducesTax = r['reducesTax'] == true;
  final String id;
  final TextEditingController label, value;
  String kind, base, side, category;
  bool reducesTax;
  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label.text,
    'kind': kind,
    'base': base,
    'value': numOf(value.text),
    'side': side,
    'category': category,
    'reducesTax': reducesTax,
  };
}

class _Band {
  _Band(Map b) : upTo = TextEditingController(text: b['upTo'] == null ? '' : _box(b['upTo'])), rate = TextEditingController(text: _box(b['rate']));
  final TextEditingController upTo, rate;
}

class _PayrollPageState extends State<PayrollPage> {
  late String _tab = widget.tab ?? 'runs';
  // Rules form (kept while the page is open, like the website's state).
  List<_Rule>? _rules;
  List<_Band> _bands = [];
  final _taxLabel = TextEditingController();
  String _approvals = '2';
  bool _saving = false;

  @override
  void dispose() {
    for (final r in _rules ?? <_Rule>[]) {
      r.label.dispose();
      r.value.dispose();
    }
    for (final b in _bands) {
      b.upTo.dispose();
      b.rate.dispose();
    }
    _taxLabel.dispose();
    super.dispose();
  }

  void _initRules(Map cfg) {
    if (_rules != null) return;
    _rules = [for (final r in List<Map>.from(cfg['deductions'] ?? const [])) _Rule(r)];
    _bands = [for (final b in List<Map>.from(cfg['taxBands'] ?? const [])) _Band(b)];
    _taxLabel.text = '${cfg['taxLabel'] ?? ''}';
    _approvals = '${cfg['approvalsRequired'] ?? 2}';
  }

  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/payroll',
    load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/payroll') as Map),
    builder: (context, d, reload) {
      final canPrepare = d['canPrepare'] == true, canApprove = d['canApprove'] == true;
      _initRules(Map.from(d['config'] ?? const {}));
      final tabs = [('runs', 'Pay runs'), if (canPrepare) ('profiles', 'Staff pay profiles'), if (canApprove) ('rules', 'Rules')];
      final tab = tabs.any((t) => t.$1 == _tab) ? _tab : 'runs';
      return [
        const PageTitle('Payroll', sub: 'Prepare, approve and pay salaries. Every step is recorded.'),
        Segmented(items: tabs, current: tab, onChanged: (t) => setState(() => _tab = t)),
        switch (tab) {
          'profiles' => _profiles(context, d, reload),
          'rules' => _rulesTab(context),
          _ => _runs(context, d, canPrepare),
        },
      ];
    },
  );

  // ───── Pay runs ─────

  Widget _runs(BuildContext context, Map d, bool canPrepare) => gapCol([
    if (canPrepare)
      Align(
        alignment: Alignment.centerRight,
        child: ZButton('New pay run', icon: 'plus', size: 'sm', onPressed: () => _newRun(context, d)),
      ),
    DataCards<Map>(
      rows: List<Map>.from(d['runs'] ?? const []),
      empty: const EmptyState(icon: 'wallet', title: 'No pay runs yet', body: 'Set up staff pay profiles, then create the first run.'),
      columns: [
        (label: 'Run', cell: (r) => LinkText('${r['label']}', onTap: () => openHref(context, '/admin/payroll/${r['id']}'))),
        (label: 'Staff', cell: (r) => Text('${r['count']}')),
        (label: 'Gross', cell: (r) => Text(_k(r['gross']))),
        (label: 'Net pay', cell: (r) => Text(_k(r['net']))),
        (label: 'Status', cell: (r) => StatusPill(_runLabel['${r['status']}'] ?? '${r['status']}', tone: _runTone['${r['status']}'] ?? 'neutral')),
      ],
    ),
  ], 16);

  Future<void> _newRun(BuildContext context, Map d) async {
    final months = optsFrom(d['months']);
    var month = '${d['currentMonth'] ?? months.firstOrNull?.value ?? ''}';
    String? id;
    final ok = await actionDrawer(
      context,
      title: 'New pay run',
      submit: 'Create run',
      run: (ctx) async {
        final r = await _post(ctx, '/api/admin/payroll', {'action': 'run.create', 'month': month}, 'Pay run created.');
        id = r?['id']?.toString();
        return r != null;
      },
      body: (ctx, set) => gapCol([
        Field(
          label: 'Month',
          child: ZSelect(value: month, title: 'Month', options: months, onChanged: (v) => set(() => month = v)),
        ),
        mutedText(ctx, 'Everyone with an active pay profile is added. You can adjust bonuses and deductions before submitting.'),
      ]),
    );
    if (ok && id != null && context.mounted) openHref(context, '/admin/payroll/$id');
  }

  // ───── Staff pay profiles ─────

  Widget _profiles(BuildContext context, Map d, Future<void> Function() reload) {
    final c = C.of(context);
    return gapCol([
      mutedText(
        context,
        'Monthly basic pay, allowances and bank details for each person. Bank details are visible only to people who prepare payroll.',
      ),
      for (final s in List<Map>.from(d['staff'] ?? const []))
        () {
          final p = s['profile'] is Map ? Map.from(s['profile']) : null;
          final bank = p?['bank'] is Map ? Map.from(p!['bank']) : null;
          final acct = '${bank?['accountNumber'] ?? ''}';
          final sub =
              '${((p?['basic'] as num?) ?? 0) != 0 ? '${naira(p!['basic'] as num)} basic' : 'No pay profile'}'
              '${acct.isNotEmpty ? ' · ${'${bank?['bankName'] ?? ''}'.isEmpty ? 'Bank' : bank!['bankName']} ••••${acct.substring(acct.length > 4 ? acct.length - 4 : 0)}' : ''}';
          return ZCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${s['name']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.base.copyWith(color: c.fg),
                      ),
                      Text(sub, style: T.sm.copyWith(color: c.muted)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                if (p?['active'] == false) ...[const StatusPill('Inactive', dot: false), const SizedBox(width: 8)],
                ZButton(p != null ? 'Edit' : 'Set up', size: 'sm', variant: BtnVariant.soft, onPressed: () => _profile(context, d, s, reload)),
              ],
            ),
          );
        }(),
    ], 12);
  }

  Future<void> _profile(BuildContext context, Map d, Map s, Future<void> Function() reload) async {
    final p = s['profile'] is Map ? Map.from(s['profile']) : <String, dynamic>{};
    final b = p['bank'] is Map ? Map.from(p['bank']) : <String, dynamic>{};
    final basic = TextEditingController(text: ((p['basic'] as num?) ?? 0) != 0 ? _box(p['basic']) : '');
    final allowances = [
      for (final a in List<Map>.from(p['allowances'] ?? const []))
        (label: TextEditingController(text: '${a['label'] ?? ''}'), amount: TextEditingController(text: _box(a['amount']))),
    ];
    final bankName = TextEditingController(text: '${b['bankName'] ?? ''}');
    final bankCode = TextEditingController(text: '${b['bankCode'] ?? ''}');
    final acct = TextEditingController(text: '${b['accountNumber'] ?? ''}');
    final acctName = TextEditingController(text: '${b['accountName'] ?? ''}');
    var costDivision = '${p['costDivision'] ?? ''}';
    var active = p['active'] != false;
    final paystack = d['paystack'] == true;
    List<Opt>? banks;
    var loadingBanks = false;
    final divisions = [
      (value: '', label: 'Their own division (automatic)'),
      for (final v in List<Map>.from(d['divisions'] ?? const [])) (value: '${v['slug']}', label: '${v['name']}'),
      (value: 'group', label: 'Group head office'),
    ];
    final ok = await actionDrawer(
      context,
      title: 'Pay profile: ${s['name']}',
      submit: 'Save',
      run: (ctx) async {
        final hasBank = acct.text.isNotEmpty || bankCode.text.isNotEmpty;
        return await _post(ctx, '/api/admin/payroll/profile', {
              'uid': s['uid'],
              'basic': numOf(basic.text),
              'allowances': [
                for (final a in allowances)
                  if (a.label.text.trim().isNotEmpty) {'label': a.label.text.trim(), 'amount': numOf(a.amount.text)},
              ],
              'active': active,
              'costDivision': costDivision.isEmpty ? null : costDivision,
              'bank': hasBank
                  ? {'bankCode': bankCode.text, 'bankName': bankName.text, 'accountNumber': acct.text, 'accountName': acctName.text}
                  : null,
            }, 'Profile saved.') !=
            null;
      },
      body: (ctx, set) {
        if (paystack && banks == null && !loadingBanks) {
          loadingBanks = true;
          ApiScope.read(ctx)
              .get('/api/admin/payroll/banks')
              .then((r) {
                final l = [for (final x in List<Map>.from((r as Map)['banks'] ?? const [])) (value: '${x['code']}', label: '${x['name']}')];
                set(() => banks = l);
              })
              .catchError((_) => set(() => banks = <Opt>[]));
        }
        final hasBanks = banks != null && banks!.isNotEmpty;
        return gapCol([
          Field(
            label: 'Monthly basic pay (₦)',
            child: ZInput(controller: basic, keyboard: const TextInputType.numberWithOptions(decimal: true)),
          ),
          gapCol([
            _label(ctx, 'Allowances (monthly)'),
            for (final (i, a) in allowances.indexed)
              gapCol([
                ZInput(controller: a.label, hint: 'e.g. Transport'),
                ZInput(controller: a.amount, hint: '₦', keyboard: const TextInputType.numberWithOptions(decimal: true)),
                ZButton(
                  '',
                  icon: 'trash',
                  size: 'sm',
                  block: true,
                  variant: BtnVariant.ghost,
                  onPressed: () => set(() {
                    final r = allowances.removeAt(i);
                    disposeLater([r.label, r.amount]);
                  }),
                ),
              ], 8),
            Align(
              alignment: Alignment.centerLeft,
              child: ZButton(
                'Add an allowance',
                icon: 'plus',
                size: 'sm',
                variant: BtnVariant.soft,
                onPressed: () => set(() => allowances.add((label: TextEditingController(), amount: TextEditingController()))),
              ),
            ),
          ], 8),
          _panel(
            ctx,
            gapCol([
              _label(ctx, 'Bank account'),
              if (hasBanks)
                ZSelect(
                  value: bankCode.text,
                  title: 'Bank',
                  placeholder: 'Choose the bank',
                  options: banks!,
                  onChanged: (v) => set(() {
                    bankCode.text = v;
                    bankName.text = banks!.where((x) => x.value == v).firstOrNull?.label ?? '';
                  }),
                )
              else ...[
                ZInput(controller: bankName, hint: 'Bank name'),
                ZInput(controller: bankCode, hint: 'Bank code', onChanged: (_) => set(() {})),
              ],
              ZInput(
                controller: acct,
                hint: '10-digit account number',
                keyboard: TextInputType.number,
                onChanged: (v) {
                  final clean = v.replaceAll(RegExp(r'\D'), '');
                  final cut = clean.length > 10 ? clean.substring(0, 10) : clean;
                  if (cut != v) {
                    acct.value = TextEditingValue(
                      text: cut,
                      selection: TextSelection.collapsed(offset: cut.length),
                    );
                  }
                  set(() {});
                },
              ),
              if (paystack)
                Align(
                  alignment: Alignment.centerLeft,
                  child: ZButton(
                    'Check account',
                    size: 'sm',
                    variant: BtnVariant.soft,
                    onPressed: acct.text.length != 10 || bankCode.text.isEmpty
                        ? null
                        : () async {
                            try {
                              final r = await ApiScope.read(ctx)
                                  .post('/api/admin/payroll/verify', {'accountNumber': acct.text, 'bankCode': bankCode.text});
                              final name = '${(r as Map)['accountName'] ?? ''}';
                              set(() => acctName.text = name);
                              if (ctx.mounted) toast(ctx, 'Account name: $name');
                            } catch (e) {
                              if (ctx.mounted) toast(ctx, e.toString(), error: true);
                            }
                          },
                  ),
                ),
              ZInput(controller: acctName, hint: 'Account name'),
            ], 12),
          ),
          Field(
            label: 'Charge salary cost to',
            child: ZSelect(
              value: costDivision,
              title: 'Division',
              placeholder: 'Their own division',
              options: divisions,
              onChanged: (v) => set(() => costDivision = v),
            ),
          ),
          ZSwitch(value: active, label: active ? 'Included in pay runs' : 'Not included in pay runs', onChanged: (v) => set(() => active = v)),
        ]);
      },
    );
    disposeLater([
      basic,
      bankName,
      bankCode,
      acct,
      acctName,
      for (final a in allowances) ...[a.label, a.amount],
    ]);
    if (ok) await reload();
  }

  // ───── Rules ─────

  Widget _rulesTab(BuildContext context) {
    final c = C.of(context);
    final rules = _rules ?? [];
    Widget card(List<Widget> children) => ZCard(child: gapCol(children, 12));
    return gapCol([
      _note(
        context,
        'No tax or pension rates are built into the system. Your accountant should supply the current rules, and you should check a test run against their own figures before paying anyone.',
        'warning',
      ),
      card([
        Text('Deductions and employer contributions', style: T.section.copyWith(color: c.ink)),
        for (final (i, r) in rules.indexed)
          _panel(
            context,
            gapCol([
              ZInput(controller: r.label, hint: 'Name (e.g. Pension)'),
              ZSelect(
                value: r.side,
                title: 'Who pays',
                options: const [(value: 'employee', label: 'Taken from the employee'), (value: 'employer', label: 'Paid by the company')],
                onChanged: (v) => setState(() => r.side = v),
              ),
              ZSelect(
                value: r.category,
                title: 'Type',
                options: const [(value: 'pension', label: 'Pension'), (value: 'tax', label: 'Tax'), (value: 'other', label: 'Other')],
                onChanged: (v) => setState(() => r.category = v),
              ),
              ZSelect(
                value: r.kind,
                title: 'Kind',
                options: const [(value: 'percent', label: 'Percent'), (value: 'fixed', label: 'Fixed amount (₦)')],
                onChanged: (v) => setState(() => r.kind = v),
              ),
              ZInput(controller: r.value, hint: r.kind == 'percent' ? '%' : '₦', keyboard: const TextInputType.numberWithOptions(decimal: true)),
              if (r.kind == 'percent')
                ZSelect(
                  value: r.base,
                  title: 'Of',
                  options: const [(value: 'gross', label: 'of gross pay'), (value: 'basic', label: 'of basic pay')],
                  onChanged: (v) => setState(() => r.base = v),
                ),
              ZButton(
                'Remove',
                size: 'sm',
                block: true,
                variant: BtnVariant.ghost,
                onPressed: () => setState(() {
                  rules.removeAt(i);
                  disposeLater([r.label, r.value]);
                }),
              ),
              if (r.side == 'employee')
                ZSwitch(value: r.reducesTax, label: 'Reduces taxable pay', onChanged: (v) => setState(() => r.reducesTax = v)),
            ], 12),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: ZButton(
            'Add a rule',
            icon: 'plus',
            size: 'sm',
            variant: BtnVariant.soft,
            onPressed: () => setState(() => rules.add(_Rule(const {}))),
          ),
        ),
      ]),
      card([
        Text('Income tax bands', style: T.section.copyWith(color: c.ink)),
        mutedText(context, 'Yearly bands, applied progressively. Leave “up to” empty for the last band. With no bands, no income tax is calculated.'),
        Field(
          label: 'Name on payslips',
          child: ZInput(controller: _taxLabel),
        ),
        for (final (i, b) in _bands.indexed)
          gapCol([
            ZInput(controller: b.upTo, hint: 'Up to (yearly ₦)', keyboard: const TextInputType.numberWithOptions(decimal: true)),
            ZInput(controller: b.rate, hint: 'Rate %', keyboard: const TextInputType.numberWithOptions(decimal: true)),
            ZButton(
              'Remove',
              size: 'sm',
              block: true,
              variant: BtnVariant.ghost,
              onPressed: () => setState(() {
                _bands.removeAt(i);
                disposeLater([b.upTo, b.rate]);
              }),
            ),
          ], 12),
        Align(
          alignment: Alignment.centerLeft,
          child: ZButton(
            'Add a band',
            icon: 'plus',
            size: 'sm',
            variant: BtnVariant.soft,
            onPressed: () => setState(() => _bands.add(_Band(const {}))),
          ),
        ),
      ]),
      ZCard(
        child: Field(
          label: 'Approvals needed before a run can be paid',
          hint: 'The person who prepared a run can never approve it.',
          child: ZSelect(
            value: _approvals,
            title: 'Approvals',
            options: const [(value: '1', label: 'One approval'), (value: '2', label: 'Two approvals'), (value: '3', label: 'Three approvals')],
            onChanged: (v) => setState(() => _approvals = v),
          ),
        ),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: ZButton('Save payroll rules', size: 'lg', loading: _saving, onPressed: () => _saveRules(context)),
      ),
    ], 20);
  }

  Future<void> _saveRules(BuildContext context) async {
    setState(() => _saving = true);
    await _post(context, '/api/admin/payroll/config', {
      'taxLabel': _taxLabel.text.isEmpty ? 'Income tax' : _taxLabel.text,
      'approvalsRequired': int.parse(_approvals),
      'deductions': [
        for (final r in _rules ?? <_Rule>[])
          if (r.label.text.isNotEmpty) r.toJson(),
      ],
      'taxBands': [
        for (final b in _bands)
          if (b.rate.text.isNotEmpty) {'upTo': b.upTo.text.isEmpty ? null : numOf(b.upTo.text), 'rate': numOf(b.rate.text)},
      ],
    }, 'Payroll rules saved.');
    if (mounted) setState(() => _saving = false);
  }
}

// ───────────────────────────── /admin/payroll/{id} ─────────────────────────────

/// One pay run (RunView.jsx). Data: GET /api/app/payroll/{id} (loadPayRun). Writes: POST /api/admin/payroll.
class PayRunPage extends StatelessWidget {
  const PayRunPage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/payroll',
    load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/payroll/$id') as Map),
    builder: (context, d, reload) {
      final c = C.of(context);
      final run = Map<String, dynamic>.from(d['run'] ?? const {});
      final status = '${run['status']}';
      final totals = Map.from(run['totals'] ?? const {});
      final canPrepare = d['canPrepare'] == true, canApprove = d['canApprove'] == true, canDisburse = d['canDisburse'] == true;
      final paystack = d['paystack'] == true;
      final approvals = List<Map>.from(run['approvals'] ?? const []);
      final mine = run['createdByUid'] == d['meUid'];
      final approved = approvals.any((a) => a['uid'] == d['meUid']);
      final lines = List<Map>.from(run['lines'] ?? const []);
      Future<Map?> call(BuildContext ctx, Map<String, dynamic> b, [String done = 'Saved.']) async {
        final r = await _post(ctx, '/api/admin/payroll', {'id': run['id'], ...b}, done);
        if (r != null) await reload();
        return r;
      }

      final cancel = ZButton('Cancel run', variant: BtnVariant.outline, onPressed: () => call(context, {'action': 'run.cancel'}, 'Run cancelled.'));
      final buttons = <Widget>[
        if (status == 'draft' && canPrepare) ...[
          ZButton(
            'Submit for approval',
            onPressed: () async {
              if (await confirmSheet(
                    context,
                    title: 'Submit for approval?',
                    message: 'You will not be able to change the figures after this.',
                    confirmLabel: 'Submit',
                  ) &&
                  context.mounted) {
                await call(context, {'action': 'run.submit'}, 'Submitted for approval.');
              }
            },
          ),
          cancel,
        ],
        if (status == 'pending_approval' && canApprove) ...[
          ZButton('Approve', icon: 'check', onPressed: mine || approved ? null : () => call(context, {'action': 'run.approve'})),
          if (mine || approved)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                mine ? 'You prepared this run, so another person must approve it.' : 'You have already approved.',
                style: T.sm.copyWith(color: c.muted),
              ),
            ),
        ],
        if (status == 'pending_approval' && canPrepare) cancel,
        if ((status == 'approved' || status == 'paying') && canDisburse) ...[
          if (paystack)
            ZButton(
              status == 'paying' ? 'Retry failed payments' : 'Pay with Paystack',
              icon: 'wallet',
              onPressed: () async {
                if (await confirmSheet(
                      context,
                      title: 'Pay ${_k(totals['net'])} through Paystack?',
                      message: 'Each person is paid to their saved bank account. Check the totals first. This cannot be undone.',
                      confirmLabel: 'Send payments',
                    ) &&
                    context.mounted) {
                  await call(context, {'action': 'run.disburse', 'method': 'paystack'});
                }
              },
            ),
          ZButton(
            'Mark all as paid',
            variant: BtnVariant.outline,
            onPressed: () async {
              final ref = await promptSheet(
                context,
                title: 'Mark everyone as paid?',
                message: 'Use this after you have paid with the bank file or another method.',
                label: 'Reference (optional)',
                confirmLabel: 'Mark as paid',
              );
              if (ref != null && context.mounted) await call(context, {'action': 'run.disburse', 'method': 'manual', 'reference': ref});
            },
          ),
        ],
        if ((status == 'approved' || status == 'paying' || status == 'paid') && (canDisburse || canApprove))
          ZButton(
            'Bank file (CSV)',
            icon: 'download',
            variant: BtnVariant.outline,
            onPressed: () => saveDownload(context, '/api/admin/payroll/${run['id']}/csv'),
          ),
      ];
      return [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: () => Navigator.of(context).canPop() ? Navigator.of(context).pop() : openHref(context, '/admin/payroll'),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ZIcon('left', size: 14, color: c.ink),
                    const SizedBox(width: 4),
                    Text('Payroll', style: T.sm.copyWith(color: c.ink)),
                  ],
                ),
              ),
            ),
            Text('${run['label']}', style: T.title.copyWith(color: c.ink)),
          ],
        ),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            StatusPill(_runLabel[status] ?? status, tone: _runTone[status] ?? 'neutral'),
            Text(
              'Prepared by ${run['createdBy'] ?? ''}${status == 'pending_approval' ? ' · approvals ${approvals.length} of ${d['required']}' : ''}',
              style: T.sm.copyWith(color: c.muted),
            ),
          ],
        ),
        gapCol([
          for (final (l, k) in [('Gross pay', 'gross'), ('Deductions', 'deductions'), ('Net pay', 'net'), ('Employer cost on top', 'employer')])
            ZCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l, style: T.sm.copyWith(color: c.muted)),
                  Text(_k(totals[k]), style: T.x2.copyWith(color: c.ink)),
                ],
              ),
            ),
        ], 16),
        if (buttons.isNotEmpty) Wrap(spacing: 12, runSpacing: 12, children: buttons),
        if ((status == 'approved' || status == 'paying') && !paystack)
          _note(context, 'Paystack is not connected, so use the bank file and then mark the run as paid.', 'info', tight: true),
        DataCards<Map>(
          rows: lines,
          columns: [
            (label: 'Staff', cell: (l) => LinkText('${l['name']}', onTap: () => _line(context, d, run, l, call))),
            (label: 'Charged to', cell: (l) => Text('${l['division'] ?? ''}')),
            (label: 'Gross', cell: (l) => Text(_k((l['calc'] as Map?)?['gross']))),
            (label: 'Deductions', cell: (l) => Text(_k((l['calc'] as Map?)?['totalDeductions']))),
            (label: 'Net', cell: (l) => Text(_k((l['calc'] as Map?)?['net']))),
            (
              label: 'Bank',
              cell: (l) {
                final b = l['bank'] is Map ? Map.from(l['bank']) : null;
                final n = '${b?['accountNumber'] ?? ''}';
                if (n.isEmpty) return Text('Missing', style: TextStyle(color: toneColorsOf(context, 'danger').$2));
                return Text('${'${b?['bankName'] ?? ''}'.isEmpty ? 'Bank' : b!['bankName']} ••••${n.substring(n.length > 4 ? n.length - 4 : 0)}');
              },
            ),
            (
              label: 'Payment',
              cell: (l) => StatusPill(_lineLabel['${l['payStatus']}'] ?? '${l['payStatus']}', tone: _lineTone['${l['payStatus']}'] ?? 'neutral'),
            ),
          ],
        ),
      ];
    },
  );

  /// The drawer for one person in the run: pay breakdown, adjustments (draft), mark paid (when paying).
  Future<void> _line(
    BuildContext context,
    Map d,
    Map run,
    Map l,
    Future<Map?> Function(BuildContext ctx, Map<String, dynamic> b, [String done]) call,
  ) async {
    final calc = Map.from(l['calc'] ?? const {});
    final draft = run['status'] == 'draft' && d['canPrepare'] == true;
    final adj = [
      for (final a in List<Map>.from(l['adjustments'] ?? const []))
        (
          label: TextEditingController(text: '${a['label'] ?? ''}'),
          amount: TextEditingController(text: _box(a['amount'])),
          kind: [a['kind'] == 'deduction' ? (a['type'] == 'advance' ? 'advance' : 'deduction') : 'earning'],
        ),
    ];
    final lines = List<Map>.from(run['lines'] ?? const []);
    await showZDrawer<void>(
      context,
      title: '${l['name']}',
      body: (ctx) {
        final c = C.of(ctx);
        Widget dl(List<Widget> rows) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: c.panel.withValues(alpha: .5), borderRadius: BorderRadius.circular(16)),
          child: Column(
            children: [
              for (final (i, r) in rows.indexed)
                Container(
                  decoration: BoxDecoration(
                    border: i == 0 ? null : Border(top: BorderSide(color: c.line)),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: r,
                ),
            ],
          ),
        );
        Widget row(String a, String b, {TextStyle? big}) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(a, style: T.sm.copyWith(color: c.fg)),
            ),
            const SizedBox(width: 12),
            Text(b, style: big ?? T.sm.copyWith(color: c.fg)),
          ],
        );
        final earnings = [
          ('Basic pay', calc['basic']),
          for (final a in List<Map>.from(l['allowances'] ?? const [])) ('${a['label']}', ((a['amount'] as num?) ?? 0) * 100),
          for (final a in List<Map>.from(l['adjustments'] ?? const []))
            if (a['kind'] == 'earning') ('${a['label']} (extra)', ((a['amount'] as num?) ?? 0) * 100),
        ];
        final deductions = List<Map>.from(calc['deductions'] ?? const []);
        final employer = List<Map>.from(calc['employer'] ?? const []);
        final canMarkPaid =
            (run['status'] == 'approved' || run['status'] == 'paying') &&
            d['canDisburse'] == true &&
            ['pending', 'failed', 'queued'].contains(l['payStatus']) &&
            ((calc['net'] as num?) ?? 0) > 0;
        return StatefulBuilder(
          builder: (ctx, set) => gapCol([
            dl([for (final (a, v) in earnings) row(a, _k(v)), row('Gross pay', _k(calc['gross']))]),
            dl([
              if (deductions.isEmpty) Text('No deductions.', style: T.sm.copyWith(color: c.muted)),
              for (final x in deductions) row('${x['label']}', '−${_k(x['amount'])}'),
              row('Net pay', _k(calc['net']), big: T.lg.copyWith(color: c.fg)),
            ]),
            if (employer.isNotEmpty)
              mutedText(ctx, 'Paid by the company on top: ${employer.map((e) => '${e['label']} ${_k(e['amount'])}').join(', ')}'),
            if (l['error'] != null) _note(ctx, '${l['error']}', 'danger', tight: true, radius: 12),
            if (draft)
              gapCol([
                _label(ctx, 'One-off adjustments this month'),
                for (final (i, a) in adj.indexed)
                  _panel(
                    ctx,
                    gapCol([
                      ZInput(controller: a.label, hint: 'e.g. Bonus'),
                      ZInput(controller: a.amount, hint: '₦', keyboard: const TextInputType.numberWithOptions(decimal: true)),
                      ZSelect(
                        value: a.kind[0],
                        title: 'Kind',
                        options: const [
                          (value: 'earning', label: 'Extra pay'),
                          (value: 'deduction', label: 'Deduction'),
                          (value: 'advance', label: 'Loan repayment'),
                        ],
                        onChanged: (v) => set(() => a.kind[0] = v),
                      ),
                      ZButton(
                        '',
                        icon: 'trash',
                        size: 'sm',
                        block: true,
                        variant: BtnVariant.ghost,
                        onPressed: () => set(() {
                          final r = adj.removeAt(i);
                          disposeLater([r.label, r.amount]);
                        }),
                      ),
                    ], 8),
                  ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ZButton(
                      'Add',
                      icon: 'plus',
                      size: 'sm',
                      variant: BtnVariant.soft,
                      onPressed: () => set(() => adj.add((label: TextEditingController(), amount: TextEditingController(), kind: ['earning']))),
                    ),
                    ZButton(
                      'Save adjustments',
                      size: 'sm',
                      onPressed: () async {
                        final r = await call(ctx, {
                          'action': 'run.adjust',
                          'uid': l['uid'],
                          'adjustments': [
                            for (final a in adj)
                              if (a.label.text.trim().isNotEmpty && numOf(a.amount.text) > 0)
                                {
                                  'label': a.label.text.trim(),
                                  'amount': numOf(a.amount.text),
                                  'kind': a.kind[0] == 'earning' ? 'earning' : 'deduction',
                                  if (a.kind[0] != 'earning') 'type': a.kind[0] == 'advance' ? 'advance' : 'other',
                                },
                          ],
                        }, 'Adjustments saved.');
                        if (r != null && ctx.mounted) Navigator.of(ctx).pop();
                      },
                    ),
                    ZButton(
                      'Remove from run',
                      size: 'sm',
                      variant: BtnVariant.ghost,
                      onPressed: lines.length < 2
                          ? null
                          : () async {
                              if (await confirmSheet(ctx, title: 'Remove ${l['name']} from this run?', confirmLabel: 'Remove', danger: true) &&
                                  ctx.mounted) {
                                final r = await call(ctx, {'action': 'run.remove', 'uid': l['uid']}, 'Removed from the run.');
                                if (r != null && ctx.mounted) Navigator.of(ctx).pop();
                              }
                            },
                    ),
                  ],
                ),
              ], 12),
            if (canMarkPaid)
              Align(
                alignment: Alignment.centerLeft,
                child: ZButton(
                  'Mark as paid manually',
                  size: 'sm',
                  variant: BtnVariant.outline,
                  onPressed: () async {
                    final ref = await promptSheet(
                      ctx,
                      title: 'Mark ${l['name']} as paid?',
                      label: 'Reference (optional)',
                      confirmLabel: 'Mark as paid',
                    );
                    if (ref != null && ctx.mounted) {
                      final r = await call(ctx, {'action': 'run.markPaid', 'uid': l['uid'], 'reference': ref}, 'Marked as paid.');
                      if (r != null && ctx.mounted) Navigator.of(ctx).pop();
                    }
                  },
                ),
              ),
          ], 20),
        );
      },
    );
    disposeLater([
      for (final a in adj) ...[a.label, a.amount],
    ]);
  }
}
