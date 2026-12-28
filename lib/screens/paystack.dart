// Paystack: its live balance, what came in, what was sent out and what it paid to the bank; refunds; and sending money
// (components/admin/money on the website, approved 27 Dec 2026). No money moves until a second person
// approves, or the CEO or CFO proves it is them (send_check.dart).
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/config.dart';
import '../core/format.dart';
import '../core/sound.dart';
import '../core/spend.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/paper_buttons.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'money_parts.dart';
import 'page.dart';
import 'router.dart';
import 'send_check.dart';
import 'take_payment.dart' show Choice, ErrorBox, MoneyLines, moneyOf, moneyText;

Future<Map<String, dynamic>> _get(BuildContext c, String path, [Map<String, String>? q]) async =>
    Map<String, dynamic>.from(await ApiScope.read(c).get(path, q) as Map);

const _empty = {
  'in': ('No online payments yet', 'What customers pay on the website shows here.'),
  'out': ('Nothing sent out yet', 'Money sent from Paystack shows here, with what became of it.'),
  'bank': ('Nothing paid to the bank yet', 'Paystack pays our balance into the bank. Each payout shows here.'),
};

/// /admin/finance/payments: the Paystack page.
class PaystackPage extends StatefulWidget {
  const PaystackPage({super.key});
  @override
  State<PaystackPage> createState() => _PaystackPageState();
}

class _PaystackPageState extends State<PaystackPage> {
  String _tab = '', _email = '';
  bool _again = false;

  Future<void> _refresh(Future<void> Function() reload) async {
    setState(() => _again = true);
    await reload();
    if (mounted) setState(() => _again = false);
  }

  Future<void> _open(Map r, Future<void> Function() reload) async {
    final actions = List<Map>.from(r['actions'] ?? const [])..sort((a, b) => (a['main'] == true ? 1 : 0) - (b['main'] == true ? 1 : 0));
    final done = await workDrawer<Object>(
      context,
      title: '${r['title']}',
      body: (_, _) => [
        if ('${r['value'] ?? ''}'.isNotEmpty) BigFigure('${r['value']}'),
        MoneyLines([
          for (final l in List<List>.from(r['lines'] ?? const []))
            if ('${l[1] ?? ''}'.isNotEmpty)
              ('${l[0]}', l[0] == 'Status' ? StatusPill('${l[1]}', tone: '${r['statusTone'] ?? 'neutral'}') : '${l[1]}', false),
        ]),
        if ('${r['note'] ?? ''}'.isNotEmpty) Hint('${r['note']}'),
      ],
      foot: (ctx, w) => [
        for (final a in actions)
          ZButton('${a['label']}',
              block: true,
              variant: a['main'] == true ? BtnVariant.primary : BtnVariant.outline,
              onPressed: w.busy
                  ? null
                  : () => a['href'] != null
                      ? Navigator.of(ctx).pop('${a['href']}')
                      : a['prove'] != null
                          ? Navigator.of(ctx).pop(a)
                          : _act(ctx, w, a)),
      ],
    );
    if (!mounted) return;
    if (done is String) await openHref(context, done);
    if (done is Map) await _prove(done);
    if (done != null) await reload();
  }

  /// The CEO's or CFO's own refund, asked for earlier: they prove it is them.
  Future<void> _prove(Map a) async {
    final ask = a['prove'] as Map;
    String said = '';
    await proveAndSend(context,
        title: '${ask['title']}',
        text: '${ask['text']}',
        email: _email,
        action: '${a['label']}',
        run: (proof) async =>
            said = '${(await ApiScope.read(context).post('/api/admin/payments', {...a['body'] as Map, ...proof}))['message'] ?? ''}');
    if (mounted && said.isNotEmpty) toast(context, said);
  }

