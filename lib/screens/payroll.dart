import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/paper_buttons.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'books.dart' show saveDownload;
import 'money_parts.dart';
import 'page.dart';
import 'records.dart' show gapCol, mutedText, numOf;
import 'router.dart' show openHref;
import 'take_payment.dart' show MoneyLines;

// ───────────────────────────── shared (PayrollHome.jsx / RunView.jsx) ─────────────────────────────

const _runTone = {
  'draft': 'neutral',
  'pending_approval': 'warning',
  'approved': 'info',
  'paying': 'warning',
  'paid': 'success',
  'cancelled': 'danger',
};
const _runLabel = {
  'draft': 'Draft',
  'pending_approval': 'Needs approval',
  'approved': 'To pay',
  'paying': 'Being paid',
  'paid': 'Paid',
  'cancelled': 'Cancelled',
};
const _state = {
  'draft': ('Not sent for approval yet', 'neutral'),
  'pending_approval': ('Waiting for approval', 'warning'),
  'approved': ('Approved, not paid yet', 'info'),
  'paying': ('Being paid', 'warning'),
  'paid': ('Paid', 'success'),
  'cancelled': ('Cancelled', 'neutral'),
};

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

/// Posts to a payroll endpoint, with the sound and the words for how it went; null when it was refused.
Future<Map?> _post(BuildContext context, String path, Map<String, dynamic> body, [String? done]) => send(context, path, body, done);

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
  String _approvals = '1';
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
    _approvals = '${cfg['approvalsRequired'] ?? 1}';
  }

  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/payroll',
    load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/payroll') as Map),
    builder: (context, d, reload) {
      final canPrepare = d['canPrepare'] == true, canApprove = d['canApprove'] == true;
      _initRules(Map.from(d['config'] ?? const {}));
      final tabs = [('runs', 'Months'), if (canPrepare) ('profiles', 'People'), if (canApprove) ('rules', 'Rules')];
      final tab = tabs.any((t) => t.$1 == _tab) ? _tab : 'runs';
      return [
        PageHeader(title: 'Payroll', actions: [
          if (canPrepare) ZButton('Prepare pay', icon: 'plus', onPressed: () => _newRun(context, d, reload)),
        ]),
        if (tabs.length > 1) Segmented(items: tabs, current: tab, onChanged: (t) => setState(() => _tab = t)),
        switch (tab) {
          'profiles' => _profiles(context, d, reload),
          'rules' => _rulesTab(context),
          _ => _runs(context, d, reload),
        },
      ];
    },
  );

  // ───── Pay runs ─────

  Widget _runs(BuildContext context, Map d, Future<void> Function() reload) {
    final runs = List<Map>.from(d['runs'] ?? const []);
    if (runs.isEmpty) {
      return const EmptyState(
          icon: 'wallet', title: 'Nobody has been paid here yet', body: 'Add each person’s pay and bank under People, then prepare the month.');
    }
    return Items(children: [
      for (final r in runs)
        Item(
          icon: 'wallet',
          title: '${r['title']}',
          sub: '${r['count']} ${r['count'] == 1 ? 'person' : 'people'}',
          value: _k(r['net']),
          status: _runLabel['${r['status']}'],
          statusTone: _runTone['${r['status']}'] ?? 'neutral',
          onTap: () async {
            await openHref(context, '/admin/payroll/${r['id']}');
            await reload();
          },
        ),
    ]);
  }

  Future<void> _newRun(BuildContext context, Map d, Future<void> Function() reload) async {
    final months = optsFrom(d['months']);
    var month = '${d['currentMonth'] ?? months.firstOrNull?.value ?? ''}';
    String? id;
    final ok = await actionDrawer(
      context,
      title: 'Prepare pay',
      submit: 'Prepare',
      run: (ctx) async {
        final r = await _post(ctx, '/api/admin/payroll', {'action': 'run.create', 'month': month}, 'Prepared. Check it, then ask for approval.');
        id = r?['id']?.toString();
        return r != null;
      },
      body: (ctx, set) => gapCol([
        Field(
          label: 'Month',
          child: ZSelect(value: month, title: 'Month', options: months, onChanged: (v) => set(() => month = v)),
        ),
        mutedText(ctx, 'Everyone with pay set up is added. You can change one person’s pay before asking for approval.'),
      ]),
    );
    if (ok && id != null && context.mounted) {
      await openHref(context, '/admin/payroll/$id');
      await reload();
    }
  }

  // ───── Staff pay profiles ─────

  Widget _profiles(BuildContext context, Map d, Future<void> Function() reload) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Items(children: [
          for (final s in List<Map>.from(d['staff'] ?? const []))
            () {
              final p = s['profile'] as Map?, bank = p?['bank'] as Map?, basic = (p?['basic'] as num?) ?? 0;
              final name = '${bank?['bankName'] ?? ''}';
              return Item(
                icon: 'user',
                title: '${s['name']}',
                sub: '${bank?['accountNumber'] ?? ''}'.isEmpty
                    ? 'No bank account yet'
                    : '${name.isEmpty ? 'Bank' : name}, ${bank!['confirmed'] == true ? 'name confirmed' : 'name not checked'}',
                value: basic > 0 ? naira(basic) : null,
                status: basic <= 0 ? 'Add pay' : (p?['active'] == false ? 'Not paid here' : null),
                statusTone: basic <= 0 ? 'warning' : 'neutral',
                onTap: () => _profile(context, d, s, reload),
              );
            }(),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
          child: Text('Only people who prepare payroll see these bank details.', style: T.sm.copyWith(fontSize: 13, color: C.of(context).muted)),
        ),
      ]);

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
      title: '${s['name']}’s pay',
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
                  search: true,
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
              mutedText(ctx, paystack ? 'The bank confirms the name when you save.' : 'The name is checked once Paystack is set up.'),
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
          label: 'How many people must approve pay',
          hint: 'The person who prepared it can never approve it.',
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

