import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'page.dart';
import 'router.dart';

/// Two inputs side by side (`grid grid-cols-2 gap-3`).
class Grid2 extends StatelessWidget {
  const Grid2({super.key, required this.children, this.gap = 12});
  final List<Widget> children;
  final double gap;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < children.length; i += 2) ...[
          if (i > 0) SizedBox(height: gap),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: children[i]),
            SizedBox(width: gap),
            Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox.shrink()),
          ]),
        ],
      ]);
}

/// The warning box (`rounded-row bg-warning-bg px-3 py-2 text-sm text-warning-fg`).
class WarningBox extends StatelessWidget {
  const WarningBox(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = toneColorsOf(context, 'warning');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
      child: Text(text, style: T.sm.copyWith(color: fg)),
    );
  }
}

// ───────────────────────────── Approvals ─────────────────────────────

/// /admin/approvals: quotes waiting for this person's approval, oldest first.
class ApprovalsPage extends StatefulWidget {
  const ApprovalsPage({super.key});
  @override
  State<ApprovalsPage> createState() => _ApprovalsPageState();
}

class _ApprovalsPageState extends State<ApprovalsPage> {
  final _page = GlobalKey<DataPageState>();
  String? _busy;

  Future<void> _approve(Map q) async {
    setState(() => _busy = '${q['id']}');
    final ok = await act(context, () => ApiScope.read(context).post('/api/admin/quotes', {'action': 'approve_send', 'quoteId': q['id']}),
        done: q['completes'] == true ? 'Quote approved and sent.' : 'Approval recorded.');
    if (mounted) setState(() => _busy = null);
    if (ok) _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/approvals',
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/approvals') as Map),
        builder: (context, d, _) {
          final c = C.of(context);
          final rows = List<Map>.from(d['items'] ?? const []);
          return [
            const PageTitle('Approvals', sub: 'Quotes waiting for your approval, oldest first.'),
            if (rows.isEmpty)
              ZCard(child: Text('Nothing is waiting for your approval.', style: T.base.copyWith(color: c.muted, height: 1.5)))
            else
              Column(children: [
                for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SizedBox(height: 8), _quote(context, rows[i])],
              ]),
          ];
        },
      );

  Widget _quote(BuildContext context, Map q) {
    final c = C.of(context);
    final items = List<Map>.from(q['items'] ?? const []);
    final ref = '${q['ref']}';
    return ZCard(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.start, spacing: 12, runSpacing: 12, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text.rich(TextSpan(children: [
              TextSpan(
                text: ref,
                style: T.base.copyWith(
                    fontWeight: FontWeight.w600, color: c.fg, decoration: q['canOpen'] == true ? TextDecoration.underline : null),
              ),
              TextSpan(text: '  ${q['divisionLabel'] ?? ''}', style: T.sm.copyWith(color: c.muted)),
            ])),
            Text('${q['line'] ?? ''}', style: T.sm.copyWith(color: c.muted)),
          ]).tapped(q['canOpen'] == true ? () => openHref(context, '/admin/requests/${q['requestId']}') : null),
          Text('${q['total'] ?? ''}', style: T.lg.copyWith(fontWeight: FontWeight.w600, color: c.fg, fontFeatures: T.tabular)),
        ]),
        const SizedBox(height: 12),
        for (var i = 0; i < items.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: c.fg.withValues(alpha: .1)))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Text.rich(TextSpan(style: T.sm.copyWith(color: c.fg), children: [
                  TextSpan(text: '${items[i]['description']} '),
                  TextSpan(text: '× ${items[i]['qty']}', style: TextStyle(color: c.muted)),
                ])),
              ),
              const SizedBox(width: 12),
              Text('${items[i]['amount']}', style: T.sm.copyWith(color: c.fg, fontFeatures: T.tabular)),
            ]),
          ),
        if ('${q['notes'] ?? ''}'.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('${q['notes']}', style: T.sm.copyWith(color: c.muted)),
        ],
        if (q['override'] != null) ...[const SizedBox(height: 8), WarningBox('${q['override']}')],
        const SizedBox(height: 12),
        if (q['ok'] == true)
          Align(
            alignment: Alignment.centerLeft,
            child: ZButton(q['completes'] == true ? 'Approve and send' : 'Approve',
                size: 'sm', icon: 'check', loading: _busy == '${q['id']}', onPressed: _busy != null ? null : () => _approve(q)),
          )
        else
          Text('${q['reason'] ?? ''}', style: T.sm.copyWith(color: c.muted)),
      ]),
    );
  }
}