  Future<void> _act(BuildContext ctx, Work w, Map a) async {
    final confirm = a['confirm'] as Map?, ask = a['ask'] as Map?;
    if (confirm != null &&
        !await confirmSheet(ctx,
            title: '${confirm['title']}', message: confirm['message'] as String?, confirmLabel: '${confirm['label'] ?? 'Confirm'}', danger: confirm['danger'] == true)) {
      return;
    }
    final body = Map<String, dynamic>.from(a['body'] as Map);
    if (ask != null) {
      if (!ctx.mounted) return;
      final said = await promptSheet(ctx, title: '${ask['title']}', label: '${ask['label']}', confirmLabel: 'Save');
      if ((said ?? '').isEmpty) return;
      body['${ask['key']}'] = said;
    }
    if (!ctx.mounted) return;
    final r = await w.hold(() => send(ctx, '/api/admin/payments', body));
    if (r != null && ctx.mounted) Navigator.of(ctx).pop(true);
  }

  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/finance/payments',
        gap: 0,
        load: (ctx) => _get(ctx, '/api/app/finance/payments'),
        builder: (context, d, reload) {
          final c = C.of(context);
          _email = '${d['email'] ?? ''}';
          final balance = d['balance'] as Map?, problem = '${balance?['error'] ?? ''}';
          final tabs = List<Map>.from(d['tabs'] ?? const []), needs = List<Map>.from(d['needs'] ?? const []);
          final now = tabs.where((t) => t['id'] == _tab).firstOrNull ?? tabs.first;
          final rows = List<Map>.from(now['rows'] ?? const []), failed = now['failed'] == true, incoming = now['id'] == 'in';
          final small = T.sm.copyWith(fontSize: 13, color: c.onHeroSoft);
          Future<void> go(String href) async {
            await openHref(context, href);
            await reload();
          }

          Widget row(Map r) => Item(
                icon: '${r['icon']}',
                tone: r['tone'] as String?,
                title: '${r['title']}',
                sub: '${r['sub'] ?? ''}',
                value: r['value'] as String?,
                status: r['status'] as String?,
                statusTone: '${r['statusTone'] ?? 'neutral'}',
                onTap: () => r['href'] != null ? go('${r['href']}') : _open(r, reload),
              );
          return [
            const PageHeader(title: 'Paystack'),
            if (d['paystackOn'] != true)
              const Padding(
                  padding: EdgeInsets.only(bottom: 12), child: WarnCard('Paystack is not connected yet. Its key goes in the hosting settings.'))
            else if (balance != null)
              HeroCard(
                label: 'Available now',
                amount: problem.isEmpty ? balance['amount'] as num? : null,
                blank: problem.isNotEmpty,
                buttons: [
                  if (d['canSend'] == true) HeroButton('Send money', icon: 'arrow-out', main: true, onTap: () => go('/admin/money/send')),
                  if (d['canRefund'] == true) HeroButton('Refund', icon: 'refresh', main: d['canSend'] != true, onTap: () => go('/admin/money/refund')),
                ],
                child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 2, children: [
                  Text(problem.isEmpty ? 'Updated ${balance['when']}' : problem, style: small),
                  Semantics(
                    button: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: _again ? null : () => _refresh(reload),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (_again)
                            SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: c.onHero))
                          else
                            ZIcon('refresh', size: 15, color: c.onHero),
                          const SizedBox(width: 6),
                          Text('Refresh', style: small.copyWith(fontWeight: FontWeight.w600, color: c.onHero)),
                        ]),
                      ),
                    ),
                  ),
                ]),
              ),
            if (d['test'] == true)
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 12, 4, 0),
                child: Align(alignment: Alignment.centerLeft, child: StatusPill('Test mode: no real money moves', tone: 'warning', dot: false)),
              ),
            if (needs.isNotEmpty) ...[const Head('Needs you'), Items(children: [for (final r in needs) row(r)])],
            const SizedBox(height: 12),
            if (tabs.length > 1)
              Choice(
                onCard: true,
                label: 'What to show',
                value: '${now['id']}',
                onChanged: (v) => setState(() => _tab = v),
                options: [for (final t in tabs) (value: '${t['id']}', label: '${t['label']}')],
              ),
            if (failed || (d['silent'] == true && incoming))
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Hint('Paystack did not answer just now. ${incoming ? 'This is what we last knew.' : 'Refresh in a minute to see this list.'}',
                    icon: 'alert'),
              ),
            const SizedBox(height: 12),
            if (rows.isNotEmpty)
              Items(key: ValueKey(now['id']), children: [for (final r in rows) row(r)])
            else if (!failed)
              EmptyState(icon: 'card', title: _empty[now['id']]!.$1, body: _empty[now['id']]!.$2),
          ];
        },
      );
}

/// /admin/money/refund: which payment, then how much and why. Another person approves it, or the CEO or CFO proves it is them.
class RefundPage extends StatefulWidget {
  const RefundPage({super.key, this.payment = ''});
  final String payment;
  @override
  State<RefundPage> createState() => _RefundPageState();
}

class _RefundPageState extends State<RefundPage> {
  final _amount = TextEditingController(), _other = TextEditingController();
  String _why = '', _error = '';
  bool _busy = false, _started = false;

  @override
  void dispose() {
    _amount.dispose();
    _other.dispose();
    super.dispose();
  }

  Future<void> _ask(Map p, String reason) async {
    setState(() => (_busy = true, _error = ''));
    try {
      final r = await ApiScope.read(context)
          .post('/api/admin/payments', {'action': 'refund', 'paymentId': p['id'], 'amount': moneyOf(_amount.text), 'reason': reason});
      Sound.play('success');
      if (!mounted) return;
      _done('${r['message']}');
    } catch (e) {
      Sound.play('error');
      if (mounted) setState(() => (_error = '$e', _busy = false));
    }
  }