/// One month's pay (RunView.jsx, approved 27 Dec 2026): who gets what, a second person's yes with their code, then
/// Paystack pays each person once. Data: GET /api/app/payroll/{id}. Writes: POST /api/admin/payroll.
class PayRunPage extends StatefulWidget {
  const PayRunPage({super.key, required this.id});
  final String id;
  @override
  State<PayRunPage> createState() => _PayRunPageState();
}

class _PayRunPageState extends State<PayRunPage> {
  final _page = GlobalKey<DataPageState>();
  String _busy = '';

  Future<Map?> _call(BuildContext ctx, Map<String, dynamic> b, [String? done]) async {
    final r = await _post(ctx, '/api/admin/payroll', {'id': widget.id, ...b}, done);
    if (r != null) await _page.currentState?.reload();
    return r;
  }

  Future<void> _press(Map<String, dynamic> b, [String? done]) async {
    setState(() => _busy = '${b['action']}');
    await _call(context, b, done);
    if (mounted) setState(() => _busy = '');
  }

  // Approving and paying both need the second sign-in step, like any other money that leaves.
  Future<void> _withCode(Map d, {required bool pay}) async {
    final run = d['run'] as Map, hero = d['hero'] as Map, short = (hero['short'] as num?) ?? 0;
    final more = !pay && (run['approvals'] as List).length + 1 < ((d['required'] as num?) ?? 1);
    var said = '';
    final ok = await askCode(context,
        title: more ? 'Approve this pay?' : 'Pay ${naira(hero['amount'] as num?)} now?',
        text: d['paystack'] != true
            ? 'Payslips are made. Then Finance pays with the bank file.'
            : short > 0
                ? 'Paystack is short by ${naira(short)}, so nobody is paid until it is added.'
                : '${'${hero['label']}'.replaceFirst('To pay ', '')}, from Paystack. It cannot be called back.',
        label: 'Code from your authenticator app',
        action: pay ? 'Pay now' : 'Approve',
        run: (code) async => said =
            '${(await ApiScope.read(context).post('/api/admin/payroll', pay ? {'id': widget.id, 'action': 'run.disburse', 'method': 'paystack', 'code': code} : {'id': widget.id, 'action': 'run.approve', 'code': code}))['message'] ?? 'Saved.'}');
    if (!mounted) return;
    if (ok) toast(context, said);
    await _page.currentState?.reload();
  }