extension on Widget {
  Widget tapped(VoidCallback? onTap) => onTap == null ? this : GestureDetector(onTap: onTap, child: this);
}

// ───────────────────────────── Customers ─────────────────────────────

/// /admin/customers: everyone who has asked for something, as DataTable cards.
class CustomersPage extends StatelessWidget {
  const CustomersPage({super.key});
  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/customers',
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/customers') as Map),
        builder: (context, d, _) {
          final c = C.of(context);
          return [
            const PageTitle('Customers'),
            DataCards<Map>(
              rows: List<Map>.from(d['items'] ?? const []),
              columns: [
                (
                  label: 'Customer',
                  cell: (r) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${r['name']}'),
                        if ('${r['organisation'] ?? ''}'.isNotEmpty) Text('${r['organisation']}', style: T.xs.copyWith(color: c.muted)),
                      ]),
                ),
                (label: 'Email', cell: (r) => Text('${r['email'] ?? ''}')),
                (label: 'Phone', cell: (r) => Text('${r['phone'] ?? ''}')),
                (label: 'City', cell: (r) => Text('${r['city'] ?? ''}')),
                (label: 'Last request', cell: (r) => Text('${r['lastRequest'] ?? ''}')),
              ],
            ),
          ];
        },
      );
}

// ───────────────────────────── Pricing ─────────────────────────────

/// /admin/pricing: what each product costs and the profit on top; quotes are priced from it.
class PricingPage extends StatefulWidget {
  const PricingPage({super.key});
  @override
  State<PricingPage> createState() => _PricingPageState();
}

class _PricingPageState extends State<PricingPage> {
  final _page = GlobalKey<DataPageState>();
  String _q = '';
  String? _div;

  bool _canEdit(Map d, String div) => d['editDivisions'] == null || List.from(d['editDivisions']).contains(div);

  Future<void> _open(Map d, Map? it) async {
    final key = GlobalKey<_ProductFormState>();
    final valid = ValueNotifier(it != null), busy = ValueNotifier(false);
    final editable = _canEdit(d, '${it?['division'] ?? _div}');
    final changed = await showZDrawer<bool>(
      context,
      title: it?['id'] != null ? 'Edit product' : 'New product',
      body: (ctx) => _ProductForm(key: key, d: d, item: it, division: '$_div', canEdit: (x) => _canEdit(d, x), valid: valid, busy: busy),
      footer: !editable
          ? null
          : (ctx) => [
                if (it?['id'] != null)
                  ListenableBuilder(
                      listenable: busy,
                      builder: (_, _) =>
                          ZButton('Remove', variant: BtnVariant.ghost, onPressed: busy.value ? null : () => key.currentState?.remove())),
                ZButton('Cancel', variant: BtnVariant.outline, onPressed: () => Navigator.of(ctx).pop()),
                ListenableBuilder(
                  listenable: Listenable.merge([valid, busy]),
                  builder: (_, _) => ZButton('Save', onPressed: busy.value || !valid.value ? null : () => key.currentState?.save()),
                ),
              ],
    );
    valid.dispose();
    busy.dispose();
    if (changed == true) _page.currentState?.reload();
  }

  void _calc(Map it) => showZSheet<void>(context, title: '${it['name']}', body: (_) => PriceCalc(item: it, qty: '${it['sampleQty'] ?? 100}'));

