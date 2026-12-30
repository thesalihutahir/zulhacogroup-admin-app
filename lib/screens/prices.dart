import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/pictures.dart';
import '../ui/rows.dart';
import 'money_parts.dart' show AmountBox;
import 'page.dart';
import 'router.dart';
import 'take_payment.dart' show Choice, ErrorBox;

// Prices and Price rules (components/admin/pricing on the website, approved 29 Dec 2026). A director types what an item
// sells for; the website works out what a customer pays (POST /api/app/price).

bool _mayEdit(Map d, String division) => d['editDivisions'] == null || List.from(d['editDivisions']).contains(division);
Future<Map<String, dynamic>> _load(BuildContext ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/pricing') as Map);

/// /admin/pricing: every item with its price. Tap one to change it, or, for staff who do not set prices, to see what a
/// customer pays.
class PricesPage extends StatefulWidget {
  const PricesPage({super.key, this.division});
  final String? division;
  @override
  State<PricesPage> createState() => _PricesPageState();
}

class _PricesPageState extends State<PricesPage> {
  final _page = GlobalKey<DataPageState>();
  String _q = '';
  late String? _div = widget.division;

  Future<void> _go(String href) async {
    await openHref(context, href);
    if (mounted) _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/pricing',
        gap: 14,
        load: _load,
        builder: (context, d, _) {
          final divs = List<Map>.from(d['divisions'] ?? const []);
          final div = divs.any((x) => x['slug'] == _div) ? _div! : '${divs.firstOrNull?['slug'] ?? ''}';
          final own = _mayEdit(d, div), q = _q.trim().toLowerCase();
          final shown = [
            for (final i in List<Map>.from(d['items'] ?? const []))
              if (i['division'] == div && (q.isEmpty || '${i['name']}'.toLowerCase().contains(q))) i
          ];
          return [
            PageHeader(title: 'Prices', actions: [
              if (d['canRules'] == true) RoundButton('cog', label: 'Price rules', filled: true, onTap: () => _go('/admin/pricing/rules')),
              if (own) RoundButton('plus', label: 'Add an item', primary: true, onTap: () => _go('/admin/pricing?item=new&division=$div')),
            ]),
            ZSearchField(pill: true, hint: 'Search items', onChanged: (v) => setState(() => _q = v)),
            if (divs.length > 1)
              Segmented(
                items: [for (final x in divs) ('${x['slug']}', '${x['name']}')],
                current: div,
                onChanged: (v) => setState(() => _div = v),
              ),
            if (shown.isEmpty)
              EmptyState(
                icon: 'quote',
                title: q.isNotEmpty ? 'Nothing by that name' : 'No prices yet',
                body: q.isNotEmpty
                    ? 'Try a shorter word.'
                    : own
                        ? 'Add an item with its name and its price. New jobs, quotes and online requests then use it.'
                        : 'Items appear here once a director adds them.',
              )
            else
              Items(children: [
                for (final it in shown)
                  Item(
                    title: '${it['name']}',
                    sub: '${it['row']?['sub'] ?? ''}',
                    value: '${it['row']?['value'] ?? ''}',
                    unit: '${it['row']?['unit'] ?? ''}',
                    trail: ZIcon('right', size: 14, color: C.of(context).muted),
                    onTap: () => _go('/admin/pricing?${Uri(queryParameters: {'item': '${it['id']}'}).query}'),
                  ),
              ]),
          ];
        },
      );
}

typedef _Row = (TextEditingController, TextEditingController);

/// One item of the price list, new (`item=new`) or saved.
class PriceItemPage extends StatefulWidget {
  const PriceItemPage({super.key, required this.id, this.division = ''});
  final String id, division;
  @override
  State<PriceItemPage> createState() => _PriceItemPageState();
}

class _PriceItemPageState extends State<PriceItemPage> {
  final _name = TextEditingController(), _cost = TextEditingController();
  final List<_Row> _prices = [], _extras = [];
  String _division = '', _sold = 'number', _error = '';
  String _group = '';
  List<String> _pictures = [];
  bool _sending = false;
  bool _online = true, _table = false, _ready = false, _dirty = false, _busy = false;

  bool get _new => widget.id == 'new';
  bool get _size => _sold == 'size';
  String get _each => _size ? 'a sq ft' : 'each';

  static _Row _row([Object? a, Object? b]) =>
      (TextEditingController(text: a is num ? moneyText(a) : '${a ?? ''}'), TextEditingController(text: moneyText(b)));

  @override
  void dispose() {
    _name.dispose();
    _cost.dispose();
    for (final (a, b) in [..._prices, ..._extras]) {
      a.dispose();
      b.dispose();
    }
    super.dispose();
  }

  void _start(Map d, Map? it) {
    if (_ready) return;
    _ready = true;
    final divs = List<Map>.from(d['divisions'] ?? const []);
    _division = '${it?['division'] ?? (widget.division.isNotEmpty ? widget.division : (divs.firstOrNull?['slug'] ?? ''))}';
    if (it != null) {
      _name.text = '${it['name'] ?? ''}';
      _sold = '${it['sold'] ?? 'number'}';
      _cost.text = moneyText(it['cost']);
      _online = it['online'] != false;
      _group = '${it['group'] ?? ''}';
      _pictures = List<String>.from(it['images'] ?? const []);
      _prices.addAll([for (final p in List<Map>.from(it['prices'] ?? const [])) _row(p['from'], p['each'])]);
      _extras.addAll([for (final o in List<Map>.from(it['options'] ?? const [])) _row(o['label'], o['price'])]);
    }
    // One plain price until they ask for cheaper bigger orders, or a smallest order is set.
    _table = _prices.length > 1 || (_prices.isNotEmpty && moneyOf(_prices.first.$1.text) > 1);
    if (_prices.isEmpty) _prices.add(_row(1));
  }

  void _set([VoidCallback? change]) => setState(() {
        change?.call();
        _dirty = true;
        _error = '';
      });

  void _drop(List<_Row> all, int i) => _set(() {
        final (a, b) = all.removeAt(i);
        disposeLater([a, b]);
      });

  /// lib/core/pricing.js suggestedPrice: a round figure, never below cost plus the rule.
  num _suggested(Map d) {
    final x = moneyOf(_cost.text) * (1 + ((d['suggestPct'] as num?) ?? 43) / 100);
    if (x <= 0 || _prices.any((p) => p.$2.text.isNotEmpty)) return 0;
    final step = x < 50 ? 1 : x < 1000 ? 5 : x < 10000 ? 50 : 100;
    return ((x * 100).round() / 100 / step - 1e-9).ceil() * step;
  }

  /// The website pages an item of this division can show on. None on a website from before January 2027.
  List<Map> _groups(Map d) => List<Map>.from((d['groups'] as Map?)?[_division] ?? const []);

  Future<void> _save(Map d) async {
    if (_online && _groups(d).isNotEmpty && !_groups(d).any((g) => g['slug'] == _group)) {
      return toast(context, 'Choose where customers find it on the website.', error: true);
    }
    setState(() => (_busy = true, _error = ''));
    try {
      await ApiScope.read(context).post('/api/admin/pricing', {
        'action': 'item.save',
        if (!_new) 'id': widget.id,
        'item': {
          'name': _name.text,
          'division': _division,
          'sold': _sold,
          'cost': _cost.text,
          'prices': [for (final (a, b) in _prices) {'from': a.text, 'each': b.text}],
          'options': [for (final (a, b) in _extras) {'label': a.text, 'price': b.text}],
          'online': _online,
          if (d['groups'] != null) ...{'group': _group, 'images': _pictures},
        },
      });
      if (!mounted) return;
      toast(context, 'Saved.');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => (_error = '$e', _busy = false));
    }
  }

  Future<void> _remove() async {
    if (!await confirmSheet(context,
        title: 'Remove ${_name.text}?', message: 'It leaves the price list. Old quotes and jobs keep it.', confirmLabel: 'Remove', danger: true)) {
      return;
    }
    if (!mounted) return;
    final ok = await act(context, () => ApiScope.read(context).post('/api/admin/pricing', {'action': 'item.delete', 'id': widget.id}), done: 'Removed.');
    if (ok && mounted) Navigator.of(context).pop();
  }

  Future<void> _leave() async {
    final go = await confirmSheet(context, title: 'Leave without saving?', message: 'What you changed here is not saved.', confirmLabel: 'Leave');
    if (go && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_dirty,
        onPopInvokedWithResult: (gone, _) => gone ? null : _leave(),
        child: DataPage(
          path: '/admin/pricing',
          load: _load,
          builder: (context, d, _) {
            final it = List<Map>.from(d['items'] ?? const []).where((x) => x['id'] == widget.id).firstOrNull;
            if (!_new && it == null && !_ready) {
              return const [
                PageHeader(title: 'Prices', back: true),
                EmptyState(icon: 'quote', title: 'This item is no longer on the list'),
              ];
            }
            if (!_new && it != null && !_mayEdit(d, '${it['division']}')) {
              return [PageHeader(title: '${it['name']}', back: true), PriceAsk(key: _ask, item: it)];
            }
            _start(d, it);
            return [
              PageHeader(title: _new ? 'New item' : '${it?['name'] ?? _name.text}', back: true, actions: [
                if (!_new) RoundButton('trash', label: 'Remove', filled: true, onTap: _busy ? null : _remove),
              ]),
              SoftFields(child: ZCard(child: _form(context, d))),
              ZCard(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [

                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Customers can order this online', style: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: C.of(context).fg)),
                      Text('Shows on the website with an order button', style: T.sm.copyWith(fontSize: 13, color: C.of(context).muted)),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  Semantics(label: 'Customers can order this online', child: ZSwitch(value: _online, onChanged: (v) => _set(() => _online = v))),
                ]),
                  if (_online && _groups(d).isNotEmpty) ...[
                    const SizedBox(height: 16),
                    SoftFields(
                      child: Field(
                        label: 'Where customers find it',
                        child: ZSelect(
                          value: _group,
                          title: 'Where customers find it',
                          placeholder: 'Choose a page',
                          options: [for (final g in _groups(d)) (value: '${g['slug']}', label: '${g['title']}')],
                          onChanged: (v) => _set(() => _group = v),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    PicturePicker(
                      label: 'Sample pictures',
                      hint: 'The first one shows on the website’s card.',
                      folder: 'products',
                      value: _pictures,
                      onChanged: (v) => _set(() => _pictures = v),
                      onBusy: (v) => setState(() => _sending = v),
                    ),
                    const SizedBox(height: 4),
                  ],
                ]),
              ),
              if (!_new) const Hint('Old quotes keep their old price.'),
              if (_error.isNotEmpty) ErrorBox(_error),
            ];
          },
          foot: (context, d, _) {
            final it = List<Map>.from(d['items'] ?? const []).where((x) => x['id'] == widget.id).firstOrNull;
            if (_new || (it != null && _mayEdit(d, '${it['division']}'))) {
              return FootBar([ZButton(_new ? 'Save' : 'Save price', block: true, loading: _busy, onPressed: _busy || _sending ? null : () => _save(d))]);
            }
            if (it == null || !ApiScope.read(context).can('requests:create')) return null;
            return FootBar([
              ZButton('Start a job with this', block: true, onPressed: () {
                final a = _ask.currentState;
                openHref(
                    context,
                    '/admin/jobs/new?${Uri(queryParameters: {
                          'division': '${it['division']}',
                          'item': widget.id,
                          'qty': '${a?.qty ?? 1}',
                          if (a?.size != null) 'size': '${a!.size!['w']}x${a.size!['h']}',
                          if (a != null && a.options.isNotEmpty) 'extras': a.options.join('.'),
                        }).query}');
              }),
            ]);
          },
        ),
      );
  final _ask = GlobalKey<PriceAskState>();


  Widget _add(String label, VoidCallback onTap) {
    return Align(alignment: Alignment.centerLeft, child: ZButton(label, icon: 'plus', size: 'sm', variant: BtnVariant.ghost, onPressed: onTap));
  }

  Widget _gain(String each) {
    final p = moneyOf(each), cost = moneyOf(_cost.text), x = ((p - cost) * 100).round() / 100, on = _size ? 'on each sq ft' : 'on each';
    if (p <= 0 || cost <= 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
      child: Text(x > 0 ? 'You make ${naira(x)} $on' : x < 0 ? 'You lose ${naira(-x)} $on' : 'You make nothing $on',
          style: T.sm.copyWith(fontSize: 13, fontWeight: FontWeight.w500, color: toneColorsOf(context, x > 0 ? 'success' : 'warning').$2)),
    );
  }

  Widget _three(Widget a, Widget b, Widget? cross, {int first = 100}) => Row(children: [
        Expanded(flex: first, child: a),
        const SizedBox(width: 10),
        Expanded(flex: 100, child: b),
        SizedBox(width: 48, child: cross == null ? null : Align(alignment: Alignment.centerRight, child: cross)),
      ]);

  Widget _form(BuildContext context, Map d) {
    final c = C.of(context), suggested = _suggested(d), plain = _prices.first;
    final bold = T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w500, color: c.fg);
    const gap = SizedBox(height: 16);
    final line = Divider(height: 1, color: c.line.withValues(alpha: .6));
    Widget money(TextEditingController t, String label, {String hint = '0'}) =>
        Semantics(label: label, child: ZInput(controller: t, money: true, sign: true, hint: hint, onChanged: (_) => _set()));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Field(label: 'Name', child: ZInput(controller: _name, hint: _size ? 'Flex banner' : 'A5 flyer, both sides', onChanged: (_) => _set())),
      gap,
      if (_new) ...[
        Field(
          label: 'Sold',
          child: Choice(
            label: 'Sold',
            soft: true,
            value: _sold,
            options: const [(value: 'number', label: 'By number'), (value: 'size', label: 'By size')],
            onChanged: (v) => _set(() => _sold = v),
          ),
        ),
        gap,
      ],
      if (_table) ...[
        Row(children: [
          Expanded(child: Text('What it costs us, $_each', style: T.base.copyWith(fontSize: 15, color: c.fg))),
          const SizedBox(width: 12),
          SizedBox(width: 124, child: money(_cost, 'What it costs us, $_each')),
        ]),
        gap,
        line,
        gap,
        ExcludeSemantics(child: _three(Text(_size ? 'From (sq ft)' : 'From', style: bold), Text('Price $_each', style: bold), null)),
        for (var i = 0; i < _prices.length; i++) ...[
          const SizedBox(height: 10),
          _three(
            Semantics(label: 'Price ${i + 1}, from', child: ZInput(controller: _prices[i].$1, money: true, onChanged: (_) => _set())),
            money(_prices[i].$2, 'Price ${i + 1}, $_each'),
            _prices.length < 2 ? null : RoundButton('cross', label: 'Remove price ${i + 1}', tint: c.muted, onTap: () => _drop(_prices, i)),
          ),
          _gain(_prices[i].$2.text),
        ],
        const SizedBox(height: 6),
        if (_prices.length < 10) _add('Add a quantity', () => _set(() => _prices.add(_row()))),
      ] else ...[
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Field(label: _size ? 'Costs us, a sq ft' : 'Costs us, each', child: money(_cost, 'Costs us', hint: 'If you know it'))),
          const SizedBox(width: 12),
          Expanded(child: Field(label: _size ? 'Price, a sq ft' : 'Price each', child: money(plain.$2, 'Price'))),
        ]),
        if (suggested > 0)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Builder(builder: (context) {
              final (bg, fg) = toneColorsOf(context, 'info');
              final style = T.base.copyWith(fontSize: 15, color: fg), strong = style.copyWith(fontWeight: FontWeight.w600);
              return Material(
                color: bg,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _set(() => plain.$2.text = moneyText(suggested)),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 50),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(children: [
                      Expanded(child: Text.rich(TextSpan(text: 'Suggested price ', children: [TextSpan(text: naira(suggested), style: strong)]), style: style)),
                      Text('Use it', style: strong),
                    ]),
                  ),
                ),
              );
            }),
          )
        else
          _gain(plain.$2.text),
      ],
      gap,
      line,
      const SizedBox(height: 6),
      if (!_table) _add('Cheaper for bigger orders', () => _set(() {
              _table = true;
              _prices.add(_row());
            })),
      if (_extras.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('Extras, price for each piece', style: bold),
        for (var i = 0; i < _extras.length; i++) ...[
          const SizedBox(height: 10),
          _three(
            first: 135,
            Semantics(label: 'Extra ${i + 1}', child: ZInput(controller: _extras[i].$1, hint: 'Folding', onChanged: (_) => _set())),
            money(_extras[i].$2, 'Extra ${i + 1}, price each'),
            RoundButton('cross', label: 'Remove extra ${i + 1}', tint: c.muted, onTap: () => _drop(_extras, i)),
          ),
        ],
        const SizedBox(height: 6),
      ],
      if (_extras.length < 20) _add(_extras.isEmpty ? 'Extras, such as gold foil' : 'Add an extra', () => _set(() => _extras.add(_row()))),
    ]);
  }
}

