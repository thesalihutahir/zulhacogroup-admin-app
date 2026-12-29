import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/sound.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'money_parts.dart' show AmountBox;
import 'page.dart';
import 'records.dart' show gapCol;
import 'take_payment.dart' show moneyText;

// Settings > Company details, Payments and invoices, Rules and limits (components/admin/settings/ on the website).
// Data: GET /api/app/settings. Each part saves only itself with POST /api/admin/settings; the rest stays as it is.

const _biz = 'Only the CEO or CFO can change this.';

String _s(Object? v) => v == null ? '' : '$v';
Map<String, dynamic> _map(Object? v) => Map<String, dynamic>.from(v as Map? ?? const {});

/// Text from a box to a number: "250,000" to 250000, empty to 0.
num _num(Object? v) => num.tryParse(_s(v).replaceAll(',', '').trim()) ?? 0;
String _upTo(Object? v) => _num(v) > 0 ? 'Up to ${naira(_num(v))}' : 'Nothing without asking';
List<String> _lines(Object? v) => [
      for (final x in _s(v).split('\n'))
        if (x.trim().isNotEmpty) x.trim(),
    ];
String _join(Object? list) => List.from(list as List? ?? const []).join('\n');

const _days = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
const _week = [1, 2, 3, 4, 5, 6, 0]; // Monday first
String _two(num n) => '$n'.padLeft(2, '0');
String _toT(num m) => '${_two(m ~/ 60)}:${_two(m % 60)}';
int _fromT(String t) {
  final p = t.split(':').map(int.parse).toList();
  return p[0] * 60 + p[1];
}

String _clock(num m) => '${m ~/ 60 % 12 == 0 ? 12 : m ~/ 60 % 12}:${_two(m % 60)} ${m % 1440 < 720 ? 'AM' : 'PM'}';

/// The working week in words (lib/core/hours-view.js): days in a row with the same hours share a line.
List<(String, String)> hoursRows(Map schedule) {
  final out = <(int, int, String)>[];
  for (final d in _week) {
    final w = schedule['$d'] as List?;
    final text = w == null ? 'Closed' : '${_clock(w[0] as num)} to ${_clock(w[1] as num)}';
    if (out.isNotEmpty && out.last.$3 == text) {
      out.last = (out.last.$1, d, text);
    } else {
      out.add((d, d, text));
    }
  }
  return [for (final (a, b, text) in out) (a == b ? _days[a] : '${_days[a]} to ${_days[b]}', text)];
}

/// One of the pages: the settings, loaded, under a title.
Widget _page(String path, String title, List<Widget> Function(Map s, bool biz, bool tech, List<Map> divisions, Future<void> Function() reload) parts) =>
    DataPage(
      path: path,
      gap: 0,
      load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/settings') as Map),
      builder: (context, d, reload) {
        final allow = _map(d['allow']);
        return [
          PageHeader(title: title),
          ...parts(_map(d['settings']), allow['biz'] == true, allow['tech'] == true, List<Map>.from(d['divisions'] ?? const []), reload),
        ];
      },
    );

/// One part: a heading, what is saved, and an Edit button that turns it into a form. [start] gives the form's values,
/// [fields] draws the boxes, [body] is what is sent. [locked]: the reason this person cannot change it.
class _Part extends StatefulWidget {
  const _Part(this.title,
      {required this.rows, required this.start, required this.fields, required this.body, required this.reload, this.locked = '', this.first = false});
  final String title, locked;
  final bool first;
  final List<(String, String)> rows;
  final Map<String, dynamic> Function() start;
  final List<Widget> Function(Map<String, dynamic> f, void Function(String k, Object? v) set) fields;
  final Map<String, dynamic> Function(Map<String, dynamic> f) body;
  final Future<void> Function() reload;
  @override
  State<_Part> createState() => _PartState();
}

class _PartState extends State<_Part> with AutomaticKeepAliveClientMixin {
  Map<String, dynamic>? _f; // the form while editing, otherwise null
  @override
  bool get wantKeepAlive => _f != null; // scrolling away does not lose what was typed
  bool _busy = false;

