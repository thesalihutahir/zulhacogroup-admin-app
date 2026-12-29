import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/sound.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'page.dart';
import 'prices.dart' show SizeFields;
import 'request_detail.dart' show kFileTypes;
import 'router.dart';
import 'take_payment.dart' show ErrorBox, MoneyLines, moneyOf;

const _other = 'other';
String qtyText(num n) => naira(n).substring(1);

/// One thing the customer needs: from the price list (priced by the website), or typed by hand.
class _Need {
  String id = '';
  final text = TextEditingController(), qty = TextEditingController(), each = TextEditingController();
  final w = TextEditingController(), h = TextEditingController(); // feet, for an item sold by size
  bool bySize = false;
  Map<String, num>? get size => bySize ? SizeFields.of(w, h) : null;
  List<int> opts = [];
  // What the website worked out for this item, quantity and extras; [asked] is the question it answers.
  String asked = '';
  List<Map> priced = const [];
  num deposit = 0;
  num? tooSmall; // the smallest order, when this is under it
  void drop() => disposeLater([text, qty, each, w, h]); // taken off a page that is still open
  void dispose() {
    text.dispose();
    qty.dispose();
    each.dispose();
    w.dispose();
    h.dispose();
  }
}

/// /admin/jobs/new (NewJob.jsx): a walk-in job on one screen: who, what, how many, when. Then send the price or take
/// the payment. Data: GET /api/app/jobs/new; prices: POST /api/app/price; saving: POST /api/admin/jobs.
class NewJobPage extends StatefulWidget {
  const NewJobPage({super.key, this.leadId, this.customerId, this.name = '', this.email = '', this.start = const {}});
  final String? leadId, customerId;
  final String name, email; // someone who wrote to us and is not a customer yet
  final Map<String, String> start; // from Prices: division, item, qty, size (6x4) and extras (0.1)
  @override
  State<NewJobPage> createState() => _NewJobPageState();
}