/// Width and height in feet, for an item sold by size.
class SizeFields extends StatelessWidget {
  const SizeFields({super.key, required this.w, required this.h, required this.onChanged});
  final TextEditingController w, h;
  final VoidCallback onChanged;

  static num _n(TextEditingController t) => num.tryParse(t.text.trim().replaceAll(',', '.')) ?? 0;

  /// { w, h }, or null until both are there.
  static Map<String, num>? of(TextEditingController w, TextEditingController h) => _n(w) > 0 && _n(h) > 0 ? {'w': _n(w), 'h': _n(h)} : null;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, (t, label)) in [(w, 'Width (ft)'), (h, 'Height (ft)')].indexed) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(
            child: Field(
                label: label,
                child: ZInput(controller: t, keyboard: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => onChanged())),
          ),
        ],
      ]);
}

/// How many, the size, extras and urgent; the price, worked out by the website, stands above them (PriceCheck.jsx).
/// [design]: also asks for a design fee. [start]: { qty, size, options, urgent } to open with. [onPrice]: the lines for a
/// quote each time the price changes, empty while there is none.
class PriceAsk extends StatefulWidget {
  const PriceAsk({super.key, required this.item, this.design = false, this.start = const {}, this.onPrice});
  final Map item, start;
  final bool design;
  final ValueChanged<List<Map>>? onPrice;
  @override
  State<PriceAsk> createState() => PriceAskState();
}