  /// The CEO or CFO refunds alone.
  Future<void> _refund(Map p, String reason, String email) async {
    final amount = moneyOf(_amount.text);
    String said = '';
    final sent = await proveAndSend(context,
        title: 'Refund ${naira(amount)}?',
        text: 'To ${p['name']}. It cannot be called back.',
        email: email,
        action: 'Refund now',
        run: (proof) async => said = '${(await ApiScope.read(context).post('/api/admin/payments',
                {'action': 'refund.send', 'paymentId': p['id'], 'amount': amount, 'reason': reason, ...proof}))['message'] ?? ''}');
    if (sent && mounted) _done(said);
  }

  void _done(String said) {
    toast(context, said);
    // Back to Paystack, past the list of payments when it is under this page.
    Navigator.of(context).popUntil((r) => r.isFirst || !'${r.settings.name}'.startsWith('/admin/money/refund'));
  }

  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/money/refund',
        load: (ctx) => _get(ctx, '/api/app/money/refund', widget.payment.isEmpty ? null : {'payment': widget.payment}),
        foot: (context, d, _) {
          final p = d['payment'] as Map?, max = (p?['max'] as num?) ?? 0;
          if (p == null || max <= 0) return null;
          final reasons = List<String>.from(d['reasons'] ?? const []), amount = moneyOf(_amount.text);
          final reason = _why == reasons.last ? _other.text.trim() : _why;
          final ready = amount > 0 && amount <= max && reason.length >= 3;
          if (d['alone'] == true) {
            return FootBar([ZButton('Refund', block: true, onPressed: ready ? () => _refund(p, reason, '${d['email'] ?? ''}') : null)]);
          }
          final asks = ready && (d['approvers'] as List? ?? const []).isNotEmpty;
          return FootBar([ZButton('Ask for approval', block: true, loading: _busy, onPressed: asks ? () => _ask(p, reason) : null)]);
        },
        builder: (context, d, _) {
          final p = d['payment'] as Map?;
          if (p == null) {
            final list = List<Map>.from(d['payments'] ?? const []);
            return [
              const PageHeader(title: 'Refund a payment', sub: 'Which payment?'),
              if (list.isEmpty)
                const EmptyState(
                    icon: 'card',
                    title: 'Nothing to refund',
                    body: 'Online payments show here. Cash and bank transfers are returned by hand and recorded with a credit note.')
              else
                Items(children: [
                  for (final x in list)
                    Item(
                      icon: 'arrow-in',
                      title: '${x['name']}',
                      sub: '${x['sub']}',
                      value: naira(x['amount'] as num?),
                      onTap: () => openHref(context, '/admin/money/refund?payment=${Uri.encodeQueryComponent('${x['id']}')}'),
                    ),
                ]),
            ];
          }
          final max = (p['max'] as num?) ?? 0, fee = (p['fee'] as num?) ?? 0;
          final reasons = List<String>.from(d['reasons'] ?? const []);
          if (!_started) {
            _started = true;
            _amount.text = moneyText(max);
          }
          return [
            PageHeader(title: 'Refund a payment', sub: '${p['name']}, ${p['sub']}'),
            if (max <= 0)
              ZCard(child: Text('All of this payment has been returned, or is waiting to be.', style: T.base.copyWith(color: C.of(context).fg)))
            else ...[
              SoftFields(
                child: ZCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Field(
                      label: 'Amount to return',
                      hint: 'Up to ${naira(max)} can be returned',
                      error: moneyOf(_amount.text) > max ? 'Only ${naira(max)} can be returned' : null,
                      child: AmountBox(controller: _amount, label: 'Amount to return', onChanged: () => setState(() {})),
                    ),
                    const SizedBox(height: 16),
                    Field(
                      label: 'Why?',
                      child: ZSelect(
                        title: 'Why?',
                        placeholder: 'Choose a reason',
                        value: _why,
                        options: [for (final r in reasons) (value: r, label: r)],
                        onChanged: (v) => setState(() => _why = v),
                      ),
                    ),
                    if (_why == reasons.last) ...[
                      const SizedBox(height: 16),
                      Field(label: 'What happened?', child: ZInput(controller: _other, onChanged: (_) => setState(() {}))),
                    ],
                    const SizedBox(height: 20),
                    MoneyLines([
                      ('Goes back to', '${p['back']}', false),
                      ('Paystack ref', '${p['reference']}', false),
                      if (fee > 0) ('Fee we lose', naira(fee), false),
                    ]),
                  ]),
                ),
              ),
              if (d['alone'] == true)
                const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Hint('You will confirm with your fingerprint or password. The other director is told.', icon: 'lock'))
              else
                ApproverCard(
                  names: List<String>.from(d['approvers'] ?? const []),
                  note: 'Another person approves every refund',
                  nobody: 'Nobody else can approve a refund yet.',
                ),
              const Padding(
                  padding: EdgeInsets.only(top: 4), child: Hint('The first payment stays in the records. The refund is added beside it.')),
              if (_error.isNotEmpty) ErrorBox(_error),
            ],
          ];
        },
      );
}

/// "0123456789" shown and typed as "0123 456 789".
class AccountNumberFormatter extends TextInputFormatter {
  static String spaced(String v) {
    final d = v.replaceAll(RegExp(r'\D'), '');
    final s = d.length > 10 ? d.substring(0, 10) : d;
    return [
      if (s.isNotEmpty) s.substring(0, s.length < 4 ? s.length : 4),
      if (s.length > 4) s.substring(4, s.length < 7 ? s.length : 7),
      if (s.length > 7) s.substring(7),
    ].join(' ');
  }

  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue now) {
    final t = spaced(now.text);
    if (t == now.text) return now;
    // Keep the cursor after the same digit.
    final at = now.selection.baseOffset < 0 ? now.text.length : now.selection.baseOffset;
    var left = now.text.substring(0, at).replaceAll(RegExp(r'\D'), '').length, i = 0;
    while (i < t.length && left > 0) {
      if (t[i] != ' ') left--;
      i++;
    }
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: i));
  }
}

/// /admin/money/send: who and how much, then "Check and confirm".
class SendMoneyPage extends StatefulWidget {
  const SendMoneyPage({super.key, this.again = ''});
  final String again; // a transfer to prepare a second time
  @override
  State<SendMoneyPage> createState() => _SendMoneyPageState();
}

enum _Name { none, asking, ok, bad }

class _SendMoneyPageState extends State<SendMoneyPage> {
  static const _new = 'new';
  final _acct = TextEditingController(), _amount = TextEditingController(), _purpose = TextEditingController();
  String _who = '', _bank = '', _picked = '', _nameText = '', _asked = '', _error = '';
  _Name _name = _Name.none;
  bool _kindOpen = false, _adding = false, _busy = false, _started = false;
  Map<String, String>? _bill;
  List<Map> _likely = const []; // banks this number may belong to: {code, name, holder?}
  bool _chosen = false; // the person, or a saved account, has said which bank
  String _numbered = ''; // the number the likely banks were asked for

  @override
  void dispose() {
    _acct.dispose();
    _amount.dispose();
    _purpose.dispose();
    super.dispose();
  }

  String get _digits => _acct.text.replaceAll(' ', '');
  String get _category => _picked.isNotEmpty ? _picked : guessSpend(_purpose.text);

  void _start(Map d) {
    if (_started) return;
    _started = true;
    final payees = List<Map>.from(d['payees'] ?? const []), again = d['again'] as Map?;
    if (again == null) {
      _who = payees.isEmpty ? _new : '';
      return;
    }
    _chosen = true;
    _bank = '${again['bankCode'] ?? ''}';
    _acct.text = AccountNumberFormatter.spaced('${again['accountNumber'] ?? ''}');
    _amount.text = moneyText(again['amount'] as num? ?? '');
    _purpose.text = '${again['purpose'] ?? ''}';
    _picked = '${again['category'] ?? ''}';
    _who = '${payees.where((p) => p['bankCode'] == _bank && p['accountNumber'] == _digits).firstOrNull?['id'] ?? _new}';
    WidgetsBinding.instance.addPostFrameCallback((_) => _askName());
  }