  Future<void> _save() async {
    setState(() => _busy = true);
    final ok = await act(context, () => ApiScope.read(context).post('/api/admin/settings', widget.body(_f!)), done: 'Saved.');
    if (ok) await widget.reload();
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) _open(null);
  }

  void _open(Map<String, dynamic>? f) {
    setState(() => _f = f);
    updateKeepAlive();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final f = _f, w = widget, muted = T.sm.copyWith(color: C.of(context).muted);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Head(w.title, top: w.first ? 0 : 22),
      ZCard(
        child: f == null
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (w.rows.isEmpty) Text('None yet', style: T.base.copyWith(color: C.of(context).muted)) else _Facts(w.rows),
                const SizedBox(height: 16),
                if (w.locked.isNotEmpty)
                  Text(w.locked, style: muted)
                else
                  Semantics(
                    label: w.title,
                    child: ZButton('Edit', icon: 'edit', size: 'sm', variant: BtnVariant.soft, onPressed: () => _open(w.start())),
                  ),
              ])
            : SoftFields(
                child: gapCol([
                  ...w.fields(f, (k, v) => setState(() => f[k] = v)),
                  Wrap(spacing: 10, runSpacing: 8, children: [
                    ZButton('Save', loading: _busy, onPressed: _busy ? null : _save),
                    ZButton('Cancel', variant: BtnVariant.ghost, onPressed: _busy ? null : () => _open(null)),
                  ]),
                ]),
              ),
      ),
    ]);
  }
}

/// What is saved, to read: label on the left, answer on the right (components/Facts.jsx).
class _Facts extends StatelessWidget {
  const _Facts(this.rows);
  final List<(String, String)> rows;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context), style = T.base.copyWith(fontSize: 15);
    return Column(children: [
      for (final (i, (k, v)) in rows.indexed)
        Container(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 14, bottom: i == rows.length - 1 ? 0 : 14),
          decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: c.line.withValues(alpha: .6)))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .42),
              child: Text(k, style: style.copyWith(color: c.muted)),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Text(v.isEmpty ? 'Not added' : v,
                  textAlign: TextAlign.right,
                  style: v.isEmpty ? style.copyWith(color: c.muted) : style.copyWith(fontWeight: FontWeight.w500, color: c.fg)),
            ),
          ]),
        ),
    ]);
  }
}

/// A text box for one value of the form.
class _Box extends StatefulWidget {
  const _Box(this.f, this.k, {this.label, this.place, this.hint, this.keyboard, this.lines = 1, this.money = false});
  final Map f;
  final String k;
  final String? label, place, hint;
  final TextInputType? keyboard;
  final bool money;
  final int lines;
  @override
  State<_Box> createState() => _BoxState();
}

class _BoxState extends State<_Box> {
  late final _t = TextEditingController(text: _s(widget.f[widget.k]));
  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Field(
        label: widget.label,
        hint: widget.hint,
        child: ZInput(
            controller: _t, hint: widget.place, lines: widget.lines, keyboard: widget.keyboard, money: widget.money, onChanged: (v) => widget.f[widget.k] = v),
      );
}

/// An amount of the form, in the money forms' big naira box.
class _MoneyBox extends StatefulWidget {
  const _MoneyBox(this.f, this.k, {required this.label, this.hint});
  final Map f;
  final String k, label;
  final String? hint;
  @override
  State<_MoneyBox> createState() => _MoneyBoxState();
}

class _MoneyBoxState extends State<_MoneyBox> {
  late final _t = TextEditingController(text: _s(widget.f[widget.k]));
  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Field(
        label: widget.label,
        hint: widget.hint,
        child: AmountBox(controller: _t, label: widget.label, onChanged: () => widget.f[widget.k] = _t.text),
      );
}

typedef _Switch = ({String title, String sub, bool on, bool off, Map<String, dynamic> Function(bool on) body});
_Switch _sw(String title, String sub, bool on, Map<String, dynamic> Function(bool on) body, {bool off = false}) =>
    (title: title, sub: sub, on: on, off: off, body: body);