  Future<void> _sendBack(Map run) async {
    final note = await promptSheet(context, title: 'Send it back?', label: 'What should ${run['createdBy']} change?', confirmLabel: 'Send back');
    if (note != null && mounted) await _press({'action': 'run.return', 'note': note});
  }

  Future<void> _submit() async {
    if (await confirmSheet(context,
            title: 'Ask for approval?',
            message: 'Each account name is checked with the bank first. You can take it back until it is approved.',
            confirmLabel: 'Ask for approval') &&
        mounted) {
      await _press({'action': 'run.submit'}, 'Sent for approval.');
    }
  }

  Future<void> _cancel() async {
    if (await confirmSheet(context,
            title: 'Cancel this pay run?',
            message: 'Nobody is paid. You can prepare the month again.',
            confirmLabel: 'Cancel the run',
            cancelLabel: 'Keep it',
            danger: true) &&
        mounted) {
      await _press({'action': 'run.cancel'}, 'Cancelled. Nobody was paid.');
    }
  }

  Future<void> _byHand() async {
    final ref = await promptSheet(context,
        title: 'Mark everyone as paid?', message: 'Only after you have paid them another way.', label: 'Reference (optional)', confirmLabel: 'Mark as paid');
    if (ref != null && mounted) await _press({'action': 'run.disburse', 'method': 'manual', 'reference': ref});
  }

  static int _count(Map run, List<String> st) => List<Map>.from(run['lines'] ?? const [])
      .where((l) => st.contains(l['payStatus']) && (((l['calc'] as Map?)?['net'] as num?) ?? 0) > 0)
      .length;
  static bool _decides(Map d) {
    final run = d['run'] as Map;
    return run['status'] == 'pending_approval' &&
        d['canApprove'] == true &&
        run['createdByUid'] != d['meUid'] &&
        !List<Map>.from(run['approvals'] ?? const []).any((a) => a['uid'] == d['meUid']);
  }