  /// As soon as the number is complete, the bank says whose account it is.
  Future<void> _askName() async {
    if (!mounted) return;
    final acct = _digits, key = '$_bank-$acct';
    if (_bank.isEmpty || acct.length != 10) {
      _asked = '';
      return setState(() => _name = _Name.none);
    }
    if (_asked == key) return;
    _asked = key;
    setState(() => _name = _Name.asking);
    try {
      final r = await ApiScope.read(context).post('/api/admin/transfers', {'action': 'name', 'accountNumber': acct, 'bankCode': _bank}, idempotent: false);
      if (mounted && _asked == key) setState(() => (_name = _Name.ok, _nameText = '${r['name']}'));
    } catch (e) {
      if (mounted && _asked == key) setState(() => (_name = _Name.bad, _nameText = '$e'));
    }
  }

  /// The number alone narrows down the bank. One sure answer is chosen; otherwise the likely ones are offered.
  Future<void> _askBanks() async {
    final acct = _digits;
    if (acct == _numbered) return;
    _numbered = acct;
    if (_likely.isNotEmpty) setState(() => _likely = const []);
    if (acct.length != 10 || _chosen) return;
    try {
      final r = await ApiScope.read(context).post('/api/admin/transfers', {'action': 'banks', 'accountNumber': acct}, idempotent: false);
      if (!mounted || _chosen || _digits != acct) return;
      final found = List<Map>.from(r['banks'] ?? const []);
      setState(() {
        _likely = found;
        if (found.length == 1 && found.single['holder'] != null) _bank = '${found.single['code']}';
      });
      await _askName();
    } catch (_) {/* only a suggestion: the list still works */}
  }

  void _typed() {
    setState(() {
      // A bank we suggested, or a saved one, belonged to the number before it was changed.
      if (_digits != _numbered && (_who != _new || _likely.any((b) => b['code'] == _bank))) {
        _chosen = false;
        _bank = '';
      }
      _who = _new;
    });
    _askName();
    _askBanks();
  }

  void _choose(String id, List<Map> payees) {
    final p = payees.where((x) => x['id'] == id).firstOrNull;
    setState(() {
      _chosen = id != _new;
      _likely = const [];
      _numbered = '';
      _who = id;
      _bank = '${p?['bankCode'] ?? ''}';
      _acct.text = AccountNumberFormatter.spaced('${p?['accountNumber'] ?? ''}');
      if (p != null && _picked.isEmpty && guessSpend(_purpose.text).isEmpty) _picked = '${p['category'] ?? ''}';
    });
    _askName();
  }

  List<Opt> _banks(Map d) {
    final l = [for (final b in List<Map>.from(d['banks'] ?? const [])) (value: '${b['code']}', label: '${b['name']}')];
    final saved = List<Map>.from(d['payees'] ?? const []).where((p) => p['bankCode'] == _bank).firstOrNull;
    if (saved != null && !l.any((o) => o.value == _bank)) l.add((value: _bank, label: '${saved['bankName']}'));
    return l;
  }