class PriceAskState extends State<PriceAsk> {
  late final _qty = TextEditingController(text: moneyText(widget.start['qty'] ?? _least));
  late final _w = TextEditingController(text: '${widget.start['size']?['w'] ?? ''}'), _h = TextEditingController(text: '${widget.start['size']?['h'] ?? ''}');
  final _design = TextEditingController();
  late List<int> options = [for (final x in List.from(widget.start['options'] ?? const [])) x as int];
  late bool urgent = widget.start['urgent'] == true;
  Map? _v;
  num _total = 0;
  String _error = '';
  Timer? _t;
  int _asked = 0;

  bool get _size => widget.item['sold'] == 'size';
  num get _least => _size ? 1 : (widget.item['fromQty'] as num?) ?? (widget.item['minQty'] as num?) ?? 1;
  int get qty => moneyOf(_qty.text).round();
  Map<String, num>? get size => _size ? SizeFields.of(_w, _h) : null;

  @override
  void initState() {
    super.initState();
    _calc(now: true);
  }

  @override
  void dispose() {
    _t?.cancel();
    for (final x in [_qty, _w, _h, _design]) {
      x.dispose();
    }
    super.dispose();
  }

  void _calc({bool now = false}) {
    _t?.cancel();
    final ask = ++_asked;
    widget.onPrice?.call(const []); // the old price no longer fits what is typed
    if (!now) setState(() {});
    if (qty < 1 || (_size && size == null)) {
      _v = null;
      return;
    }
    _t = Timer(Duration(milliseconds: now ? 0 : 250), () async {
      try {
        final r = await ApiScope.read(context).post(
            '/api/app/price',
            {'itemId': widget.item['id'], 'qty': qty, 'options': options, 'urgent': urgent, 'design': widget.design ? moneyOf(_design.text) : 0, 'size': ?size},
            idempotent: false);
        if (!mounted || ask != _asked) return;
        setState(() {
          _error = '';
          _v = Map.from(r['view'] as Map? ?? const {});
          _total = (r['price']?['jobTotal'] as num?) ?? 0;
        });
        widget.onPrice?.call(List<Map>.from(r['lines'] ?? const []));
      } catch (e) {
        if (mounted && ask == _asked) setState(() => (_v = null, _error = '$e'));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context), v = _v, extras = List<Map>.from(widget.item['options'] ?? const []);
    final soft = T.sm.copyWith(color: c.onHeroSoft);
    const gap = SizedBox(height: 16);
    final line = Divider(height: 1, color: c.onHero.withValues(alpha: .15));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(
        liveRegion: true,
        child: ZCard(
          radius: 28,
          color: c.hero,
          padding: const EdgeInsets.all(22),
          child: v == null || _total <= 0
              ? Text(
                  _error.isNotEmpty
                      ? _error
                      : _size
                          ? 'Type the size and how many to see the price.'
                          : 'Type how many to see the price.',
                  style: T.base.copyWith(color: c.onHeroSoft))
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final (i, r) in List<Map>.from(v['rows'] ?? const []).indexed) ...[
                    Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 0 : 12, bottom: 12),
                      child: Row(children: [
                        Expanded(child: Text('${r['label']}', style: soft)),
                        const SizedBox(width: 12),
                        Text('${r['value']}', style: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: c.onHero, fontFeatures: T.tabular)),
                      ]),
                    ),
                    line,
                  ],
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Padding(padding: const EdgeInsets.only(bottom: 5), child: Text('Customer pays', style: T.base.copyWith(fontSize: 15, color: c.onHeroSoft))),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text('${v['total']}',
                              style: T.title.copyWith(fontSize: 34, height: 1.2, letterSpacing: -1.3, color: c.onHero, fontFeatures: T.tabular)),
                        ),
                      ),
                    ]),
                  ),
                ]),
        ),
      ),
      const SizedBox(height: 12),
      SoftFields(
        child: ZCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_size) ...[SizeFields(w: _w, h: _h, onChanged: _calc), gap],
            Field(
              label: 'How many?',
              error: v?['warning'] as String?,
              child: ZInput(controller: _qty, money: true, onChanged: (_) => _calc()),
            ),
            for (var i = 0; i < extras.length; i++) ...[
              gap,
              ZCheckbox(
                value: options.contains(i),
                label: '${extras[i]['label']}, ${naira(extras[i]['price'] as num?)} each',
                onChanged: (on) {
                  options = on ? ([...options, i]..sort()) : [for (final x in options) if (x != i) x];
                  _calc();
                },
              ),
            ],
            gap,
            Row(children: [
              Expanded(child: Text('Needed in under 48 hours', style: T.base.copyWith(fontSize: 15, color: c.fg))),
              Semantics(
                label: 'Needed in under 48 hours',
                child: ZSwitch(
                    value: urgent,
                    onChanged: (on) {
                      urgent = on;
                      _calc();
                    }),
              ),
            ]),
            if (widget.design) ...[
              gap,
              Field(label: 'Design fee', hint: 'Only when we make the design.', child: ZInput(controller: _design, money: true, sign: true, hint: '0', onChanged: (_) => _calc())),
            ],
          ]),
        ),
      ),
    ]);
  }
}