  Future<void> _rules(Map d) async {
    final key = GlobalKey<_RulesFormState>();
    final busy = ValueNotifier(false);
    final saved = await showZSheet<bool>(
      context,
      title: 'Pricing rules',
      body: (_) => _RulesForm(key: key, d: d, busy: busy),
      footer: (ctx) => [
        ZButton('Cancel', variant: BtnVariant.outline, onPressed: () => Navigator.of(ctx).pop()),
        ListenableBuilder(
            listenable: busy, builder: (_, _) => ZButton('Save', onPressed: busy.value ? null : () => key.currentState?.save())),
      ],
    );
    busy.dispose();
    if (saved == true) _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/pricing',
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/pricing') as Map),
        builder: (context, d, _) {
          final c = C.of(context);
          final divs = List<Map>.from(d['divisions'] ?? const []);
          final div = _div ?? (divs.isEmpty ? '' : '${divs.first['slug']}');
          _div = div;
          final q = _q.toLowerCase();
          final shown = [
            for (final i in List<Map>.from(d['items'] ?? const []))
              if (i['division'] == div && (q.isEmpty || '${i['name']} ${i['category']}'.toLowerCase().contains(q))) i
          ];
          return [
            const PageTitle('Pricing',
                sub: 'What each product costs you and the profit you add. Quotes use this list to price any quantity automatically.'),
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                if (divs.length > 1)
                  Segmented(
                    items: [for (final x in divs) ('${x['slug']}', '${x['name']}')],
                    current: div,
                    onChanged: (v) => setState(() => _div = v),
                  ),
              ]),
              Row(children: [
                const Spacer(),
                if (d['canRules'] == true) ...[
                  ZButton('Rules', size: 'sm', icon: 'cog', variant: BtnVariant.soft, onPressed: () => _rules(d)),
                  const SizedBox(width: 8),
                ],
                if (_canEdit(d, div)) ZButton('Add product', size: 'sm', icon: 'plus', onPressed: () => _open(d, null)),
              ]),
              const SizedBox(height: 16),
              ZSearchField(hint: 'Search products', onChanged: (v) => setState(() => _q = v)),
              const SizedBox(height: 16),
              if (shown.isEmpty)
                const EmptyState(
                  icon: 'coins',
                  title: 'No products priced yet',
                  body: 'Add a product with what it costs you per unit and the profit you want. Quotes can then be priced in one tap.',
                )
              else
                for (var k = 0; k < shown.length; k++) ...[
                  if (k > 0) const SizedBox(height: 8),
                  ZCard(
                    padding: const EdgeInsets.all(16),
                    onTap: () => _canEdit(d, '${shown[k]['division']}') ? _open(d, shown[k]) : _calc(shown[k]),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text.rich(TextSpan(children: [
                            TextSpan(text: '${shown[k]['name']}', style: T.base.copyWith(fontWeight: FontWeight.w500, color: c.fg)),
                            if (shown[k]['active'] == false) TextSpan(text: '  Hidden', style: T.sm.copyWith(color: c.muted)),
                          ])),
                          Text('${shown[k]['row']?['subtitle'] ?? ''}', style: T.sm.copyWith(color: c.muted)),
                        ]),
                      ),
                      const SizedBox(width: 12),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text('${shown[k]['row']?['total'] ?? ''}',
                            style: T.base.copyWith(fontWeight: FontWeight.w600, color: c.fg, fontFeatures: T.tabular)),
                        Text('${shown[k]['row']?['forQty'] ?? ''}', style: T.xs.copyWith(color: c.muted)),
                      ]),
                    ]),
                  ),
                ],
            ]),
          ];
        },
      );
}

String _s(dynamic v) => v == null ? '' : (v is num && v == v.roundToDouble() ? '${v.round()}' : '$v');

