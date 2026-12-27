import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'router.dart';

num moneyOf(String v) => num.tryParse(v.replaceAll(RegExp(r'[^\d.]'), '')) ?? 0;

/// "25000" → "25,000", keeping what the person is still typing after the point.
String moneyText(Object v) {
  final p = '$v'.replaceAll(RegExp(r'[^\d.]'), '').split('.');
  if (p[0].isEmpty) return '';
  final whole = naira(num.parse(p[0])).substring(1);
  final kobo = p.length > 1 ? p[1].substring(0, p[1].length > 2 ? 2 : p[1].length) : null;
  if (v is num && kobo != null && int.tryParse(kobo) == 0) return whole;
  return kobo == null ? whole : '$whole.$kobo';
}

/// Label and value lines with a hairline between them; the last strong one is larger (parts.jsx Lines).
class MoneyLines extends StatelessWidget {
  const MoneyLines(this.rows, {super.key});
  final List<(String, String, bool)> rows;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Column(children: [
      for (var i = 0; i < rows.length; i++)
        Container(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 12, bottom: i == rows.length - 1 ? 0 : 12),
          decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: c.line))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Flexible(child: Text(rows[i].$1, style: T.base.copyWith(color: c.muted))),
            const SizedBox(width: 16),
            Expanded(
              child: Text(rows[i].$2,
                  textAlign: TextAlign.right,
                  style: rows[i].$3
                      ? T.xl.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.36, color: c.fg, fontFeatures: T.tabular)
                      : T.base.copyWith(fontWeight: FontWeight.w500, color: c.fg, fontFeatures: T.tabular)),
            ),
          ]),
        ),
    ]);
  }
}

List<(String, String, bool)> owesRows(Map j) => [
      ('Total', naira(j['total'] as num?), false),
      ('Paid', naira(j['paid'] as num?), false),
      ('Still owed', ((j['owed'] as num?) ?? 0) > 0 ? naira(j['owed'] as num?) : 'Nothing', true),
    ];