class _NewJobPageState extends State<NewJobPage> {
  final _name = TextEditingController(), _phone = TextEditingController(), _email = TextEditingController(), _org = TextEditingController();
  final _notes = TextEditingController(), _design = TextEditingController();
  bool _known = false, _fresh = false, _ready = false, _urgent = false, _more = false;
  String _division = '', _due = '', _source = 'walk-in', _busy = '', _error = '', _priceError = '';
  List<_Need> _items = [_Need()];
  final List<PlatformFile> _files = [];
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    for (final x in [_name, _phone, _email, _org, _notes, _design]) {
      x.dispose();
    }
    for (final i in _items) {
      i.dispose();
    }
    super.dispose();
  }

  void _start(Map d) {
    if (_ready) return;
    _ready = true;
    final lead = d['lead'] as Map?, cust = d['customer'] as Map?;
    final divs = List<Map>.from(d['divisions'] ?? const []);
    final from = cust ?? lead ?? const {};
    _name.text = '${from['name'] ?? widget.name}';
    _phone.text = '${from['phone'] ?? ''}';
    _email.text = '${cust?['email'] ?? widget.email}';
    _org.text = '${cust?['organisation'] ?? ''}';
    _known = cust != null;
    _fresh = lead != null && cust == null;
    _division = lead != null && divs.any((x) => x['slug'] == lead['division']) ? '${lead['division']}' : '${divs.firstOrNull?['slug'] ?? ''}';
    final s = widget.start;
    if (lead == null && divs.any((x) => x['slug'] == s['division'])) _division = s['division']!;
    final item = _list(d).where((x) => x['id'] == s['item']).firstOrNull;
    if (item != null) {
      final n = _items.first, size = RegExp(r'^([\d.]{1,6})x([\d.]{1,6})$').firstMatch(s['size'] ?? '');
      n.id = '${item['id']}';
      n.bySize = item['sold'] == 'size';
      n.qty.text = s['qty'] ?? '1';
      n.w.text = size?.group(1) ?? '';
      n.h.text = size?.group(2) ?? '';
      final many = List.from(item['options'] ?? const []).length;
      n.opts = [for (final x in (s['extras'] ?? '').split('.')) ?int.tryParse(x)].where((x) => x < many).toList();
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _calc() : null);
    }
    if (lead != null) {
      _source = 'website';
      _more = true;
      _notes.text = '${lead['need'] ?? ''}';
    }
  }

  List<Map> _list(Map d) => [for (final x in List<Map>.from(d['priceList'] ?? const [])) if (x['division'] == _division) x];

  String _question(_Need n) => '${n.id}|${n.qty.text}|${n.size}|${n.opts.join(',')}|$_urgent';

  /// Ask the website for the price of every item that changed, a moment after the last key press.
  void _calc() {
    _t?.cancel();
    setState(() => _priceError = '');
    _t = Timer(const Duration(milliseconds: 250), () async {
      final api = ApiScope.read(context);
      for (final n in [..._items]) {
        final q = _question(n), qty = moneyOf(n.qty.text).round();
        if (n.id.isEmpty || n.id == _other || qty < 1 || n.asked == q || (n.bySize && n.size == null)) continue;
        try {
          final r = await api.post('/api/app/price', {'itemId': n.id, 'qty': qty, 'options': n.opts, 'urgent': _urgent, 'size': ?n.size}, idempotent: false);
          if (!mounted) return;
          if (_question(n) != q) continue; // changed again while waiting: the next run asks for it
          setState(() {
            n.asked = q;
            n.priced = List<Map>.from(r['lines'] ?? const []);
            n.deposit = (r['price']?['deposit'] as num?) ?? 0;
            n.tooSmall = r['price']?['tooSmall'] as num?;
          });
        } catch (e) {
          if (mounted) setState(() => _priceError = '$e');
        }
      }
    });
  }

  /// The lines of the sale. An item from the list has none until its price is back.
  List<Map<String, dynamic>> _lines(Map d) {
    final list = _list(d);
    final out = <Map<String, dynamic>>[];
    for (final n in _items) {
      if (n.id.isNotEmpty && n.id != _other) {
        if (n.bySize && n.size == null) {
          // No size yet: no price, but the job can be saved.
          final x = list.where((x) => x['id'] == n.id).firstOrNull;
          if (moneyOf(n.qty.text) >= 1) out.add({'description': '${x?['name'] ?? ''}', 'qty': moneyOf(n.qty.text).round(), 'unitPrice': 0});
          continue;
        }
        if (n.asked != _question(n)) continue;
        for (final l in n.priced) {
          out.add({
            'description': l['description'],
            'qty': l['qty'],
            'unitPrice': l['unitPrice'],
            'priceItemId': n.id,
            'options': n.opts,
            'urgent': _urgent,
            'size': ?n.size,
          });
        }
      } else if ((list.isEmpty || n.id == _other) && n.text.text.trim().isNotEmpty) {
        final q = moneyOf(n.qty.text);
        out.add({'description': n.text.text.trim(), 'qty': q > 0 ? q : 1, 'unitPrice': moneyOf(n.each.text)});
      }
    }
    final fee = moneyOf(_design.text), min = (d['designMin'] as num?) ?? 0;
    if (fee > 0) out.add({'description': 'Design', 'qty': 1, 'unitPrice': fee > min ? fee : min, 'kind': 'design'});
    return out;
  }

  bool get _waiting => _items.any((n) => n.id.isNotEmpty && n.id != _other && (!n.bySize || n.size != null) && moneyOf(n.qty.text) >= 1 && n.asked != _question(n));

  Future<void> _go(String next, Map d) async {
    final api = ApiScope.read(context), lines = _lines(d);
    setState(() => (_busy = next, _error = ''));
    try {
      final what = lines.map((l) => l['description']).join(', ');
      final r = await api.post('/api/admin/jobs', {
        'next': next,
        'division': _division,
        'source': _source,
        'contact': {
          'name': _name.text.trim(),
          'phone': _phone.text.trim(),
          'email': _email.text.trim(),
          'organisation': _org.text.trim().isEmpty ? null : _org.text.trim(),
        },
        'items': next == 'request' ? const [] : lines,
        if (next == 'request') 'summary': what.length > 140 ? what.substring(0, 140) : what,
        'deadline': _due.isEmpty ? null : _due,
        'notes': _notes.text,
        'leadId': (d['lead'] as Map?)?['id'],
      });
      // The job is saved. A file that fails to upload is reported, and can be added again on the job.
      var failed = 0;
      for (final f in _files) {
        try {
          final size = await f.xFile.length();
          final path = await api.uploadFile(name: f.name, size: size, bytes: f.readAsByteStream(), contentType: f.xFile.mimeType);
          await api.post('/api/admin/files', {'requestId': r['id'], 'path': path, 'name': f.name, 'visibility': 'customer', 'kind': 'file'});
        } catch (_) {
          failed++;
        }
      }
      if (!mounted) return;
      if (next != 'pay') Sound.play('success');
      if (failed > 0) {
        toast(context, failed == 1 ? '1 file did not upload. Add it again on the job.' : '$failed files did not upload. Add them again on the job.', error: true);
      } else if (next == 'quote') {
        toast(context, 'Quote ready. Send it on WhatsApp from the job.');
      } else if (next == 'request') {
        toast(context, 'Job saved.');
      }
      (shellNav.currentState ?? Navigator.of(context)).pushReplacement(routeFor('/admin/jobs/${r['id']}${next == 'pay' ? '?pay=1' : ''}'));
    } catch (e) {
      Sound.play('error');
      if (mounted) setState(() => (_error = '$e', _busy = ''));
    }
  }

  Future<void> _addFile() async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: kFileTypes);
    if (f != null && mounted && _files.length < 5) setState(() => _files.add(f));
  }

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    return DataPage(
      path: '/admin/jobs/new',
      load: (_) async => Map<String, dynamic>.from(await api.get('/api/app/jobs/new',
          {if ((widget.leadId ?? '').isNotEmpty) 'lead': widget.leadId!, if ((widget.customerId ?? '').isNotEmpty) 'customer': widget.customerId!}) as Map),
      builder: (context, d, _) {
        _start(d);
        final lines = _lines(d), list = _list(d);
        return [
          const PageHeader(title: 'New job'),
          SoftFields(child: ZCard(child: _form(context, d, list))),
          _price(context, d, lines, list),
          if (_error.isNotEmpty) ErrorBox(_error),
        ];
      },
      foot: (context, d, _) {
        final lines = _lines(d);
        final priced = lines.isNotEmpty && !_waiting && lines.every((l) => (l['unitPrice'] as num) > 0);
        final who = _name.text.trim().length > 1 && _phone.text.replaceAll(RegExp(r'\D'), '').length > 6;
        final free = who && _busy.isEmpty;
        if (priced && d['canPrice'] == true) {
          return FootBar([
            ZButton('Send quote', block: true, variant: BtnVariant.outline, loading: _busy == 'quote', onPressed: free ? () => _go('quote', d) : null),
            if (d['canPay'] == true)
              ZButton('Take payment', block: true, loading: _busy == 'pay', onPressed: free ? () => _go('pay', d) : null),
          ]);
        }
        return FootBar([
          ZButton('Save job',
              block: true,
              loading: _busy == 'request',
              onPressed: free && !_waiting && (lines.isNotEmpty || _notes.text.trim().length > 1) ? () => _go('request', d) : null),
        ]);
      },
    );
  }

  Widget _form(BuildContext context, Map d, List<Map> list) {
    final c = C.of(context);
    const gap = SizedBox(height: 14);
    final due = Field(label: 'Due', child: ZDatePicker(value: _due, title: 'Due', placeholder: 'Any day', min: lagosToday(), onChanged: (v) => setState(() => _due = v)));
    final divisions = List<Map>.from(d['divisions'] ?? const []);
    final canPrice = d['canPrice'] == true;
    final noted = [
      if (_notes.text.trim().isNotEmpty) _notes.text.trim(),
      if (_files.isNotEmpty) _files.length == 1 ? '1 file' : '${_files.length} files',
    ].join(', ');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _CustomerBox(
        name: _name,
        phone: _phone,
        known: _known,
        fresh: _fresh,
        typing: d['lead'] != null,
        onPick: (x) => setState(() {
          _name.text = '${x['name'] ?? ''}';
          _phone.text = '${x['phone'] ?? ''}';
          _email.text = '${x['email'] ?? ''}';
          _org.text = '${x['organisation'] ?? ''}';
          _known = true;
          _fresh = false;
        }),
        onNew: () => setState(() => _fresh = true),
        onClear: () => setState(() {
          for (final t in [_name, _phone, _email, _org]) {
            t.clear();
          }
          _known = _fresh = false;
        }),
        onType: () => setState(() {}),
      ),
      for (var i = 0; i < _items.length; i++) ...[
        gap,
        if (i > 0) ...[Divider(height: 1, color: c.line), gap],
        ..._item(context, d, list, i, due),
      ],
      gap,
      Text('Note or file', style: T.sm.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: c.fg)),
      const SizedBox(height: 6),
      Semantics(
        button: true,
        expanded: _more,
        label: 'Note or file',
        child: Material(
          color: c.tint,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() => _more = !_more),
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                Expanded(child: Text(noted.isEmpty ? 'Add if needed' : noted, overflow: TextOverflow.ellipsis, style: T.base.copyWith(fontSize: 15, color: c.muted))),
                ZIcon(_more ? 'minus' : 'plus', size: 16, color: c.muted),
              ]),
            ),
          ),
        ),
      ),
      if (_more) ...[
        gap,
        Field(
          label: 'Note for the job',
          child: ZInput(controller: _notes, lines: 3, hint: 'Size, paper, colours, anything agreed', onChanged: (_) => setState(() {})),
        ),
        gap,
        Align(alignment: Alignment.centerLeft, child: ZButton('Add a file', icon: 'upload', size: 'sm', variant: BtnVariant.soft, onPressed: _files.length < 5 ? _addFile : null)),
        for (final f in _files)
          Row(children: [
            Expanded(child: Text(f.name, overflow: TextOverflow.ellipsis, style: T.sm.copyWith(color: c.fg))),
            RoundButton('close', label: 'Remove ${f.name}', onTap: () => setState(() => _files.remove(f))),
          ]),
        if (canPrice) ...[
          gap,
          Field(
            label: 'Design fee (₦)',
            hint: 'Only when we design it. At least ${naira(d['designMin'] as num?)}.',
            child: ZInput(controller: _design, money: true, onChanged: (_) => setState(() {})),
          ),
        ],
        gap,
        Field(
          label: 'Email',
          hint: 'So they can follow the job in their account.',
          child: ZInput(controller: _email, keyboard: TextInputType.emailAddress),
        ),
        gap,
        Field(label: 'Company or school', child: ZInput(controller: _org)),
        if (divisions.length > 1) ...[
          gap,
          Field(
            label: 'Division',
            child: ZSelect(
              value: _division,
              title: 'Division',
              options: [for (final x in divisions) (value: '${x['slug']}', label: '${x['name']}')],
              onChanged: (v) => setState(() {
                for (final n in _items) {
                  n.drop();
                }
                _division = v;
                _items = [_Need()];
              }),
            ),
          ),
        ],
        const SizedBox(height: 18),
        ZSwitch(
            value: _urgent,
            label: 'Urgent, under 48 hours (+${d['urgentPct']}%)',
            onChanged: (v) {
              _urgent = v;
              _calc();
            }),
        const SizedBox(height: 18),
        Align(
          alignment: Alignment.centerLeft,
          child: ZButton('Add another item to this job', icon: 'plus', size: 'sm', variant: BtnVariant.soft, onPressed: () => setState(() => _items.add(_Need()))),
        ),
        gap,
        Field(
          label: 'How did they reach us?',
          child: ZSelect(value: _source, title: 'How did they reach us?', options: optsFrom(d['sources']), onChanged: (v) => setState(() => _source = v)),
        ),
      ],
    ]);
  }

  List<Widget> _item(BuildContext context, Map d, List<Map> list, int i, Widget due) {
    final n = _items[i], c = C.of(context);
    final item = list.where((x) => x['id'] == n.id).firstOrNull;
    final typed = list.isEmpty || n.id == _other, canPrice = d['canPrice'] == true;
    final options = List<Map>.from(item?['options'] ?? const []);
    const gap = SizedBox(height: 14);
    Widget pair(Widget a, Widget b) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: a),
          const SizedBox(width: 12),
          Expanded(child: b),
        ]);
    final many = Field(label: 'How many?', child: ZInput(controller: n.qty, keyboard: TextInputType.number, hint: '1', onChanged: (_) => _calc()));
    return [
      if (list.isNotEmpty) ...[
        Field(
          label: i > 0 ? 'Next item' : 'What do they need?',
          child: ZSelect(
            value: n.id,
            title: 'What do they need?',
            placeholder: 'Choose from the price list',
            options: [for (final x in list) (value: '${x['id']}', label: '${x['name']}'), (value: _other, label: 'Something else')],
            hints: const {_other: 'Type it and give the price'},
            onChanged: (v) {
              final x = list.where((x) => x['id'] == v).firstOrNull, min = (x?['minQty'] as num?) ?? 0;
              n.bySize = x?['sold'] == 'size';
              n.id = v;
              n.opts = [];
              if (n.qty.text.isEmpty && min > 1) n.qty.text = '$min';
              _calc();
            },
          ),
        ),
        gap,
      ],
      if (typed) ...[
        Field(
          label: list.isNotEmpty ? 'Describe it' : (i > 0 ? 'Next item' : 'What do they need?'),
          child: ZInput(controller: n.text, hint: 'A5 flyers, both sides', onChanged: (_) => setState(() {})),
        ),
        gap,
        pair(
          many,
          Field(
            label: 'Price each (₦)',
            child: ZInput(
                controller: n.each,
                enabled: canPrice,
                hint: canPrice ? 'Or price later' : 'Priced later',
                money: true,
                onChanged: (_) => setState(() {})),
          ),
        ),
        if (i == 0) ...[gap, due],
      ] else ...[
        if (n.bySize) ...[SizeFields(w: n.w, h: n.h, onChanged: _calc), gap],
        i == 0 ? pair(many, due) : many,
      ],
      if (options.isNotEmpty) ...[
        gap,
        Text('Extras', style: T.sm.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: c.fg)),
        for (var k = 0; k < options.length; k++)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: ZCheckbox(
              value: n.opts.contains(k),
              label: '${options[k]['label']}${options[k]['price'] == null ? '' : ', ${naira(options[k]['price'] as num?)} each'}',
              onChanged: (v) {
                n.opts = v ? ([...n.opts, k]..sort()) : [for (final x in n.opts) if (x != k) x];
                _calc();
              },
            ),
          ),
      ],
      if (_items.length > 1)
        Align(
          alignment: Alignment.centerLeft,
          child: ZButton('Remove this item',
              icon: 'trash',
              size: 'sm',
              variant: BtnVariant.ghost,
              onPressed: () => setState(() {
                    n.drop();
                    _items.removeAt(i);
                  })),
        ),
    ];
  }

  Widget _price(BuildContext context, Map d, List<Map<String, dynamic>> lines, List<Map> list) {
    final c = C.of(context), muted = T.base.copyWith(color: c.muted);
    final priced = lines.isNotEmpty && !_waiting && lines.every((l) => (l['unitPrice'] as num) > 0);
    if (!priced) {
      return ZCard(
        child: Text(
            _priceError.isNotEmpty
                ? _priceError
                : _waiting
                    ? 'Working out the price…'
                    : lines.isNotEmpty
                        ? 'No price yet. Save the job now and price it later.'
                        : 'The price shows here once you choose an item.',
            style: muted),
      );
    }
    num sum(Map l) => (l['qty'] as num) * (l['unitPrice'] as num);
    final total = (lines.fold<num>(0, (s, l) => s + sum(l)) * 100).round() / 100;
    final listed = lines.every((l) => l['priceItemId'] != null);
    final deposit = listed && lines.length == 1 ? _items.first.deposit : 0;
    (String, String)? small;
    for (final n in _items) {
      final x = list.where((x) => x['id'] == n.id).firstOrNull;
      if (x != null && n.tooSmall != null) small ??= ('${x['name']}', '${qtyText(n.tooSmall!)}${n.bySize ? ' sq ft' : ''}');
    }
    return ZCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        MoneyLines([
          for (final l in lines)
            (
              lines.length == 1
                  ? '${qtyText(l['qty'] as num)} at ${naira(l['unitPrice'] as num)} each'
                  : '${l['description']}, ${qtyText(l['qty'] as num)} at ${naira(l['unitPrice'] as num)}',
              naira(sum(l)),
              false
            ),
          (listed ? 'Total from the price list' : 'Total', naira(total), true),
        ]),
        if (deposit > 0 && deposit < total)
          Padding(padding: const EdgeInsets.only(top: 12), child: Text('${naira(deposit)} is the usual payment to start.', style: T.sm.copyWith(color: c.muted))),
        if (small != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text('The smallest order for ${small.$1} is ${small.$2}.', style: T.sm.copyWith(color: toneColorsOf(context, 'warning').$2)),
          ),
      ]),
    );
  }
}