  Future<void> _next(Map d) async {
    final details = {
      'accountNumber': _digits,
      'bankCode': _bank,
      'bankName': _banks(d).where((o) => o.value == _bank).firstOrNull?.label ?? '',
      'amount': moneyOf(_amount.text),
      'purpose': _purpose.text.trim(),
      'category': _category,
    };
    setState(() => (_busy = true, _error = ''));
    Map? review;
    try {
      review = await ApiScope.read(context).post('/api/admin/transfers', {'action': 'review', ...details}, idempotent: false);
    } catch (e) {
      Sound.play('error');
      if (mounted) setState(() => _error = '$e');
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (review == null) return;
    final nav = Navigator.of(context);
    final said = await nav.push<String>(pageRoute('/admin/money/send/check', CheckTransferPage(review: review, details: details, bill: _bill, email: '${d['email'] ?? ''}')));
    if (!mounted || said == null) return;
    if (said == 'kind') return setState(() => _kindOpen = true);
    nav.pushReplacement(routeFor('/admin/money/transfer/$said'));
  }

  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/money/send',
        load: (ctx) => _get(ctx, '/api/app/money/send', widget.again.isEmpty ? null : {'again': widget.again}),
        foot: (context, d, _) {
          final ready = _name == _Name.ok && moneyOf(_amount.text) >= 100 && _purpose.text.trim().length > 2 && _category.isNotEmpty && !_adding;
          return FootBar([ZButton('Review', block: true, loading: _busy, onPressed: ready ? () => _next(d) : null)]);
        },
        builder: (context, d, _) {
          _start(d);
          final c = C.of(context), balance = d['balance'] as num?;
          final payees = List<Map>.from(d['payees'] ?? const []);
          final over = balance != null && moneyOf(_amount.text) > balance;
          const gap = SizedBox(height: 16);
          return [
            PageHeader(title: 'Send money', sub: balance == null ? 'From Paystack' : 'From Paystack, ${naira(balance)} available'),
            if (d['ready'] != true)
              WarnCard(
                'Paystack is not set up to send money yet. You can prepare a transfer, but it cannot be sent.',
                link: d['canSetUp'] == true ? 'See how to set it up' : null,
                onLink: () => openHref(context, '/admin/money/send/setup'),
              ),
            SoftFields(
              child: ZCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Field(
                    label: 'Send to',
                    hint: payees.isEmpty || _who.isEmpty ? null : (_who == _new ? 'It is saved for next time.' : 'Saved supplier. Or enter a new account.'),
                    child: ZSelect(
                      title: 'Send to',
                      placeholder: 'Choose who',
                      value: _who,
                      search: payees.length > 6,
                      options: [(value: _new, label: 'A new account'), for (final p in payees) (value: '${p['id']}', label: '${p['name']}')],
                      hints: {for (final p in payees) '${p['id']}': '${p['bankName']}, ${p['accountNumber']}'},
                      icons: {_new: 'plus', for (final p in payees) '${p['id']}': 'building'},
                      onChanged: (v) => _choose(v, payees),
                    ),
                  ),
                  gap,
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Field(
                        label: 'Bank',
                        child: ZSelect(
                          title: 'Bank',
                          placeholder: 'Choose',
                          value: _bank,
                          search: true,
                          options: _banks(d),
                          onChanged: (v) {
                            setState(() => (_bank = v, _who = _new, _chosen = true));
                            _askName();
                          },
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Field(
                        label: 'Account number',
                        // inside the card, so the box gets the card's soft look
                        child: Builder(builder: (context) => TextField(
                          controller: _acct,
                          keyboardType: TextInputType.number,
                          inputFormatters: [AccountNumberFormatter()],
                          onChanged: (_) => _typed(),
                          style: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w500, color: c.fg, fontFeatures: T.tabular),
                          decoration: zInputDecoration(context),
                        )),
                      ),
                    ),
                  ]),
                  if (_likely.isNotEmpty && !(_name == _Name.ok && _likely.length == 1)) ...[gap, _likelyBanks(context)],
                  if (d['banksFailed'] == true) ...[
                    gap,
                    Text('Paystack did not send the list of banks. Open this page again in a minute.',
                        style: T.sm.copyWith(color: toneColorsOf(context, 'danger').$2)),
                  ],
                  if (_name != _Name.none) ...[gap, Semantics(liveRegion: true, child: _nameLine(context))],
                ]),
              ),
            ),
            SoftFields(
              child: ZCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Field(
                    label: 'Amount',
                    hint: over ? 'Paystack holds ${naira(balance)} now' : null,
                    child: AmountBox(controller: _amount, label: 'Amount', onChanged: () => setState(() {})),
                  ),
                  gap,
                  Field(label: 'What is it for?', child: ZInput(controller: _purpose, onChanged: (_) => setState(() {}))),
                  if (_kindOpen || (_purpose.text.trim().length > 2 && _category.isEmpty)) ...[
                    gap,
                    Field(
                      label: 'Record it as',
                      hint: _picked.isEmpty && _category.isNotEmpty ? 'Chosen from what you typed' : null,
                      child: ZSelect(
                        title: 'Record it as',
                        placeholder: 'Choose the kind of spending',
                        value: _category,
                        options: optsFrom(d['kinds']),
                        onChanged: (v) => setState(() => (_picked = v, _kindOpen = true)),
                      ),
                    ),
                  ],
                  gap,
                  BillDrop(value: _bill, onChanged: (v) => setState(() => _bill = v), onBusy: (v) => setState(() => _adding = v)),
                ]),
              ),
            ),
            if (_error.isNotEmpty) ErrorBox(_error),
          ];
        },
      );

  Widget _likelyBanks(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      liveRegion: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_likely.length > 1 ? 'It may be one of these' : 'It may be this bank', style: T.sm.copyWith(fontSize: 13, color: c.muted)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final b in _likely) _bankButton(context, b)]),
      ]),
    );
  }

  Widget _bankButton(BuildContext context, Map b) {
    final c = C.of(context), on = _bank == b['code'], fg = on ? c.onPrimary : c.fg;
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? c.primary : c.tint,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            setState(() => (_bank = '${b['code']}', _who = _new));
            _askName();
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${b['name']}'.replaceFirst(RegExp(r' Digital Services Limited.*'), ''), style: T.sm.copyWith(fontWeight: FontWeight.w600, color: fg)),
                if (b['holder'] != null) Text('${b['holder']}', style: T.sm.copyWith(fontSize: 13, color: fg)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _nameLine(BuildContext context) {
    final c = C.of(context);
    if (_name == _Name.bad) return Text(_nameText, style: T.sm.copyWith(color: toneColorsOf(context, 'danger').$2));
    if (_name == _Name.asking) {
      return Row(children: [
        SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5, color: c.link)),
        const SizedBox(width: 12),
        Expanded(child: Text('Asking the bank for the name', style: T.base.copyWith(color: c.muted))),
      ]);
    }
    final (bg, fg) = toneColorsOf(context, 'success');
    return Row(children: [
      IconCircle('check', size: 42, bg: bg, fg: fg),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_nameText, style: T.base.copyWith(fontWeight: FontWeight.w600, color: c.fg)),
          Text('Name confirmed by the bank', style: T.sm.copyWith(fontSize: 13, color: c.muted)),
        ]),
      ),
    ]);
  }
}

/// What the CEO or CFO confirms with (send_check.dart).
const _ownCheck = 'You will confirm with your password or fingerprint. The other director is told.';

/// The dark card that says how much is about to leave, and to whom.
class _Sending extends StatelessWidget {
  const _Sending({required this.lead, required this.amount, required this.to});
  final String lead, to;
  final num? amount;
  @override
  Widget build(BuildContext context) => HeroCard(label: lead, amount: amount, note: 'to $to');
}

/// "Check and confirm": what will be sent, before a second person is asked or the CEO or CFO sends it alone. Pops with the new transfer's id, or "kind"
/// to change what it is recorded as.
class CheckTransferPage extends StatefulWidget {
  const CheckTransferPage({super.key, required this.review, required this.details, this.bill, this.email = ''});
  final Map review;
  final String email;
  final Map<String, dynamic> details;
  final Map<String, String>? bill;
  @override
  State<CheckTransferPage> createState() => _CheckTransferPageState();
}

class _CheckTransferPageState extends State<CheckTransferPage> {
  bool _sure = false, _busy = false;
  String _error = '';

  Future<void> _ask() async {
    setState(() => (_busy = true, _error = ''));
    try {
      final r = await ApiScope.read(context)
          .post('/api/admin/transfers', {'action': 'prepare', ...widget.details, 'bill': widget.bill, 'again': _sure});
      Sound.play('success');
      if (mounted) Navigator.of(context).pop('${r['id']}');
    } catch (e) {
      Sound.play('error');
      if (mounted) setState(() => (_error = '$e', _busy = false));
    }
  }