/// The product drawer: the form, then "Try it" priced by the website (POST /api/app/price with the unsaved form).
class _ProductForm extends StatefulWidget {
  const _ProductForm(
      {super.key, required this.d, required this.item, required this.division, required this.canEdit, required this.valid, required this.busy});
  final Map d;
  final Map? item;
  final String division;
  final bool Function(String) canEdit;
  final ValueNotifier<bool> valid, busy;
  @override
  State<_ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<_ProductForm> {
  static const _text = ['name', 'category', 'unit', 'materialPerUnit', 'labourPerUnit', 'setupCost', 'overheadPct', 'profitPct', 'marketPerUnit', 'minQty', 'notes'];
  late final Map<String, TextEditingController> f;
  late String _division;
  late bool _active;
  final List<(TextEditingController, TextEditingController)> _opts = [];

  @override
  void initState() {
    super.initState();
    final it = widget.item;
    f = {
      for (final k in _text)
        k: TextEditingController(text: it == null ? (k == 'unit' ? 'pcs' : '') : _s(it[k])),
    };
    _division = '${it?['division'] ?? widget.division}';
    _active = it?['active'] != false;
    for (final o in List<Map>.from(it?['options'] ?? const [])) {
      _opts.add((TextEditingController(text: '${o['label'] ?? ''}'), TextEditingController(text: _s(o['costPerUnit']))));
    }
    f['name']!.addListener(() => widget.valid.value = f['name']!.text.trim().length >= 2);
  }

  @override
  void dispose() {
    for (final x in f.values) {
      x.dispose();
    }
    for (final (a, b) in _opts) {
      a.dispose();
      b.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> get form => {
        for (final k in _text) k: f[k]!.text,
        'division': _division,
        'active': _active,
        'options': [for (final (a, b) in _opts) {'label': a.text, 'costPerUnit': b.text}],
      };

  Future<void> _post(Map<String, dynamic> body, String done) async {
    widget.busy.value = true;
    final ok = await act(context, () => ApiScope.read(context).post('/api/admin/pricing', body), done: done);
    widget.busy.value = false;
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  void save() => _post({'action': 'item.save', 'id': widget.item?['id'], 'form': form}, 'Saved.');
  void remove() => _post({'action': 'item.delete', 'id': widget.item?['id']}, 'Removed.');

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final def = Map.from(widget.d['defaults'] ?? const {});
    final divs = List<Map>.from(widget.d['divisions'] ?? const []);
    void changed(_) => setState(() {});
    Widget money(String k, String label, [String? hint]) =>
        Field(label: label, hint: hint, child: ZInput(controller: f[k], keyboard: const TextInputType.numberWithOptions(decimal: true), onChanged: changed));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Field(label: 'Product or service', required: true, child: ZInput(controller: f['name'], hint: 'Branded jotter (A5)', onChanged: changed)),
      const SizedBox(height: 16),
      Grid2(children: [
        Field(
          label: 'Division',
          child: ZSelect(
            value: _division,
            title: 'Division',
            options: [for (final x in divs) if (widget.canEdit('${x['slug']}')) (value: '${x['slug']}', label: '${x['name']}')],
            onChanged: (v) => setState(() => _division = v),
          ),
        ),
        Field(label: 'Counted in', hint: 'pcs, copies, sq ft…', child: ZInput(controller: f['unit'], onChanged: changed)),
      ]),
      const SizedBox(height: 16),
      Field(label: 'Group', hint: 'Optional, such as Printed materials or Souvenirs', child: ZInput(controller: f['category'])),
      const SizedBox(height: 16),
      Grid2(children: [
        money('materialPerUnit', 'Materials per unit (₦)', 'Paper, ink, blank items, or what the outside printer charges per unit'),
        money('labourPerUnit', 'Labour per unit (₦)'),
        money('setupCost', 'Setup per job (₦)', 'Design, plates, delivery: paid once per job'),
        money('overheadPct', 'Overheads (%)', 'Leave empty to use the rule (${_s(def['overheadPct'])}%)'),
        money('profitPct', 'Profit (%)', 'Leave empty to use the rule (${_s(def['profitPct'])}%)'),
        money('marketPerUnit', 'Market price per unit (₦)', 'What others charge; for comparison only'),
        money('minQty', 'Smallest order'),
      ]),
      const SizedBox(height: 16),
      Text('Extras the customer can choose', style: T.sm.copyWith(fontWeight: FontWeight.w500, color: c.fg)),
      const SizedBox(height: 8),
      for (var i = 0; i < _opts.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            Expanded(child: ZInput(controller: _opts[i].$1, hint: 'Gold foil logo', onChanged: changed)),
            const SizedBox(width: 8),
            SizedBox(
                width: 128,
                child: ZInput(controller: _opts[i].$2, hint: '₦ per unit', keyboard: const TextInputType.numberWithOptions(decimal: true), onChanged: changed)),
            RoundButton('close', label: 'Remove extra', size: 40, onTap: () => setState(() => _opts.removeAt(i))),
          ]),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: ZButton('Add extra',
            size: 'sm', icon: 'plus', variant: BtnVariant.soft, onPressed: () => setState(() => _opts.add((TextEditingController(), TextEditingController())))),
      ),
      const SizedBox(height: 16),
      Field(label: 'Notes', child: ZInput(controller: f['notes'], lines: 2)),
      const SizedBox(height: 16),
      ZSwitch(value: _active, label: 'Offer this in quotes', onChanged: (v) => setState(() => _active = v)),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.only(top: 16),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Try it', style: T.base.copyWith(fontWeight: FontWeight.w500, color: c.fg)),
          const SizedBox(height: 8),
          PriceCalc(form: form, qty: '${widget.item?['sampleQty'] ?? 100}'),
        ]),
      ),
    ]);
  }
}