/// /admin/pricing/rules: seven lines, one number each. For directors.
class PriceRulesPage extends StatefulWidget {
  const PriceRulesPage({super.key});
  @override
  State<PriceRulesPage> createState() => _PriceRulesPageState();
}

class _PriceRulesPageState extends State<PriceRulesPage> {
  final _page = GlobalKey<DataPageState>();

  Future<void> _open(Map r) async {
    final ok = await showZSheet<bool>(context, title: '${r['title']}', body: (_) => _RuleForm(r));
    if (ok == true) _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/pricing/rules',
        gap: 0,
        load: _load,
        builder: (context, d, _) => [
          PageHeader(title: 'Price rules', sub: d['canRules'] == true ? 'Tap one to change it' : null),
          if (d['canRules'] != true)
            const EmptyState(icon: 'lock', title: 'Only a director can change the price rules')
          else
            for (final (i, g) in List<Map>.from(d['rules'] ?? const []).indexed)
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Head('${g['title']}', top: i == 0 ? 0 : 22),
                Items(children: [
                  for (final r in List<Map>.from(g['rows'] ?? const []))
                    Item(title: '${r['title']}', sub: '${r['sub'] ?? ''}', value: '${r['shown']}', onTap: () => _open(r)),
                ]),
              ]),
        ],
      );
}