  Widget? _foot(Map d) {
    final run = d['run'] as Map, status = '${run['status']}', hero = d['hero'] as Map;
    final released = status == 'approved' || status == 'paying', free = _busy.isEmpty, blocked = d['needsSecondStep'] == true;
    final toPay = _count(run, ['pending', 'failed']), withPaystack = _count(run, ['sending', 'queued']);
    final canPay = d['canDisburse'] == true || d['canApprove'] == true, paystack = d['paystack'] == true;
    if (_decides(d)) {
      return FootBar([
        ZButton('Send back', block: true, variant: BtnVariant.outline, loading: _busy == 'run.return', onPressed: free ? () => _sendBack(run) : null),
        ZButton('Approve', block: true, onPressed: free && !blocked ? () => _withCode(d, pay: false) : null),
      ]);
    }
    if (status == 'draft' && d['canPrepare'] == true) {
      return FootBar([
        ZButton('Cancel run', block: true, variant: BtnVariant.outline, loading: _busy == 'run.cancel', onPressed: free ? _cancel : null),
        ZButton('Ask for approval', block: true, loading: _busy == 'run.submit', onPressed: free ? _submit : null),
      ]);
    }
    if (status == 'pending_approval' && run['createdByUid'] == d['meUid']) {
      return FootBar([
        ZButton('Take it back',
            block: true, variant: BtnVariant.outline, loading: _busy == 'run.return', onPressed: free ? () => _press({'action': 'run.return'}) : null),
      ]);
    }
    if (released && paystack && toPay > 0 && canPay) {
      return FootBar([
        ZButton(_count(run, ['failed']) > 0 ? 'Try the failed ones again' : 'Pay now',
            block: true, onPressed: free && !blocked && ((hero['short'] as num?) ?? 0) <= 0 ? () => _withCode(d, pay: true) : null),
      ]);
    }
    if (released && paystack && withPaystack > 0 && d['canDisburse'] == true) {
      return FootBar([
        ZButton('Check again',
            icon: 'refresh', block: true, variant: BtnVariant.outline, loading: _busy == 'run.check', onPressed: free ? () => _press({'action': 'run.check'}) : null),
      ]);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => DataPage(
    key: _page,
    path: '/admin/payroll/run',
    load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/payroll/${widget.id}') as Map),
    foot: (context, d, _) => _foot(d),
    builder: (context, d, _) {
      final run = Map<String, dynamic>.from(d['run'] ?? const {}), hero = d['hero'] as Map, status = '${run['status']}';
      final totals = Map.from(run['totals'] ?? const {}), waits = status == 'pending_approval', decides = _decides(d);
      final released = status == 'approved' || status == 'paying', paystack = d['paystack'] == true, required = ((d['required'] as num?) ?? 1).toInt();
      final toPay = _count(run, ['pending', 'failed']);
      final (word, tone) = _state[status] ?? _state['draft']!;
      final deductions = (totals['deductions'] as num?) ?? 0, employer = (totals['employer'] as num?) ?? 0;
      return [
        PageHeader(title: '${d['title']}', sub: 'Prepared by ${run['createdBy'] ?? ''}'),
        HeroCard(label: '${hero['label']}', amount: hero['amount'] as num?, note: hero['note'] as String?),
        if (!waits && status != 'paid') Align(alignment: Alignment.centerLeft, child: StatusPill(word, tone: tone)),
        if (status == 'draft' && '${d['returnNote'] ?? ''}'.isNotEmpty) WarnCard('Sent back. ${d['returnNote']}'),
        Items(children: [
          for (final r in List<Map>.from(d['rows'] ?? const []))
            Item(
              icon: 'user',
              title: '${r['name']}',
              sub: '${r['sub']}',
              value: naira(r['net'] as num?),
              status: r['status'] as String?,
              statusTone: '${r['tone'] ?? 'neutral'}',
              onTap: () {
                final l = List<Map>.from(run['lines'] ?? const []).where((x) => x['uid'] == r['uid']).firstOrNull;
                if (l != null) _line(context, d, run, l);
              },
            ),
        ]),
        if (deductions != 0 || employer != 0)
          linesCard(MoneyLines([
            ('Pay before deductions', _k(totals['gross']), false),
            ('Deductions', _k(deductions), false),
            if (employer != 0) ('The company pays on top', _k(employer), false),
          ])),
        if (waits && !decides) ...[
          if (required > 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text('${(run['approvals'] as List? ?? const []).length} of $required approvals so far.',
                  style: T.sm.copyWith(fontSize: 13, color: C.of(context).muted)),
            ),
          ApproverCard(
              names: List<String>.from(d['approvers'] ?? const []), note: 'Nobody is paid before that', nobody: 'Nobody else can approve pay yet.'),
        ],
        if (released && !paystack)
          const WarnCard('Paystack is not set up to send money yet. Pay with the bank file, then mark the run as paid.'),
        if (d['needsSecondStep'] == true && (decides || (released && paystack && toPay > 0)))
          WarnCard('Before you can approve or pay, turn on your second sign-in step.', link: 'Turn it on', onLink: () async {
            await openHref(context, '/admin/security');
            await _page.currentState?.reload();
          }),
        if (status != 'paid' && status != 'cancelled')
          const Hint('Each person is paid once. If one payment is slow, it is checked with Paystack before anyone can try again.', icon: 'shield'),
        if (status != 'cancelled' && List.from(d['rows'] ?? const []).isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: ZButton('Save or print the pay run',
                size: 'sm',
                icon: 'download',
                variant: BtnVariant.outline,
                onPressed: () => paperSheet(context, title: '${run['label'] ?? d['title']}', href: '/api/papers/list/payrun?id=${widget.id}')),
          ),
        if (released && (d['canDisburse'] == true || d['canApprove'] == true))
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Head('Another way', top: 10),
            Items(children: [
              Item(
                icon: 'file',
                title: 'Bank file',
                sub: 'Names, accounts and amounts, to pay from the bank’s own app',
                onTap: () => saveDownload(context, '/api/admin/payroll/${widget.id}/csv'),
              ),
              if (d['canDisburse'] == true && toPay > 0)
                Item(icon: 'check', title: 'Mark everyone as paid', sub: 'After paying them another way', onTap: _byHand),
            ]),
          ]),
      ];
    },
  );