/// PriceCalculator: quantity, extras, urgent and design fee, with the price the website works out.
/// `item` is a saved product (priced by id); `form` an unsaved one (priced as it stands).
class PriceCalc extends StatefulWidget {
  const PriceCalc({super.key, this.item, this.form, this.qty = '100'});
  final Map? item;
  final Map<String, dynamic>? form;
  final String qty;
  @override
  State<PriceCalc> createState() => _PriceCalcState();
}

class _PriceCalcState extends State<PriceCalc> {
  late final TextEditingController _qty, _design;
  final List<int> _opts = [];
  bool _urgent = false;
  Map? _v;
  Timer? _t;

  Map get _it => widget.item ?? widget.form ?? const {};

  @override
  void initState() {
    super.initState();
    _qty = TextEditingController(text: widget.qty);
    _design = TextEditingController();
    _calc(now: true);
  }

  // The product form above changed: price it again as it now stands.
  @override
  void didUpdateWidget(PriceCalc old) {
    super.didUpdateWidget(old);
    if (widget.form != null && old.form.toString() != widget.form.toString()) {
      final n = List.from(widget.form!['options'] ?? const []).length;
      _opts.removeWhere((i) => i >= n);
      _calc();
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    _qty.dispose();
    _design.dispose();
    super.dispose();
  }

  void _calc({bool now = false}) {
    _t?.cancel();
    _t = Timer(Duration(milliseconds: now ? 0 : 250), () async {
      try {
        final r = await ApiScope.read(context).post(
            '/api/app/price',
            {
              if (widget.item != null) 'itemId': widget.item!['id'] else 'item': widget.form,
              'qty': int.tryParse(_qty.text) ?? 0,
              'options': _opts,
              'urgent': _urgent,
              'design': int.tryParse(_design.text) ?? 0,
            },
            idempotent: false);
        if (mounted) setState(() => _v = ((r['price']?['qty'] as num?) ?? 0) > 0 ? Map.from(r['view'] as Map) : null);
      } catch (_) {
        if (mounted) setState(() => _v = null);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final unit = '${_it['unit'] ?? ''}'.trim();
    final opts = List<Map>.from(_it['options'] ?? const []).where((o) => '${o['label'] ?? ''}'.trim().isNotEmpty).toList();
    final v = _v;
    Widget line(String k, String val) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            Expanded(child: Text(k, style: T.sm.copyWith(color: c.muted))),
            const SizedBox(width: 12),
            Text(val, style: T.sm.copyWith(color: c.fg, fontFeatures: T.tabular)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Field(
        label: 'Quantity (${unit.isEmpty ? 'units' : unit})',
        child: ZInput(controller: _qty, keyboard: TextInputType.number, onChanged: (_) => _calc()),
      ),
      if (opts.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text('Extras', style: T.sm.copyWith(fontWeight: FontWeight.w500, color: c.fg)),
        const SizedBox(height: 4),
        for (var i = 0; i < opts.length; i++)
          ZCheckbox(
            value: _opts.contains(i),
            label: '${opts[i]['label']} (+₦${_s(num.tryParse('${opts[i]['costPerUnit']}') ?? 0)} each)',
            onChanged: (x) {
              setState(() => x ? _opts.add(i) : _opts.remove(i));
              _calc();
            },
          ),
      ],
      const SizedBox(height: 12),
      ZSwitch(
          value: _urgent,
          label: 'Urgent: needed in under 48 hours',
          onChanged: (x) {
            setState(() => _urgent = x);
            _calc();
          }),
      const SizedBox(height: 12),
      Field(
        label: 'Design fee (₦)',
        hint: 'Leave empty when the customer brings a ready design. Added as its own line.',
        child: ZInput(controller: _design, keyboard: TextInputType.number, onChanged: (_) => _calc()),
      ),
      if (v != null) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final r in List<Map>.from(v['rows'] ?? const [])) line('${r['label']}', '${r['value']}'),
            Container(
              padding: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
              child: line('Our cost', '${v['cost']}'),
            ),
            line('${v['profitLabel']}', '${v['profit']}'),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.only(top: 12),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Price to customer', style: T.sm.copyWith(color: c.fg)),
                    Text('${v['each']}', style: T.xs.copyWith(color: c.muted)),
                  ]),
                ),
                Text('${v['total']}', style: T.xl.copyWith(fontWeight: FontWeight.w600, color: c.fg, fontFeatures: T.tabular)),
              ]),
            ),
            if (v['design'] != null) ...[const SizedBox(height: 4), line('Design (its own line)', '${v['design']}')],
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.only(top: 8),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('${v['floor']}', style: T.xs.copyWith(color: c.muted)),
                const SizedBox(height: 4),
                Text('${v['deposit']}', style: T.xs.copyWith(color: c.muted)),
              ]),
            ),
            if (v['market'] != null) ...[const SizedBox(height: 8), Text('${v['market']}', style: T.xs.copyWith(color: c.muted))],
            for (final w in List.from(v['warnings'] ?? const [])) ...[const SizedBox(height: 8), WarningBox('$w')],
          ]),
        ),
      ],
    ]);
  }
}