  Future<void> _send() async {
    final r = widget.review;
    String? id;
    final sent = await proveAndSend(context,
        title: 'Send ${naira(r['amount'] as num?)}?',
        text: 'To ${(r['to'] as Map)['accountName']}. It cannot be called back.',
        email: widget.email,
        run: (proof) async => id = '${(await ApiScope.read(context).post(
                '/api/admin/transfers', {'action': 'send', ...widget.details, 'bill': widget.bill, 'again': _sure, ...proof}))['id']}');
    if (sent && mounted) Navigator.of(context).pop(id);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.review, c = C.of(context);
    final alone = r['alone'] == true, ready = r['ready'] == true, needsStep = r['needsSecondStep'] == true;
    final left = r['left'] as num?, repeat = r['repeat'] as Map?, approvers = List<String>.from(r['approvers'] ?? const []);
    final (bg, fg) = toneColorsOf(context, 'warning');
    return PageList(
      path: '/admin/money/send/check',
      foot: FootBar([
        if (alone)
          ZButton('Send', block: true, onPressed: !ready || needsStep || (repeat != null && !_sure) ? null : _send)
        else
          ZButton('Ask for approval', block: true, loading: _busy, onPressed: approvers.isEmpty || (repeat != null && !_sure) ? null : _ask),
      ]),
      children: [
        const PageHeader(title: 'Check and confirm'),
        _Sending(lead: 'You are sending', amount: r['amount'] as num?, to: '${(r['to'] as Map)['accountName']}'),
        linesCard(MoneyLines([
          ('Account', '${r['account']}', false),
          ('For', '${r['purpose']}', false),
          (
            'Recorded as',
            Semantics(
              button: true,
              hint: 'Change',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _busy ? null : () => Navigator.of(context).pop('kind'),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                      child: Text(spendLabel('${r['category']}'),
                          textAlign: TextAlign.right, style: T.base.copyWith(fontSize: 14.5, fontWeight: FontWeight.w600, color: c.fg))),
                  const SizedBox(width: 6),
                  ZIcon('edit', size: 16, color: c.link),
                ]),
              ),
            ),
            false
          ),
          ('Paystack fee', naira(r['fee'] as num?), false),
          if (left != null) ('Left in Paystack after', naira(left), false),
        ])),
        if (left != null && left < 0)
          WarnCard(alone
              ? 'Paystack holds ${naira(r['balance'] as num?)} now, so this can only be sent when there is enough.'
              : 'Paystack holds ${naira(r['balance'] as num?)} now. You can still ask, but it can only be sent when there is enough.'),
        if (repeat != null)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(24)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('This account was already asked to be paid ${naira(r['amount'] as num?)} ${repeat['when']} (${repeat['number']}).', style: T.base.copyWith(color: fg)),
              const SizedBox(height: 8),
              ZCheckbox(value: _sure, label: 'This is a different payment', onChanged: (v) => setState(() => _sure = v)),
            ]),
          )
        else
          Hint('This account has not been paid ${naira(r['amount'] as num?)} in the last 7 days, so this is not a repeat.', icon: 'shield'),
        if (!alone)
          ApproverCard(names: approvers, note: 'No money leaves before that', nobody: 'Nobody else can approve a transfer yet.')
        else if (!ready)
          const WarnCard('Paystack is not set up to send money yet, so this cannot be sent now.')
        else if (needsStep)
          // Coming back, the review is asked for again, so that it sees the new second step.
          WarnCard('Before you can send money, turn on your second sign-in step.', link: 'Turn it on', onLink: () async {
            final nav = Navigator.of(context);
            await openHref(context, '/admin/security');
            if (mounted) nav.pop();
          })
        else
          const Hint(_ownCheck, icon: 'lock'),
        if (_error.isNotEmpty) ErrorBox(_error),
      ],
    );
  }
}

/// /admin/money/transfer/ID: the person approving decides here; afterwards the page follows the money.
class TransferPage extends StatefulWidget {
  const TransferPage({super.key, required this.id});
  final String id;
  @override
  State<TransferPage> createState() => _TransferPageState();
}

class _TransferPageState extends State<TransferPage> {
  final _page = GlobalKey<DataPageState>();
  String _busy = '';
  Timer? _timer;
  int _n = 0;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// While it is on its way the page asks again by itself, more slowly as time passes.
  void _follow(String status) {
    if (status != 'sending' && status != 'pending') {
      _timer?.cancel();
      _timer = null;
      return;
    }
    if (_timer?.isActive == true || _n >= 20) return;
    _timer = Timer(Duration(seconds: _n < 6 ? 22 : 60), () {
      _n++;
      if (!mounted) return;
      final seen = (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) == AppLifecycleState.resumed;
      if (seen && (ModalRoute.of(context)?.isCurrent ?? true)) {
        _page.currentState?.reload();
      } else {
        setState(() {});
      }
    });
  }

  Future<Map> _post(String action, [Map<String, dynamic> extra = const {}]) =>
      ApiScope.read(context).post('/api/admin/transfers', {'action': action, 'id': widget.id, ...extra});

  Future<void> _reload() async => _page.currentState?.reload();

  Future<void> _act(String action, [Map<String, dynamic> extra = const {}]) async {
    setState(() => _busy = action);
    await send(context, '/api/admin/transfers', {'action': action, 'id': widget.id, ...extra});
    await _reload();
    if (mounted) setState(() => _busy = '');
  }

  Future<void> _refuse(Map t) async {
    final note = await promptSheet(context, title: 'Refuse this transfer?', label: 'Why? ${t['preparedBy']} will see it', confirmLabel: 'Refuse');
    if (note != null && mounted) await _act('decline', {'note': note});
  }

  Future<void> _withdraw() async {
    if (await confirmSheet(context, title: 'Withdraw this transfer?', message: 'Nothing has been sent.', confirmLabel: 'Withdraw') && mounted) {
      await _act('decline');
    }
  }

  /// Their own transfer: the CEO or CFO proves it is them.
  Future<void> _sendOwn(Map t) async {
    String said = '';
    await proveAndSend(context,
        title: 'Send ${naira(t['amount'] as num?)}?',
        text: 'To ${(t['to'] as Map)['accountName']}. It cannot be called back.',
        email: '${t['email'] ?? ''}',
        run: (proof) async => said = '${(await _post('approve', proof))['message'] ?? ''}');
    if (!mounted) return;
    if (said.isNotEmpty) toast(context, said);
    _n = 0;
    await _reload();
  }