  /// The drawer for one person in the run: pay breakdown, adjustments (draft), mark paid (when paying).
  Future<void> _line(
    BuildContext context,
    Map d,
    Map run,
    Map l,
  ) async {
    final call = _call;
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
        final bank = l['bank'] as Map?;
        final employer = List<Map>.from(calc['employer'] ?? const []);
        final canMarkPaid =
            (run['status'] == 'approved' || run['status'] == 'paying') &&
            d['canDisburse'] == true &&
            ['pending', 'failed'].contains(l['payStatus']) &&
            ((calc['net'] as num?) ?? 0) > 0;
        return StatefulBuilder(
          builder: (ctx, set) => gapCol([
            MoneyLines([
              ('Basic pay', _k(calc['basic']), false),
              for (final a in List<Map>.from(l['allowances'] ?? const [])) ('${a['label']}', naira(a['amount'] as num?), false),
              for (final a in List<Map>.from(l['adjustments'] ?? const []))
                if (a['kind'] == 'earning') ('${a['label']} (extra)', naira(a['amount'] as num?), false),
              for (final x in List<Map>.from(calc['deductions'] ?? const [])) ('${x['label']}', '−${_k(x['amount'])}', false),
              ('They receive', _k(calc['net']), false),
              if ('${bank?['accountNumber'] ?? ''}'.isNotEmpty) ...[
                ('Account', '${bank!['bankName'] ?? 'Bank'}, ${bank['accountNumber']}', false),
                if ('${bank['accountName'] ?? ''}'.isNotEmpty) ('Name at the bank', '${bank['accountName']}', false),
              ],
            ]),
            if (employer.isNotEmpty)
              mutedText(ctx, 'The company pays on top: ${employer.map((e) => '${e['label']} ${_k(e['amount'])}').join(', ')}'),
            if (l['error'] != null) _note(ctx, '${l['error']}', 'danger', tight: true, radius: 12),
            if (draft)
              gapCol([
                _label(ctx, 'Only this month'),
                for (final (i, a) in adj.indexed)
                  _panel(
                    ctx,
                    gapCol([
                      ZInput(controller: a.label, hint: 'Bonus'),
                      ZInput(controller: a.amount, hint: '₦', keyboard: const TextInputType.numberWithOptions(decimal: true)),
                      ZSelect(
                        value: a.kind[0],
                        title: 'Kind',
                        options: const [
                          (value: 'earning', label: 'Extra pay'),
                          (value: 'deduction', label: 'Take off'),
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
                      'Save',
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
                        }, 'Saved.');
                        if (r != null && ctx.mounted) Navigator.of(ctx).pop();
                      },
                    ),
                    ZButton(
                      'Leave out this month',
                      size: 'sm',
                      variant: BtnVariant.ghost,
                      onPressed: lines.length < 2
                          ? null
                          : () async {
                              if (await confirmSheet(ctx, title: 'Leave ${l['name']} out this month?', confirmLabel: 'Leave out', danger: true) &&
                                  ctx.mounted) {
                                final r = await call(ctx, {'action': 'run.remove', 'uid': l['uid']}, 'Left out of this month.');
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
                  'Mark as paid another way',
                  size: 'sm',
                  variant: BtnVariant.outline,
                  onPressed: () async {
                    final ref = await promptSheet(
                      ctx,
                      title: 'Mark ${l['name']} as paid?',
                      message: 'Only after you have paid them another way.',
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