/// Pricing rules (directors or settings:business): the rule fields, then the unit price steps.
class _RulesForm extends StatefulWidget {
  const _RulesForm({super.key, required this.d, required this.busy});
  final Map d;
  final ValueNotifier<bool> busy;
  @override
  State<_RulesForm> createState() => _RulesFormState();
}

class _RulesFormState extends State<_RulesForm> {
  late final Map<String, TextEditingController> f;
  late final List<(TextEditingController, TextEditingController)> tiers;
  late final List<Map> fields;

  @override
  void initState() {
    super.initState();
    final rf = Map.from(widget.d['rulesForm'] ?? const {});
    fields = List<Map>.from(widget.d['ruleFields'] ?? const []);
    f = {for (final x in fields) '${x['key']}': TextEditingController(text: '${rf[x['key']] ?? ''}')};
    tiers = [
      for (final t in List<Map>.from(rf['tiers'] ?? const []))
        (TextEditingController(text: '${t['under'] ?? ''}'), TextEditingController(text: '${t['step'] ?? ''}')),
    ];
  }

  @override
  void dispose() {
    for (final x in f.values) {
      x.dispose();
    }
    for (final (a, b) in tiers) {
      a.dispose();
      b.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    widget.busy.value = true;
    final ok = await act(
        context,
        () => ApiScope.read(context).post('/api/admin/pricing', {
              'action': 'rules.save',
              'rulesForm': {
                for (final e in f.entries) e.key: e.value.text,
                'tiers': [for (final (a, b) in tiers) {'under': a.text, 'step': b.text}],
              },
            }),
        done: 'Rules saved.');
    widget.busy.value = false;
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    const num = TextInputType.numberWithOptions(decimal: true);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(
          "These start as the directors' draft rules. Price = job cost + overheads, then profit on top. A product's own overheads or profit, when filled in, win over these.",
          style: T.sm.copyWith(color: c.muted)),
      const SizedBox(height: 16),
      Grid2(children: [
        for (final x in fields)
          Field(
            label: '${x['label']}',
            hint: '${x['hint'] ?? ''}'.isEmpty ? null : '${x['hint']}',
            child: ZInput(controller: f['${x['key']}'], keyboard: num),
          ),
      ]),
      const SizedBox(height: 16),
      Text('Unit price steps (used when the total is not rounded)', style: T.sm.copyWith(fontWeight: FontWeight.w500, color: c.fg)),
      const SizedBox(height: 8),
      for (final (a, b) in tiers)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            Text('Under ₦', style: T.sm.copyWith(color: c.muted)),
            const SizedBox(width: 8),
            Expanded(child: ZInput(controller: a, hint: 'any price', keyboard: TextInputType.number)),
            const SizedBox(width: 8),
            Text('round to ₦', style: T.sm.copyWith(color: c.muted)),
            const SizedBox(width: 8),
            Expanded(child: ZInput(controller: b, keyboard: TextInputType.number)),
          ]),
        ),
    ]);
  }
}