/// Switches that save at once. `off`: cannot be on now.
class _Switches extends StatefulWidget {
  const _Switches(this.title, {required this.rows, required this.reload, this.locked = '', this.note = '', this.first = false});
  final String title, locked, note;
  final bool first;
  final List<_Switch> rows;
  final Future<void> Function() reload;
  @override
  State<_Switches> createState() => _SwitchesState();
}

class _SwitchesState extends State<_Switches> {
  final _mine = <String, bool>{}; // what was just flipped, until the page has the saved answer
  bool _busy = false;

  Future<void> _flip(_Switch r, bool on) async {
    setState(() => (_busy = true, _mine[r.title] = on));
    try {
      await ApiScope.read(context).post('/api/admin/settings', r.body(on));
      Sound.play('tap');
      await widget.reload();
    } catch (e) {
      Sound.play('error');
      if (mounted) toast(context, '$e', error: true);
    }
    if (mounted) setState(() => (_busy = false, _mine.remove(r.title)));
  }

  @override
  Widget build(BuildContext context) {
    final w = widget, under = w.locked.isNotEmpty ? w.locked : w.note;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Head(w.title, top: w.first ? 0 : 22),
      Items(children: [
        for (final r in w.rows)
          Item(
            title: r.title,
            sub: r.sub,
            trail: Semantics(
              label: r.title,
              child: ZSwitch(
                value: !r.off && (_mine[r.title] ?? r.on),
                onChanged: w.locked.isNotEmpty || _busy || r.off ? null : (v) => _flip(r, v),
              ),
            ),
          ),
      ]),
      if (under.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
          child: Text(under, style: T.sm.copyWith(color: C.of(context).muted)),
        ),
    ]);
  }
}

/// /admin/settings/company: how customers reach the company, and when it is open.
class CompanyDetailsPage extends StatelessWidget {
  const CompanyDetailsPage({super.key});
  @override
  Widget build(BuildContext context) => _page('/admin/settings/company', 'Company details', (s, biz, tech, divisions, reload) {
        final schedule = _map(s['schedule']);
        return [
          _Part(
            'Contacts',
            first: true,
            reload: reload,
            rows: [
              ('Phone', List.from(s['phones'] ?? const []).join(', ')),
              ('WhatsApp', _s(s['whatsapp'])),
              ('Email', _s(s['email'])),
              ('Address', _s(s['address'])),
            ],
            start: () => {'phones': _join(s['phones']), 'whatsapp': _s(s['whatsapp']), 'email': _s(s['email']), 'address': _s(s['address'])},
            body: (f) => {
              'phones': _lines(f['phones']),
              for (final k in const ['whatsapp', 'email', 'address']) k: _s(f[k]).trim(),
            },
            fields: (f, set) => [
              _Box(f, 'phones', label: 'Phone numbers (one per line)', lines: 2),
              _Box(f, 'whatsapp', label: 'WhatsApp', keyboard: TextInputType.phone),
              _Box(f, 'email', label: 'Email', keyboard: TextInputType.emailAddress),
              _Box(f, 'address', label: 'Address'),
            ],
          ),
          _Part(
            'Opening hours',
            reload: reload,
            rows: hoursRows(schedule),
            start: () => {for (var i = 0; i < 7; i++) '$i': schedule['$i'], 'hoursText': _join(s['hoursText'])},
            body: (f) => {
              'schedule': {for (var i = 0; i < 7; i++) '$i': f['$i']},
              'hoursText': _lines(f['hoursText']),
            },
            fields: (f, set) => [
              Column(children: [
                for (final (n, i) in _week.indexed) _Day(_days[i], f['$i'] as List?, line: n > 0, onChanged: (v) => set('$i', v)),
              ]),
              _Box(f, 'hoursText', label: 'Words shown on the website (one line each)', lines: 2),
            ],
          ),
        ];
      });
}