  Future<void> _code({required String title, required String text, required String label, required String action, required String what, required String field}) async {
    String said = '';
    await askCode(context, title: title, text: text, label: label, action: action, run: (code) async {
      try {
        said = '${(await _post(what, {field: code}))['message'] ?? ''}';
      } on ApiError catch (e) {
        if (e.code != 'bad_code' && e.code != 'no_mfa') _reload();
        rethrow;
      }
    });
    if (!mounted) return;
    if (said.isNotEmpty) toast(context, said);
    _n = 0;
    await _reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/money/transfer',
        load: (ctx) => _get(ctx, '/api/app/money/transfer', {'id': widget.id}),
        foot: (context, t, _) {
          if (t['canApprove'] != true) return null;
          final completes = t['completes'] == true, name = (t['to'] as Map)['accountName'];
          final blocked = _busy.isNotEmpty || t['needsSecondStep'] == true || (t['ready'] != true && completes);
          final word = completes ? 'Approve and send' : 'Approve';
          if (t['alone'] == true) {
            return FootBar([
              ZButton('Withdraw', block: true, variant: BtnVariant.outline, loading: _busy == 'decline', onPressed: _busy.isEmpty ? _withdraw : null),
              ZButton('Send', block: true, onPressed: blocked ? null : () => _sendOwn(t)),
            ]);
          }
          return FootBar([
            ZButton('Refuse', block: true, variant: BtnVariant.outline, loading: _busy == 'decline', onPressed: _busy.isEmpty ? () => _refuse(t) : null),
            ZButton(word,
                block: true,
                onPressed: blocked
                    ? null
                    : () => _code(
                        title: completes ? 'Send ${naira(t['amount'] as num?)}?' : 'Approve this transfer?',
                        text: 'To $name.${completes ? ' It cannot be called back.' : ''}',
                        label: 'Code from your authenticator app',
                        action: word,
                        what: 'approve',
                        field: 'code')),
          ]);
        },
        builder: (context, t, _) {
          final status = '${t['status']}', bill = t['bill'] as Map?;
          _follow(status);
          final given = lineRows(t['lines']);
          final lines = <(String, Object, bool)>[
            ...given.take(2),
            if (bill != null)
              ('Bill', LinkText('${bill['name']}', align: TextAlign.right, onTap: () => openFile(context, '${bill['id']}', '${bill['name']}')), false),
            ...given.skip(2),
          ];
          final header = PageHeader(title: '${t['title']}', sub: t['canApprove'] == true ? null : t['sub'] as String?);
          if (t['canApprove'] == true) {
            // The person deciding sees what they decide on; the rest is on the page afterwards.
            final deciding = [for (final l in lines) if (l.$1 != 'Recorded as' && l.$1 != 'Paystack fee') l];
            final repeat = t['repeat'] as Map?, completes = t['completes'] == true;
            return [
              header,
              _Sending(lead: t['alone'] == true ? 'You are sending' : '${t['preparedBy']} wants to send', amount: t['amount'] as num?, to: '${(t['to'] as Map)['accountName']}'),
              linesCard(MoneyLines([
                ...deciding.take(1),
                ('Name check', const StatusPill('Confirmed by the bank', tone: 'success'), false),
                ...deciding.skip(1),
              ])),
              if (repeat != null)
                WarnCard(
                    'This account was already asked to be paid ${naira(t['amount'] as num?)} ${repeat['when']} (${repeat['number']}). Make sure this is a different payment.'),
              if (t['ready'] != true && completes)
                const WarnCard('Paystack is not set up to send money yet, so this cannot be sent now.')
              else if (t['needsSecondStep'] == true)
                WarnCard('Before you can approve money, turn on your second sign-in step.', link: 'Turn it on', onLink: () async {
                  await openHref(context, '/admin/security');
                  await _reload();
                })
              else
                Hint(
                    t['alone'] == true
                        ? _ownCheck
                        : completes
                        ? 'You will confirm with your second sign-in step. The same transfer cannot be sent twice.'
                        : 'This is above the limit for one person, so the other director must approve it too.',
                    icon: 'lock'),
            ];
          }
          final steps = List<Map>.from(t['steps'] ?? const []), error = '${t['error'] ?? ''}';
          final canCheck = t['canCheck'] == true, free = _busy.isEmpty;
          final buttons = [
            if (status == 'otp')
              ZButton('Type the code',
                  block: true,
                  onPressed: free
                      ? () => _code(
                          title: 'Finish this transfer',
                          text: 'Paystack sent a code to the company phone or email.',
                          label: 'Code from Paystack',
                          action: 'Send it',
                          what: 'finish',
                          field: 'otp')
                      : null),
            if (canCheck)
              ZButton('Check again', icon: 'refresh', block: true, variant: BtnVariant.outline, loading: _busy == 'check', onPressed: free ? () => _act('check') : null),
            if (t['canWithdraw'] == true)
              ZButton('Withdraw', block: true, variant: BtnVariant.outline, loading: _busy == 'decline', onPressed: free ? _withdraw : null),
            if (t['canAgain'] == true)
              ZButton('Prepare it again', block: true, variant: BtnVariant.outline, onPressed: () => openHref(context, '/admin/money/send?again=${widget.id}')),
          ];
          return [
            header,
            ZCard(child: _Steps(steps)),
            ZCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                MoneyLines([
                  ('Reference', '${t['reference']}', false),
                  ('Status', StatusPill('${t['statusText']}', tone: '${t['tone']}'), false),
                  if (canCheck) ('Last checked', '${t['checked']}', false),
                ]),
                if (buttons.isNotEmpty) const SizedBox(height: 12),
                for (final b in buttons) Padding(padding: const EdgeInsets.only(top: 8), child: b),
              ]),
            ),
            if (error.isNotEmpty && !steps.any((s) => s['sub'] == error)) WarnCard(error),
            Hint(switch (status) {
              'awaiting_approval' => 'No money leaves until a second person approves it.',
              'otp' => 'Turn off “Confirm transfers before sending” in Paystack’s Preferences, and it will not ask again.',
              'sending' => 'Paystack may still have received it. Do not send it again: we keep asking until we know.',
              _ => 'If it fails, the money stays in Paystack. If the bank sends it back later, our books show both entries.',
            }),
            linesCard(MoneyLines(lines)),
            if (t['slip'] is String) PaperButtons(href: '${t['slip']}', printLabel: 'Print payment slip'),
          ];
        },
      );
}