/// A row of equal choices, the chosen one navy (parts.jsx Choice).
class Choice extends StatelessWidget {
  const Choice({super.key, required this.label, required this.value, required this.options, required this.onChanged, this.onCard = false});
  final String label, value;
  final List<Opt> options;
  final ValueChanged<String> onChanged;
  final bool onCard; // sits on the page, not inside a card
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      label: label,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: onCard ? c.card : c.tint, borderRadius: BorderRadius.circular(999), boxShadow: onCard ? c.shadowSm : null),
        child: Row(children: [
          for (final o in options)
            Expanded(
              child: Semantics(
                selected: o.value == value,
                button: true,
                child: Material(
                  color: o.value == value ? c.chipOn : Colors.transparent,
                  shape: const StadiumBorder(),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () => onChanged(o.value),
                    child: Container(
                      height: 44,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(o.label, style: T.sm.copyWith(fontWeight: FontWeight.w600, color: o.value == value ? c.onChipOn : c.fg)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// A big tick, a headline and one line (parts.jsx Done).
class DoneMark extends StatelessWidget {
  const DoneMark(this.title, this.text, {super.key});
  final String title, text;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final (bg, fg) = toneColorsOf(context, 'success');
    return Semantics(
      liveRegion: true,
      child: Column(children: [
        Container(
          width: 64,
          height: 64,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22)),
          child: ZIcon('success', size: 30, color: fg),
        ),
        const SizedBox(height: 16),
        Text(title, textAlign: TextAlign.center, style: T.title.copyWith(fontSize: 26, letterSpacing: -0.9, color: c.fg, fontFeatures: T.tabular)),
        const SizedBox(height: 6),
        Text(text, textAlign: TextAlign.center, style: T.base.copyWith(color: c.muted)),
      ]),
    );
  }
}

/// A refusal in words, in a soft red box.
class ErrorBox extends StatelessWidget {
  const ErrorBox(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = toneColorsOf(context, 'danger');
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
        child: Text(text, style: T.base.copyWith(color: fg)),
      ),
    );
  }
}

/// Take money for a job (TakePayment.jsx). job: { orderId, name, what, owed, start }, where `start` is the smallest
/// amount that starts the work. The receipt and the collection code follow in the same sheet. Returns true when
/// money was recorded.
Future<bool> takePayment(BuildContext context, Map job) async {
  var saved = false;
  await showZSheet<void>(context, title: 'Take payment', body: (_) => SoftFields(child: TakePaymentBody(job: job, onSaved: () => saved = true)));
  return saved;
}

class TakePaymentBody extends StatefulWidget {
  const TakePaymentBody({super.key, required this.job, required this.onSaved});
  final Map job;
  final VoidCallback onSaved;
  @override
  State<TakePaymentBody> createState() => _TakePaymentBodyState();
}

class _TakePaymentBodyState extends State<TakePaymentBody> {
  late final num owed = (widget.job['owed'] as num?) ?? 0;
  late final _amount = TextEditingController(text: moneyText(owed));
  final _ref = TextEditingController(), _refFocus = FocusNode();
  String _how = 'transfer', _bank = 'transfer', _error = '';
  bool _busy = false, _same = false, _checked = false;
  Map? _used, _receipt;

  @override
  void initState() {
    super.initState();
    _refFocus.addListener(() {
      if (!_refFocus.hasFocus) _check();
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _ref.dispose();
    _refFocus.dispose();
    super.dispose();
  }

  String get _path => '/api/admin/orders/${widget.job['orderId']}';

  Future<void> _check() async {
    final ref = _ref.text.trim();
    if (!mounted || _how == 'cash' || ref.length < 3 || _receipt != null) return;
    try {
      final r = await ApiScope.read(context).post(_path, {'action': 'reference', 'reference': ref}, idempotent: false);
      if (mounted && _ref.text.trim() == ref) setState(() => (_used = r['used'] as Map?, _checked = true));
    } catch (_) {
      // Saving checks it again, so a failed look-up here only loses the early warning.
    }
  }

  Future<void> _save(num amount) async {
    setState(() => (_busy = true, _error = ''));
    try {
      final r = await ApiScope.read(context).post(_path, {
        'action': 'payment',
        'amount': amount,
        'method': _how == 'transfer' ? _bank : _how,
        'reference': _how == 'cash' ? '' : _ref.text.trim(),
        if (_same) 'sameReference': true,
      });
      widget.onSaved();
      if (mounted) setState(() => _receipt = Map.from(r['receipt'] as Map));
    } on ApiError catch (e) {
      if (e.code == 'part_saved') widget.onSaved();
      if (mounted) setState(() => _error = e.message);
      if (e.code == 'reference_used') await _check();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context), j = widget.job;
    if (_receipt != null) return ReceiptView(_receipt!);
    final cash = _how == 'cash', amount = moneyOf(_amount.text), tooMuch = amount > owed + 0.001;
    final ready = amount > 0 && !tooMuch && (cash || _ref.text.trim().length > 2) && (_used == null || _same);
    final start = (j['start'] as num?) ?? 0;
    const gap = SizedBox(height: 20);
    void reset() => setState(() => (_used = null, _checked = false, _same = false, _error = ''));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('${[j['name'], j['what']].where((x) => '${x ?? ''}'.isNotEmpty).join(', ')}. Owes ${naira(owed)}.', style: T.base.copyWith(color: c.muted)),
      gap,
      Field(
        label: 'Amount received',
        error: tooMuch ? 'That is more than they owe. The most is ${naira(owed)}.' : null,
        child: Semantics(
          label: 'Amount received',
          child: TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (v) {
              final t = moneyText(v);
              if (t != v) _amount.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
              setState(() => _error = '');
            },
            style: T.title.copyWith(fontSize: 28, letterSpacing: -0.56, color: c.fg, fontFeatures: T.tabular),
            decoration: zInputDecoration(context,
                prefix: Padding(
                  padding: const EdgeInsets.only(left: 16, right: 6),
                  child: Text('₦', style: T.title.copyWith(fontSize: 28, color: c.fg)),
                )),
          ),
        ),
      ),
      if (start > 0 && start < owed) ...[
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (l, v) in [('All ${naira(owed)}', owed), ('To start ${naira(start)}', start)])
            ZButton(l, size: 'sm', variant: BtnVariant.soft, onPressed: () => setState(() => _amount.text = moneyText(v))),
        ]),
      ],
      gap,
      Choice(
        label: 'How did they pay?',
        value: _how,
        onChanged: (v) {
          _how = v;
          reset();
        },
        options: const [(value: 'cash', label: 'Cash'), (value: 'transfer', label: 'Bank transfer'), (value: 'pos', label: 'POS card')],
      ),
      if (_how == 'transfer') ...[
        gap,
        Field(
          label: 'Paid into',
          child: ZSelect(
            title: 'Paid into',
            value: _bank,
            options: const [(value: 'transfer', label: 'Moniepoint'), (value: 'jaiz', label: 'Jaiz')],
            onChanged: (v) => setState(() => _bank = v),
          ),
        ),
      ],
      if (!cash) ...[
        gap,
        Field(
          label: _how == 'pos' ? 'Number on the POS slip (RRN)' : 'Reference on the bank alert',
          error: _used == null ? null : 'Already used: ${naira(_used!['amount'] as num?)} for ${_used!['ref']}.',
          hint: _checked ? 'Not used before.' : 'Finance uses it to match the bank statement.',
          child: TextField(
            controller: _ref,
            focusNode: _refFocus,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            onChanged: (_) => reset(),
            style: T.base.copyWith(fontSize: 16, color: c.fg),
            decoration: zInputDecoration(context),
          ),
        ),
      ],
      if (_used != null) ...[
        const SizedBox(height: 14),
        ZCheckbox(
          value: _same,
          label: 'Yes, the customer sent one payment for both jobs. I have checked the alert.',
          onChanged: (v) => setState(() => _same = v),
        ),
      ],
      if (_error.isNotEmpty && _used == null) ...[const SizedBox(height: 16), ErrorBox(_error)],
      const SizedBox(height: 24),
      ZButton(ready ? 'Save ${naira(amount)}' : 'Save payment', icon: 'wallet', block: true, loading: _busy, onPressed: ready ? () => _save(amount) : null),
      const SizedBox(height: 8),
    ]);
  }
}