/// One day of the opening hours: a switch, and two times while it is on.
class _Day extends StatelessWidget {
  const _Day(this.name, this.w, {required this.onChanged, this.line = true});
  final String name;
  final List? w;
  final bool line;
  final ValueChanged<List<num>?> onChanged;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context), hours = w == null ? null : List<num>.from(w!);
    return Container(
      padding: EdgeInsets.only(top: line ? 12 : 0, bottom: 12),
      decoration: BoxDecoration(border: line ? Border(top: BorderSide(color: c.line.withValues(alpha: .6))) : null),
      child: Column(children: [
        Row(children: [
          Expanded(child: Text(name, style: T.base.copyWith(fontWeight: FontWeight.w500, color: c.fg))),
          Semantics(
            label: '$name open',
            child: ZSwitch(value: hours != null, onChanged: (on) => onChanged(on ? [540, 1020] : null)),
          ),
        ]),
        if (hours != null) ...[
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: ZTimePicker(placeholder: 'Opens', value: _toT(hours[0]), onChanged: (t) => onChanged([_fromT(t), hours[1]]))),
            const SizedBox(width: 10),
            Expanded(child: ZTimePicker(placeholder: 'Closes', value: _toT(hours[1]), onChanged: (t) => onChanged([hours[0], _fromT(t)]))),
          ]),
        ],
      ]),
    );
  }
}

/// /admin/settings/payments: how customers can pay online, and what an invoice shows.
class PaymentSettingsPage extends StatelessWidget {
  const PaymentSettingsPage({super.key});
  @override
  Widget build(BuildContext context) => _page('/admin/settings/payments', 'Payments and invoices', (s, biz, tech, divisions, reload) {
        final pay = _map(s['payments']), methods = _map(pay['methods']), codes = _map(pay['subaccounts']);
        final divided = pay['useSubaccounts'] == true, locked = biz ? '' : _biz;
        final banks = List<Map>.from(s['bankDetails'] ?? const []);
        _Switch way(String k, String title, [String sub = '', bool off = false]) =>
            _sw(title, sub, methods[k] == true, (on) => {'payments': {'methods': {k: on}}}, off: off);
        Map<String, dynamic> empty() => {'bank': '', 'accountName': '', 'accountNumber': ''};
        return [
          _Switches('Ways to pay online', first: true, locked: locked, reload: reload, rows: [
            // One number per customer cannot say which division it pays, so it is off while divisions have their own accounts.
            way('account', 'Own account number',
                divided ? 'Off while each division has its own account' : 'One for each customer. Paystack takes 1%, at most ₦300', divided),
            way('transfer', 'Bank transfer',
                methods['account'] == true && !divided ? 'Hidden on invoices: customers have their own number' : 'A one-time account number'),
            way('card', 'Debit card'),
            // Google Pay charges a card.
            way('googlePay', 'Google Pay', methods['card'] == true ? 'Switch it on in Paystack first' : 'Needs debit card on', methods['card'] != true),
            way('bank', 'OPay and other banks', 'Switch it on in Paystack first'),
            way('ussd', 'USSD', 'GTBank *737#'),
            _sw('Donations', 'Only after Paystack confirms', s['donationsEnabled'] == true, (on) => {'donationsEnabled': on}),
            _sw('A bank account for each division', 'Needs a Paystack subaccount for each', divided, (on) => {'payments': {'useSubaccounts': on}}),
          ]),
          if (divided)
            _Part(
              'Division accounts',
              locked: locked,
              reload: reload,
              rows: [
                for (final d in divisions) ('${d['name']}', _s(codes[d['slug']]).isEmpty ? 'Main account' : _s(codes[d['slug']])),
                ('Paystack fee paid by', pay['feeBearer'] == 'subaccount' ? 'The division' : 'The main account'),
              ],
              start: () => {...codes, 'feeBearer': pay['feeBearer'] ?? 'account'},
              body: (f) => {
                'payments': {
                  'feeBearer': f['feeBearer'],
                  'subaccounts': {
                    for (final e in f.entries)
                      if (e.key != 'feeBearer') e.key: _s(e.value).trim(),
                  },
                },
              },
              fields: (f, set) => [
                for (final d in divisions) _Box(f, '${d['slug']}', label: '${d['name']}', place: 'ACCT_xxxxxxxx'),
                Field(
                  label: 'Who pays the Paystack fee',
                  hint: 'An empty code uses the main account.',
                  child: ZSelect(
                    value: '${f['feeBearer']}',
                    title: 'Who pays the Paystack fee',
                    options: const [(value: 'account', label: 'The main account'), (value: 'subaccount', label: 'The division')],
                    onChanged: (v) => set('feeBearer', v),
                  ),
                ),
              ],
            ),
          _Part(
            'Bank accounts on invoices',
            locked: locked,
            reload: reload,
            rows: [
              for (final b in banks) (_s(b['bank']), [_s(b['accountNumber']), _s(b['accountName'])].where((x) => x.isNotEmpty).join(', ')),
            ],
            start: () => {
              'list': banks.isEmpty ? [empty()] : [for (final b in banks) Map<String, dynamic>.from(b)],
            },
            body: (f) => {
              'bankDetails': [
                for (final b in f['list'] as List)
                  if (_s(b['accountNumber']).trim().isNotEmpty)
                    {for (final k in const ['bank', 'accountName', 'accountNumber']) k: _s(b[k]).trim()},
              ],
            },
            fields: (f, set) {
              final list = List<Map<String, dynamic>>.from(f['list'] as List);
              return [
                for (final b in list)
                  KeyedSubtree(key: ObjectKey(b), child: gapCol([
                    _Box(b, 'bank', place: 'Bank'),
                    _Box(b, 'accountName', place: 'Account name'),
                    _Box(b, 'accountNumber', place: 'Account number', keyboard: TextInputType.number),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ZButton('Remove',
                          size: 'sm', variant: BtnVariant.ghost, onPressed: () => set('list', [for (final x in list) if (!identical(x, b)) x])),
                    ),
                    Divider(height: 1, color: C.of(context).line.withValues(alpha: .6)),
                  ], 10)),
                if (list.length < 5)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ZButton('Add an account',
                        icon: 'plus', size: 'sm', variant: BtnVariant.soft, onPressed: () => set('list', [...list, empty()])),
                  ),
              ];
            },
          ),
          _Part(
            'VAT and deposit',
            locked: locked,
            reload: reload,
            rows: [
              ('VAT', _num(s['vatRate']) > 0 ? '${s['vatRate']}%' : 'Not charged'),
              ('VAT number', _s(s['vatNumber'])),
              ('Usual deposit', _num(s['depositPercent']) > 0 ? '${s['depositPercent']}%' : 'None'),
            ],
            start: () => {
              'vatRate': _num(s['vatRate']) > 0 ? s['vatRate'] : '',
              'vatNumber': _s(s['vatNumber']),
              'depositPercent': _num(s['depositPercent']) > 0 ? s['depositPercent'] : '',
            },
            body: (f) => {
              'vatRate': _num(f['vatRate']),
              'vatNumber': _s(f['vatNumber']).trim(),
              'depositPercent': _num(f['depositPercent']) > 0 ? _num(f['depositPercent']) : null,
            },
            fields: (f, set) => [
              _Box(f, 'vatRate', label: 'VAT (%)', hint: 'Ask your accountant first. Empty: not charged.', keyboard: _decimal),
              _Box(f, 'vatNumber', label: 'VAT number'),
              _Box(f, 'depositPercent', label: 'Usual deposit (%)', keyboard: _decimal),
            ],
          ),
        ];
      });
}