class _RuleForm extends StatefulWidget {
  const _RuleForm(this.r);
  final Map r;
  @override
  State<_RuleForm> createState() => _RuleFormState();
}

class _RuleFormState extends State<_RuleForm> {
  late final _v = TextEditingController(text: moneyText(widget.r['value']));
  bool _busy = false;

  @override
  void dispose() {
    _v.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final ok = await act(
        context,
        () => ApiScope.read(context).post('/api/admin/pricing', {
              'action': 'rules.save',
              'rules': {'${widget.r['key']}': moneyOf(_v.text)},
            }));
    if (!mounted) return;
    if (ok) return Navigator.of(context).pop(true);
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.r, c = C.of(context), n = moneyOf(_v.text), days = r['kind'] == 'days', e = r['example'] as Map?;
    final wrong = _v.text.isEmpty ||
        n < ((r['min'] as num?) ?? 0) ||
        n > ((r['max'] as num?) ?? double.infinity) ||
        (days && n != n.round());
    final big = T.title.copyWith(fontSize: 28, height: 1.2, letterSpacing: -.56, color: c.fg, fontFeatures: T.tabular);
    return SoftFields(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text('${r['help'] ?? ''}', style: T.base.copyWith(color: c.muted)),
        const SizedBox(height: 16),
        if (r['kind'] == 'money')
          AmountBox(controller: _v, label: '${r['title']}', onChanged: () => setState(() {}))
        else
          Builder(
            builder: (context) => Semantics(
              label: '${r['title']}, ${days ? 'days' : 'percent'}',
              child: TextField(
                controller: _v,
                keyboardType: TextInputType.numberWithOptions(decimal: !days),
                inputFormatters: const [MoneyTyping()],
                onChanged: (_) => setState(() {}),
                style: big,
                decoration: zInputDecoration(context).copyWith(
                  suffixIconConstraints: const BoxConstraints(),
                  suffixIcon: Padding(
                    padding: const EdgeInsets.only(right: 18),
                    child: Text(days ? (n == 1 ? 'day' : 'days') : '%', style: T.section.copyWith(color: c.muted)),
                  ),
                ),
              ),
            ),
          ),
        if (e != null && !wrong) ...[
          const SizedBox(height: 16),
          Text('${e['text']}'.replaceAll('{x}', naira((e['base'] as num) * ((e['plus'] == true ? 1 : 0) + n / 100))),
              style: T.base.copyWith(color: c.fg, fontFeatures: T.tabular)),
        ],
        const SizedBox(height: 18),
        ZButton('Save', block: true, loading: _busy, onPressed: wrong || _busy ? null : _save),
      ]),
    );
  }
}