/// Money received: the collection code, what was paid, and the ways to hand the receipt over.
class ReceiptView extends StatelessWidget {
  const ReceiptView(this.r, {super.key});
  final Map r;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final owed = (r['owed'] as num?) ?? 0;
    final first = '${r['name'] ?? ''}'.split(' ').first;
    String has(String k) => '${r[k] ?? ''}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DoneMark('${naira(r['amount'] as num?)} received', 'In the books. ${owed > 0 ? '${naira(owed)} still owed.' : 'Nothing left to pay.'}'),
      if (has('code').isNotEmpty) ...[
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(20)),
          child: Column(children: [
            Text('${first.isEmpty ? 'The customer' : first}’s collection code', style: T.sm.copyWith(color: c.muted)),
            const SizedBox(height: 6),
            Semantics(
              label: has('code').split('').join(' '),
              excludeSemantics: true,
              child: Text(has('code'), style: T.title.copyWith(fontSize: 32, letterSpacing: 2.4, color: c.fg)),
            ),
            const SizedBox(height: 6),
            Text('Shown on the receipt. Needed at pick-up.', style: T.sm.copyWith(color: c.muted)),
          ]),
        ),
      ],
      const SizedBox(height: 24),
      MoneyLines([
        if (has('number').isNotEmpty) ('Receipt', has('number'), false),
        if (has('what').isNotEmpty) ('For', has('what'), false),
        ('Paid by', has('method'), false),
        if (has('into').isNotEmpty && has('method') != 'Cash') ('Paid into', has('into'), false),
        if (has('reference').isNotEmpty) ('Reference', has('reference'), false),
        ('Taken by', '${has('by')}, ${webDate((r['at'] as num?)?.toInt())}', false),
      ]),
      const SizedBox(height: 24),
      Row(children: [
        Expanded(
          child: ZButton('Print', icon: 'printer', block: true, variant: BtnVariant.outline, onPressed: has('invoiceId').isEmpty
              ? null
              : () {
                  Navigator.of(context).pop();
                  openHref(context, '/admin/finance/invoices/${has('invoiceId')}?view=receipt');
                }),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ZButton('WhatsApp', icon: 'whatsapp', block: true, onPressed: has('phone').isEmpty ? null : () => whatsapp(has('phone'), has('message'))),
        ),
      ]),
      const SizedBox(height: 8),
    ]);
  }
}