const _decimal = TextInputType.numberWithOptions(decimal: true);
const _second = [
  (value: 'off', label: 'Each person chooses'),
  (value: 'executives', label: 'CEO, CFO and Super Admin must'),
  (value: 'all', label: 'Everyone must'),
];
const _parts = [
  ('finance', 'Invoices, ledger and reports'),
  ('expenses', 'Expenses'),
  ('payroll', 'Payroll'),
  ('inventory', 'Stock and suppliers'),
  ('people', 'Staff details'),
];

/// /admin/settings/rules: who may spend what, reply times, the second step, and the parts of the system in use.
class RuleSettingsPage extends StatelessWidget {
  const RuleSettingsPage({super.key});
  @override
  Widget build(BuildContext context) => _page('/admin/settings/rules', 'Rules and limits', (s, biz, tech, divisions, reload) {
        final l = _map(s['spendLimits']), modules = _map(s['modules']);
        const spend = ['staffUpTo', 'eitherDirectorUpTo', 'cfoUpTo'], reply = ['warnAfterMinutes', 'responseTargetMinutes'];
        final second = _s(s['require2fa'] ?? 'off');
        return [
          _Part(
            'Spending without asking',
            first: true,
            locked: biz ? '' : _biz,
            reload: reload,
            rows: [
              ('Staff', _upTo(l['staffUpTo'])),
              ('Either director', _upTo(l['eitherDirectorUpTo'])),
              ('CFO', _upTo(l['cfoUpTo'])),
              ('Above that', 'Both directors approve'),
            ],
            start: () => {for (final k in spend) k: l[k] ?? 0},
            body: (f) => {
              'spendLimits': {for (final k in spend) k: _num(f[k])},
            },
            fields: (f, set) => [
              _Box(f, 'staffUpTo', label: 'Staff, up to (₦)', hint: '0: a director approves everything.', money: true),
              _Box(f, 'eitherDirectorUpTo', label: 'Either director, up to (₦)', money: true),
              _Box(f, 'cfoUpTo', label: 'CFO, up to (₦)', money: true),
            ],
          ),
          // Not there while the website is older than this app.
          if (s.containsKey('lowMoneyBelow'))
            _Part(
              'Low money warning',
              locked: biz ? '' : _biz,
              reload: reload,
              rows: [('Warn when the total is under', _num(s['lowMoneyBelow']) > 0 ? naira(_num(s['lowMoneyBelow'])) : 'No warning')],
              start: () => {'lowMoneyBelow': _num(s['lowMoneyBelow']) > 0 ? moneyText(_num(s['lowMoneyBelow'])) : ''},
              body: (f) => {'lowMoneyBelow': _num(f['lowMoneyBelow'])},
              fields: (f, set) => [_MoneyBox(f, 'lowMoneyBelow', label: 'Warn when the total is under (₦)',
                  hint: 'All accounts and cash together. It shows on the Money and Home cards. Empty: no warning.')],
            ),
          _Switches('Price cuts', locked: biz ? '' : _biz, reload: reload, rows: [
            _sw('Directors can approve their own', 'Quotes they made below the list price', s['allowSelfApproval'] == true,
                (on) => {'allowSelfApproval': on}),
          ]),
          _Part(
            'Reply times',
            reload: reload,
            rows: [('Remind us after', '${s['warnAfterMinutes']} minutes'), ('Reply within', '${s['responseTargetMinutes']} minutes')],
            start: () => {for (final k in reply) k: s[k]},
            body: (f) => {for (final k in reply) k: _num(f[k])},
            fields: (f, set) => [
              _Box(f, 'warnAfterMinutes', label: 'Remind us after (minutes)', keyboard: TextInputType.number),
              _Box(f, 'responseTargetMinutes',
                  label: 'Reply within (minutes)', hint: 'Counted during opening hours only.', keyboard: TextInputType.number),
            ],
          ),
          // Not there while the website is older than this app.
          if (s.containsKey('mailCopies'))
            _Switches('Company email', locked: biz ? '' : _biz, reload: reload, rows: [
              _sw('Send copies to Gmail', 'For contact@, info@, accounts@ and the divisions. Staff emails never go to Gmail.',
                  s['mailCopies'] == true, (on) => {'mailCopies': on}),
            ]),
          // The technical account's own; nobody else could change them.
          if (tech) ...[
          _Part(
            'Second step at sign-in',
            reload: reload,
            rows: [('Who must use it', _second.where((o) => o.value == second).firstOrNull?.label ?? '')],
            start: () => {'require2fa': second},
            body: (f) => f,
            fields: (f, set) => [
              Field(
                label: 'Who must use it',
                hint: 'They set it up the next time they sign in.',
                child: ZSelect(value: '${f['require2fa']}', title: 'Who must use it', options: _second, onChanged: (v) => set('require2fa', v)),
              ),
            ],
          ),
          _Switches('Parts in use',
              note: 'Switching a part off hides it. Nothing is deleted.',
              reload: reload,
              rows: [
                for (final (k, title) in _parts) _sw(title, '', modules[k] != false, (on) => {'modules': {k: on}}),
              ]),
          ],
        ];
      });
}