/// What has happened so far, from top to bottom.
class _Steps extends StatelessWidget {
  const _Steps(this.steps);
  final List<Map> steps;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    Widget dot(String s) => Container(
          width: 14,
          height: 14,
          margin: const EdgeInsets.only(top: 4),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: switch (s) { 'next' => c.line, 'bad' => c.dangerSolid, _ => c.primary },
            boxShadow: s == 'now' ? [BoxShadow(color: c.primary.withValues(alpha: .2), spreadRadius: 4)] : null,
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, s) in steps.indexed)
        Stack(children: [
          if (i < steps.length - 1)
            Positioned(
                left: 6,
                top: 12,
                bottom: -6,
                width: 2,
                child: ColoredBox(color: s['state'] == 'now' || s['state'] == 'next' ? c.line : c.primary)),
          Padding(
            padding: EdgeInsets.only(bottom: i < steps.length - 1 ? 20 : 0),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              dot('${s['state']}'),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${s['title']}', style: T.base.copyWith(fontWeight: FontWeight.w600, color: s['state'] == 'next' ? c.muted : c.fg)),
                  if ('${s['sub'] ?? ''}'.isNotEmpty) Text('${s['sub']}', style: T.sm.copyWith(fontSize: 13, color: c.muted)),
                ]),
              ),
            ]),
          ),
        ]),
    ]);
  }
}

/// /admin/money/send/setup: what to do once on Paystack and Cloudflare. Never shows a key.
class SendSetupPage extends StatelessWidget {
  const SendSetupPage({super.key});
  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/money/send/setup',
        load: (ctx) => _get(ctx, '/api/app/money/send-setup'),
        builder: (context, d, _) {
          final c = C.of(context), live = d['mode'] == 'live';
          final checks = [for (final x in (d['checks'] as List?) ?? const []) x as Map];
          Widget step(int n, String title, String text, [Widget? copy]) => Padding(
                padding: EdgeInsets.only(top: n == 1 ? 0 : 20, bottom: n == 5 ? 0 : 20),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: c.tint, shape: BoxShape.circle),
                    child: Text('$n', style: T.base.copyWith(fontWeight: FontWeight.w600, color: c.fg, fontFeatures: T.tabular)),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: T.base.copyWith(fontSize: 16, fontWeight: FontWeight.w600, color: c.fg)),
                      const SizedBox(height: 8),
                      Text(text, style: T.base.copyWith(color: c.fg)),
                      if (copy != null) ...[const SizedBox(height: 8), copy],
                    ]),
                  ),
                ]),
              );
          final steps = [
            step(
                1,
                'Let Paystack tell the website about payments',
                'On Paystack open the page with your API keys and paste this address as the webhook URL. Test and live each have their own box, so do it once for each.',
                CopyLine('${d['webhookUrl'] ?? '$siteUrl/api/paystack/webhook'}', 'Copy the address')),
            step(
                2,
                'Let the website approve each transfer',
                'On Paystack open Settings, then Preferences. Turn off “Confirm transfers before sending”, so Paystack does not ask for a code each time. If you see “Transfer approval”, turn it on and paste this address. Paystack then checks with us before any money leaves. This also has its own box for test and for live.',
                CopyLine('${d['approvalUrl']}', 'Copy the address')),
            step(3, 'Make a separate key for sending',
                'On Paystack open Settings, then API keys. Make a restricted key named “Website transfers” that may write Transfers and Transfer recipients, and read Balance. Keep it away from chats and emails.'),
            step(
                4,
                'Give the key to Cloudflare',
                'On Cloudflare open Workers, then zulhacogroup, Settings, Variables and Secrets. Add a Secret with this name and paste the key as its value. The payments key is the Secret PAYSTACK_SECRET_KEY: change both on the same day, because a test key and a live key never work together.',
                const CopyLine('PAYSTACK_TRANSFER_KEY', 'Copy the name')),
            step(5, 'Send a small amount first', 'Send ₦100 to your own account and watch it reach Received before you send anything larger.'),
          ];
          return [
            const PageHeader(title: 'Paystack set-up', sub: 'What works now, and what to do once'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              StatusPill(d['ready'] == true ? 'Sending money is on' : 'Sending money is off', tone: d['ready'] == true ? 'success' : 'warning'),
              if (d['mode'] != null) StatusPill(live ? 'Real money' : 'Test mode: no real money moves', tone: live ? 'success' : 'warning'),
            ]),
            if (checks.isNotEmpty)
              ZCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final (i, x) in checks.indexed) ...[
                    if (i > 0) Divider(height: 1, thickness: 1, color: c.line),
                    Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 0 : 16, bottom: i == checks.length - 1 ? 0 : 16),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${x['label']}', style: T.base.copyWith(fontWeight: FontWeight.w600, color: c.fg)),
                            Text('${x['note']}', style: T.base.copyWith(color: c.muted)),
                          ]),
                        ),
                        const SizedBox(width: 16),
                        StatusPill(x['ok'] == true ? 'Works' : 'Not yet', tone: x['ok'] == true ? 'success' : 'warning'),
                      ]),
                    ),
                  ],
                ]),
              ),
            ZCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (i, s) in steps.indexed) ...[if (i > 0) Divider(height: 1, thickness: 1, color: c.line), s],
              ]),
            ),
          ];
        },
      );
}