/// One box: type a name or number, choose the person, or add somebody new.
class _CustomerBox extends StatefulWidget {
  const _CustomerBox(
      {required this.name,
      required this.phone,
      required this.known,
      required this.fresh,
      required this.typing,
      required this.onPick,
      required this.onNew,
      required this.onClear,
      required this.onType});
  final TextEditingController name, phone;
  final bool known, fresh, typing;
  final ValueChanged<Map> onPick;
  final VoidCallback onNew, onClear, onType;
  @override
  State<_CustomerBox> createState() => _CustomerBoxState();
}

class _CustomerBoxState extends State<_CustomerBox> {
  final _q = TextEditingController();
  List<Map> _found = [];
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _look(String v) {
    _t?.cancel();
    final t = v.trim();
    if (t.length < 3) return setState(() => _found = []);
    _t = Timer(const Duration(milliseconds: 250), () async {
      try {
        final r = await ApiScope.read(context).get('/api/admin/customers/find', {'q': t});
        if (mounted) setState(() => _found = List<Map>.from(r['results'] ?? const []));
      } catch (_) {/* they can still be added as somebody new */}
    });
    setState(() {});
  }

  void _pick(Map x) {
    _q.clear();
    _found = [];
    widget.onPick(x);
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context), t = _q.text.trim();
    Widget row(String icon, String label, {String? end, bool strong = false, required VoidCallback onTap}) => InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              ZIcon(icon, size: 18, color: c.link),
              const SizedBox(width: 12),
              Expanded(child: Text(label, overflow: TextOverflow.ellipsis, style: T.base.copyWith(fontWeight: strong ? FontWeight.w500 : null, color: c.fg))),
              if (end != null) Text(end, style: T.sm.copyWith(color: c.muted, fontFeatures: T.tabular)),
            ]),
          ),
        );
    Widget list() => Material(
          color: c.tint,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(children: [
              for (final x in _found)
                row('user', [x['name'], x['organisation']].where((v) => '${v ?? ''}'.isNotEmpty).join(', '), end: '${x['phone'] ?? ''}', onTap: () => _pick(x)),
              if (!widget.fresh)
                row('plus', 'New customer: $t', strong: true, onTap: () {
                  final isPhone = t.replaceAll(RegExp(r'\D'), '').length > 5;
                  (isPhone ? widget.phone : widget.name).text = t;
                  _q.clear();
                  _found = [];
                  widget.onNew();
                }),
            ]),
          ),
        );
    const gap = SizedBox(height: 14);
    if (widget.known) {
      return Field(
        label: 'Customer',
        hint: 'Already a customer. Details filled in.',
        good: true,
        child: Semantics(
          button: true,
          hint: 'Choose somebody else',
          child: Material(
            color: c.tint,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: widget.onClear,
              child: Container(
                constraints: const BoxConstraints(minHeight: 52),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  ZIcon('user', size: 18, color: c.fg),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text([widget.name.text, widget.phone.text].where((v) => v.isNotEmpty).join(', '),
                        overflow: TextOverflow.ellipsis, style: T.lg.copyWith(fontWeight: FontWeight.w500, color: c.fg)),
                  ),
                  ZIcon('close', size: 16, color: c.muted),
                ]),
              ),
            ),
          ),
        ),
      );
    }
    if (widget.fresh) {
      void type(String v) {
        widget.onType();
        _look(v);
      }

      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Field(label: 'Customer’s name', child: ZInput(controller: widget.name, onChanged: type)),
        gap,
        Field(label: 'Phone or WhatsApp', child: ZInput(controller: widget.phone, keyboard: TextInputType.phone, onChanged: type)),
        if (_found.isNotEmpty) ...[
          gap,
          Text('Already a customer?', style: T.sm.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: c.fg)),
          const SizedBox(height: 6),
          list(),
        ],
        if (!widget.typing)
          Align(
            alignment: Alignment.centerLeft,
            child: ZButton('Look for a customer we know', size: 'sm', variant: BtnVariant.ghost, onPressed: () {
              _found = [];
              widget.onClear();
            }),
          ),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Field(
        label: 'Customer',
        child: TextField(
          controller: _q,
          onChanged: _look,
          style: T.lg.copyWith(color: c.fg),
          decoration: zInputDecoration(context,
              hint: 'Name or phone number', prefix: Padding(padding: const EdgeInsets.only(left: 16, right: 10), child: ZIcon('user', size: 18, color: c.muted))),
        ),
      ),
      if (t.length > 1) ...[const SizedBox(height: 8), list()],
    ]);
  }
}
