import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'prices.dart' show PriceAsk, PriceAskState, SizeFields;
import 'work.dart' show WarningBox, declinePrice;

/// The files that can be added to a job (lib/constants.js ALLOWED_EXT).
const kFileTypes = ['pdf', 'png', 'jpg', 'jpeg', 'svg', 'ai', 'psd', 'zip', 'docx'];

/// "Handle this request": assign, change status with a note, message the customer or leave an internal note.
class RequestActions extends StatefulWidget {
  const RequestActions(
      {super.key,
      required this.id,
      required this.status,
      required this.assignedTo,
      required this.staff,
      required this.statuses,
      required this.onDone,
      this.chat = true,
      this.title = 'Handle this request'});
  final String id, status, assignedTo, title;
  final bool chat;
  final List<Opt> staff, statuses;
  final Future<void> Function() onDone;
  @override
  State<RequestActions> createState() => _RequestActionsState();
}

class _RequestActionsState extends State<RequestActions> {
  late String _a = widget.assignedTo, _s = widget.status;
  final _note = TextEditingController(), _body = TextEditingController();
  bool _busy = false;

  Future<bool> _call(Map<String, dynamic> body, String done) async {
    setState(() => _busy = true);
    final api = ApiScope.read(context);
    final ok = await act(context, () => api.post('/api/admin/requests/${widget.id}', body), done: done);
    if (mounted) setState(() => _busy = false);
    if (ok) await widget.onDone();
    return ok;
  }

  @override
  Widget build(BuildContext context) {
    final empty = _body.text.trim().isEmpty;
    return SectionCard(title: widget.title, big: true, gap: 16, children: [
      Field(
        label: 'Assigned to',
        child: ZSelect(
            value: _a,
            title: 'Assign to',
            options: [(value: '', label: 'Unassigned'), ...widget.staff],
            onChanged: (v) => setState(() => _a = v)),
      ),
      const SizedBox(height: 12),
      ZButton('Assign', size: 'sm', block: true, variant: BtnVariant.soft, onPressed: _busy ? null : () => _call({'action': 'assign', 'uid': _a}, 'Assignment saved.')),
      const SizedBox(height: 16),
      Field(label: 'Status', child: ZSelect(value: _s, title: 'Status', options: widget.statuses, onChanged: (v) => setState(() => _s = v))),
      const SizedBox(height: 12),
      Field(label: 'Note (optional)', child: ZInput(controller: _note)),
      const SizedBox(height: 12),
      ZButton('Update', size: 'sm', block: true, variant: BtnVariant.soft, onPressed: _busy
          ? null
          : () => _call({'action': 'status', 'status': _s, 'note': _note.text.trim()}, 'Status updated.')),
      if (widget.chat) ...[
      const SizedBox(height: 16),
      Field(
        label: 'Message or note',
        child: ZInput(controller: _body, lines: 3, hint: 'Write to the customer, or leave an internal note…', onChanged: (_) => setState(() {})),
      ),
      const SizedBox(height: 16),
      ZButton('Send to customer', icon: 'mail', size: 'sm', block: true, onPressed: _busy || empty
          ? null
          : () async {
              if (await _call({'action': 'message', 'body': _body.text}, 'Sent to the customer.')) setState(_body.clear);
            }),
      const SizedBox(height: 8),
      ZButton('Save as internal note', size: 'sm', block: true, variant: BtnVariant.outline, onPressed: _busy || empty
          ? null
          : () async {
              if (await _call({'action': 'note', 'body': _body.text}, 'Internal note saved.')) setState(_body.clear);
            }),
      ],
    ]);
  }
}

/// Attach a file (StaffUpload): who can see it, proof or not, then choose a file. `proof`: the Design step's
/// upload, shared with the client as a proof (then Send proof).
class StaffUpload extends StatefulWidget {
  const StaffUpload({super.key, required this.requestId, required this.onDone, this.proof = false});
  final String requestId;
  final bool proof;
  final Future<void> Function() onDone;
  @override
  State<StaffUpload> createState() => _StaffUploadState();
}

class _StaffUploadState extends State<StaffUpload> {
  String _vis = 'customer';
  late bool _proof = widget.proof;
  bool _busy = false;
  int _pct = 0;

  Future<void> _take() async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: kFileTypes);
    if (f == null || !mounted) return;
    final api = ApiScope.read(context);
    setState(() => _busy = true);
    await act(context, () async {
      final size = await f.xFile.length();
      final path = await api.uploadFile(
          name: f.name, size: size, bytes: f.readAsByteStream(), contentType: f.xFile.mimeType, onProgress: (p) => setState(() => _pct = p));
      await api.post('/api/admin/files',
          {'requestId': widget.requestId, 'path': path, 'name': f.name, 'visibility': _proof ? 'customer' : _vis, 'kind': _proof ? 'proof' : 'file'});
    }, done: 'File attached.');
    if (!mounted) return;
    setState(() => (_busy = false, _pct = 0));
    await widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.proof) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ZDropzone(onTap: _take, disabled: _busy, label: 'Drop the proof or tap to choose', hint: 'It is shared with the client as a proof'),
        if (_pct > 0)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text('Uploading $_pct%', style: T.sm.copyWith(color: C.of(context).muted))),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Field(
          label: 'Who can see it?',
          child: ZSelect(
              value: _vis,
              title: 'Visibility',
              options: const [(value: 'customer', label: 'Customer can see it'), (value: 'internal', label: 'Internal only')],
              onChanged: (v) => setState(() => _vis = v)),
        ),
        const SizedBox(height: 12),
        ZCheckbox(value: _proof, label: 'This is a proof for approval', onChanged: (v) => setState(() => _proof = v)),
        const SizedBox(height: 12),
        ZDropzone(onTap: _take, disabled: _busy, label: 'Drop a file or tap to choose', hint: 'Proofs, deliverables or internal documents'),
        if (_pct > 0)
          Padding(padding: const EdgeInsets.only(top: 12), child: Text('Uploading $_pct%', style: T.sm.copyWith(color: C.of(context).muted))),
      ]);
  }
}

typedef _Line = ({TextEditingController description, TextEditingController qty, TextEditingController unitPrice, TextEditingController w, TextEditingController h, Map extra});

const _other = 'other';

/// The price of a job (QuoteEditor in forms.jsx): each price given so far, then the box to give a new one. Choosing an
/// item from the price list fills its price in (POST /api/app/price).
class QuoteEditor extends StatefulWidget {
  const QuoteEditor({super.key, required this.requestId, required this.d, required this.onDone});
  final String requestId;
  final Map<String, dynamic> d;
  final Future<void> Function() onDone;
  @override
  State<QuoteEditor> createState() => _QuoteEditorState();
}

class _QuoteEditorState extends State<QuoteEditor> {
  String? _qid;
  late List<_Line> _lines = [_first()];
  final _notes = TextEditingController(), _reason = TextEditingController();
  late final _days = TextEditingController(text: '${widget.d['quoteValidDays'] ?? 14}');
  bool _busy = false, _more = false;
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  static num _num(String v) => num.tryParse(v.replaceAll(',', '')) ?? 0;
  static String _s(dynamic v) => v == null ? '' : (v is num && v == v.roundToDouble() ? '${v.round()}' : '$v');

  /// What the customer picked, priced by the website with their extras (askedLine in request-form.js). Without it,
  /// "300 wedding cards" → 300 of "wedding cards": what they asked for starts the first price.
  _Line _first() {
    if (widget.d['asked'] case final Map asked) return _newLine(asked);
    final what = '${(widget.d['job'] as Map?)?['what'] ?? ''}'.trim();
    if (List.from(widget.d['quotes'] ?? const []).isNotEmpty || what.isEmpty) return _newLine();
    final m = RegExp(r'^([\d,]+)\s+(.+)$').firstMatch(what);
    return _newLine(m == null ? {'description': what} : {'qty': int.tryParse(m.group(1)!.replaceAll(',', '')) ?? 1, 'description': m.group(2)});
  }

  List<Map> get _list => List<Map>.from(widget.d['priceList'] ?? const []);

  /// The list price for this line's item, quantity, size and extras, from the website.
  void _listed(int i, String id, {bool now = false}) {
    _t?.cancel();
    _t = Timer(Duration(milliseconds: now ? 0 : 250), () async {
      if (i >= _lines.length) return;
      final l = _lines[i], qty = _num(l.qty.text).round();
      if (qty < 1) return;
      final same = l.extra['priceItemId'] == id, bySize = _bySize(id), size = bySize ? SizeFields.of(l.w, l.h) : null;
      final options = same ? List.from(l.extra['options'] ?? const []) : const [], urgent = same && l.extra['urgent'] == true;
      if (bySize && size == null) {
        // No price until the size is there.
        setState(() {
          l.description.text = '${_list.firstWhere((x) => x['id'] == id)['name']}';
          l.unitPrice.clear();
          l.extra
            ..clear()
            ..addAll({'priceItemId': id, 'options': options, 'urgent': urgent});
        });
        return;
      }
      try {
        final r = await ApiScope.read(context).post('/api/app/price', {'itemId': id, 'qty': qty, 'options': options, 'urgent': urgent, 'size': ?size}, idempotent: false);
        final line = List<Map>.from(r['lines'] ?? const []).firstOrNull;
        if (!mounted || line == null || i >= _lines.length || _lines[i] != l || _num(l.qty.text).round() != qty) return;
        if (bySize && SizeFields.of(l.w, l.h).toString() != size.toString()) return;
        setState(() {
          l.description.text = _s(line['description']);
          l.unitPrice.text = _s(line['unitPrice']);
          l.extra
            ..clear()
            ..addAll({
              'priceItemId': id,
              'options': options,
              'urgent': urgent,
              'size': ?size,
              'listUnitPrice': line['listUnitPrice'],
              'floorUnitPrice': line['floorUnitPrice'],
            });
        });
      } catch (e) {
        if (mounted) toast(context, '$e', error: true);
      }
    });
  }

  /// "With Foil paper, urgent (under 48 hours)": what a line's price counts besides the item itself.
  String? _withExtras(Map extra) {
    final own = List<Map>.from(_list.where((x) => x['id'] == extra['priceItemId']).firstOrNull?['options'] ?? const []);
    final all = [
      for (final i in List.from(extra['options'] ?? const []))
        if (i is int && i < own.length) '${own[i]['label']}',
      if (extra['urgent'] == true) 'urgent (under 48 hours)',
    ];
    return all.isEmpty ? null : 'With ${all.join(', ')}';
  }

  bool _bySize(String id) => _list.any((x) => x['id'] == id && x['sold'] == 'size');

  _Line _newLine([Map? from]) => (
        description: TextEditingController(text: _s(from?['description'])),
        qty: TextEditingController(text: _s(from?['qty'] ?? 1)),
        unitPrice: TextEditingController(text: _s(from?['unitPrice'])),
        w: TextEditingController(text: _s(from?['size']?['w'])),
        h: TextEditingController(text: _s(from?['size']?['h'])),
        extra: Map.of(from ?? const {})..removeWhere((k, _) => ['description', 'qty', 'unitPrice'].contains(k)),
      );

  /// lib/core/pricing.js overrideNeeded: none, director (below list) or both (below the lowest price).
  String _need(_Line l) {
    final list = (l.extra['listUnitPrice'] as num?)?.toDouble(), floor = (l.extra['floorUnitPrice'] as num?)?.toDouble();
    final unit = _num(l.unitPrice.text).toDouble();
    if (list == null || !(list > 0)) return 'none';
    if (unit >= list - 1e-9) return 'none';
    if (floor != null && unit < floor - 1e-9) return 'both';
    return 'director';
  }

  num get _total => _lines.fold<num>(0, (s, l) => s + _num(l.qty.text) * _num(l.unitPrice.text));
  bool get _canCreate => widget.d['canCreateQuote'] == true;
  bool get _director => (widget.d['job'] as Map?)?['can']?['director'] == true;

  void _load(Map q) => setState(() {
        _qid = '${q['id']}';
        _lines = [for (final i in List<Map>.from(q['items'] ?? const [])) _newLine(i)];
        _notes.text = '${q['notes'] ?? ''}';
        _reason.text = '${q['overrideReason'] ?? ''}';
        _days.text = '${q['validDays'] ?? widget.d['quoteValidDays'] ?? 14}';
      });

  void _reset() => setState(() {
        _qid = null;
        _lines = [_newLine()];
        _notes.clear();
        _reason.clear();
      });

  Map<String, dynamic> _body() => {
        'requestId': widget.requestId,
        if (_qid != null) 'quoteId': _qid,
        'items': [
          for (final l in _lines)
            {
              'description': l.description.text,
              'qty': _num(l.qty.text),
              'unitPrice': _num(l.unitPrice.text),
              if (l.extra['priceItemId'] != null) ...{
                'priceItemId': l.extra['priceItemId'],
                'options': l.extra['options'] ?? const [],
                'urgent': l.extra['urgent'] == true,
                'size': ?(_bySize('${l.extra['priceItemId']}') ? SizeFields.of(l.w, l.h) : null),
              },
              if (l.extra['kind'] == 'design') 'kind': 'design',
            }
        ],
        'notes': _notes.text,
        'overrideReason': _reason.text,
        'validDays': (_num(_days.text).round() < 1 ? (widget.d['quoteValidDays'] ?? 14) : _num(_days.text).round()),
      };

  Future<dynamic> _run(String path, Map<String, dynamic> body, String done) async {
    setState(() => _busy = true);
    final api = ApiScope.read(context);
    dynamic out;
    final ok = await act(context, () async => out = await api.post(path, body), done: done);
    if (mounted) setState(() => _busy = false);
    if (ok) await widget.onDone();
    return ok ? out : null;
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final quotes = List<Map>.from(widget.d['quotes'] ?? const []);
    final hasOrder = widget.d['order'] != null;
    final warn = toneColorsOf(context, 'warning').$2;
    final needs = [for (final l in _lines) _need(l)];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final q in quotes) ...[
        Builder(builder: (context) {
          final got = (q['approvals'] as List?)?.length ?? 0;
          final pending = q['status'] == 'draft' || q['status'] == 'pending_approval';
          final names = [for (final a in List<Map>.from(q['approvals'] ?? const [])) a['name']].join(', ');
          return ZCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.spaceBetween, children: [
                Text(naira(q['total'] as num?), style: T.lg.copyWith(fontWeight: FontWeight.w600, color: c.fg)),
                StatusPill(q['status'] == 'pending_approval' ? 'Waiting for a director' : '${q['statusLabel']}',
                    tone: '${q['tone']}', dot: false),
              ]),
              const SizedBox(height: 16),
              Text(
                  'By ${q['createdByName']}${got > 0 ? '. Approved by $names' : ''}${q['status'] == 'sent' ? '. Waiting for the customer to accept' : ''}',
                  style: T.sm.copyWith(color: c.muted)),
              if (q['declined'] is Map) ...[
                const SizedBox(height: 16),
                WarningBox('${q['declined']['by']} did not approve this price: ${q['declined']['reason']}'),
              ],
              if (q['overrideNeed'] != null && q['overrideNeed'] != 'none') ...[
                const SizedBox(height: 16),
                Text(
                    q['overrideNeed'] == 'both'
                        ? 'Below the lowest price: needs both directors. Reason: ${(q['overrideReason'] ?? '') == '' ? 'none given' : q['overrideReason']}'
                        : 'Below the list price: needs a director.',
                    style: T.sm.copyWith(color: warn)),
              ],
              if ((pending && _canCreate) ||
                  (q['status'] == 'pending_approval' && _director) ||
                  (q['status'] == 'accepted' && !hasOrder)) ...[
                const SizedBox(height: 16),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (pending && _canCreate) ZButton('Edit', size: 'sm', variant: BtnVariant.soft, onPressed: () => _load(q)),
                  if (q['status'] == 'draft' && _canCreate)
                    ZButton('Send to client', icon: 'mail', size: 'sm', onPressed: _busy
                        ? null
                        : () => _run(
                            '/api/admin/quotes',
                            {
                              'action': 'send',
                              'requestId': widget.requestId,
                              'quoteId': q['id'],
                              'items': q['items'],
                              'notes': q['notes'] ?? '',
                              'overrideReason': q['overrideReason'] ?? '',
                              'validDays': q['validDays'],
                            },
                            'Quote sent to the client.')),
                  if (q['status'] == 'pending_approval' && _director)
                    ZButton('Approve price and send', icon: 'check', size: 'sm', onPressed: _busy
                        ? null
                        : () => _run('/api/admin/quotes', {'action': 'approve_send', 'quoteId': q['id']}, 'Approved.')),
                  if (q['status'] == 'pending_approval' && _director)
                    ZButton('Don’t approve', size: 'sm', variant: BtnVariant.soft, onPressed: _busy
                        ? null
                        : () async {
                            if (await declinePrice(context, '${q['id']}', '${widget.d['ref'] ?? 'this job'}')) await widget.onDone();
                          }),
                  if (q['status'] == 'accepted' && !hasOrder)
                    ZButton('Create order', size: 'sm', onPressed: _busy
                        ? null
                        : () async {
                            await _run('/api/admin/orders', {'quoteId': q['id']}, 'Order created.');
                          }),
                ]),
              ],
            ]),
          );
        }),
        const SizedBox(height: 16),
      ],
      if (_canCreate)
        SoftFields(
          child: ZCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_qid != null || quotes.isNotEmpty) ...[
                Text(_qid != null ? 'Edit the price' : 'New price', style: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: c.fg)),
                const SizedBox(height: 14),
              ],
              for (var i = 0; i < _lines.length; i++) ...[
                if (i > 0) ...[const SizedBox(height: 14), Divider(height: 1, color: c.line), const SizedBox(height: 14)],
                ..._line(context, i, needs[i]),
              ],
              if (needs.contains('both')) ...[
                const SizedBox(height: 14),
                Field(
                  label: 'Why is this below the lowest price?',
                  hint: 'Both directors see this when they approve. It is kept with the quote.',
                  child: ZInput(controller: _reason, lines: 2),
                ),
              ],
              const SizedBox(height: 18),
              Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Expanded(child: Text('Total', style: T.base.copyWith(fontSize: 14.5, color: c.muted))),
                Text(naira(_total), style: T.section.copyWith(color: c.fg, fontFeatures: T.tabular)),
              ]),
              const SizedBox(height: 6),
              Semantics(
                button: true,
                expanded: _more,
                child: Material(
                  color: Colors.transparent,
                  shape: StadiumBorder(side: BorderSide(color: c.quiet)),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => setState(() => _more = !_more),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(children: [
                        Expanded(child: Text('Extras, note or another item', style: T.sm.copyWith(fontWeight: FontWeight.w600, color: c.fg))),
                        ZIcon(_more ? 'minus' : 'plus', size: 16, color: c.fg),
                      ]),
                    ),
                  ),
                ),
              ),
              if (_more) ...[
                Wrap(spacing: 8, runSpacing: 8, children: [
                  ZButton('Another item', icon: 'plus', size: 'sm', variant: BtnVariant.soft, onPressed: () => setState(() => _lines.add(_newLine()))),
                  if (_list.isNotEmpty)
                    ZButton('Extras, urgent or design fee', icon: 'quote', size: 'sm', variant: BtnVariant.soft, onPressed: _priceFromList),
                ]),
                const SizedBox(height: 14),
                Field(label: 'Note for the customer', child: ZInput(controller: _notes, lines: 2)),
                const SizedBox(height: 14),
                SizedBox(width: 192, child: Field(label: 'Days the price is valid', child: ZInput(controller: _days, keyboard: TextInputType.number))),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ZButton('Save without sending', size: 'sm', variant: BtnVariant.outline, onPressed: _busy
                      ? null
                      : () async {
                          if (await _run('/api/admin/quotes', {'action': 'save', ..._body()}, 'Draft saved.') != null && mounted) _reset();
                        }),
                ),
                const SizedBox(height: 14),
              ],
              ZButton('Send quote', block: true, loading: _busy, onPressed: _total <= 0 || _lines.any((l) => l.description.text.trim().isEmpty)
                  ? null
                  : () async {
                      if (await _run('/api/admin/quotes', {'action': 'send', ..._body()}, 'Quote sent.') != null && mounted) _reset();
                    }),
            ]),
          ),
        ),
    ]);
  }

  List<Widget> _line(BuildContext context, int i, String need) {
    final l = _lines[i], list = _list, id = '${l.extra['priceItemId'] ?? ''}', design = l.extra['kind'] == 'design';
    const gap = SizedBox(height: 14);
    return [
      if (list.isNotEmpty && !design) ...[
        Field(
          label: i > 0 ? 'Next item' : 'Item',
          hint: _withExtras(l.extra),
          child: ZSelect(
            value: id.isEmpty ? _other : id,
            title: 'Item',
            options: [for (final x in list) (value: '${x['id']}', label: '${x['name']}'), (value: _other, label: 'Something else')],
            hints: const {_other: 'Type it and give the price'},
            onChanged: (v) {
              if (v == _other) {
                setState(() {
                  if (id.isNotEmpty) l.description.clear();
                  l.unitPrice.clear();
                  l.extra.clear();
                });
                return;
              }
              if (_num(l.qty.text) <= 1) l.qty.text = _s(list.firstWhere((x) => x['id'] == v)['minQty'] ?? 1);
              if (_num(l.qty.text) < 1) l.qty.text = '1';
              _listed(i, v, now: true);
            },
          ),
        ),
        gap,
      ],
      if (id.isEmpty || design) ...[
        Field(
          label: list.isNotEmpty ? 'Describe it' : (i > 0 ? 'Next item' : 'Item'),
          child: ZInput(controller: l.description, onChanged: (_) => setState(() {})),
        ),
        gap,
      ],
      if (_bySize(id)) ...[SizeFields(w: l.w, h: l.h, onChanged: () => _listed(i, id)), gap],
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Field(
            label: 'How many?',
            child: ZInput(
                controller: l.qty,
                keyboard: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) {
                  setState(() {});
                  // A new quantity has its own list price.
                  if (id.isNotEmpty && !design) _listed(i, id);
                }),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Field(
            label: 'Price each (₦)',
            child: ZInput(
                controller: l.unitPrice,
                hint: '0',
                money: true,
                onChanged: (_) => setState(() {})),
          ),
        ),
      ]),
      if (need != 'none')
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
              need == 'both'
                  ? 'Below the lowest price (${naira(l.extra['floorUnitPrice'] as num?)} each): both directors must approve, with a reason.'
                  : 'Below the list price (${naira(l.extra['listUnitPrice'] as num?)} each): a director must approve.',
              style: T.sm.copyWith(color: toneColorsOf(context, 'warning').$2)),
        ),
      if (_lines.length > 1)
        Align(
          alignment: Alignment.centerLeft,
          child: ZButton('Remove this item', icon: 'trash', size: 'sm', variant: BtnVariant.ghost, onPressed: () => setState(() => _lines.removeAt(i))),
        ),
    ];
  }

  Future<void> _priceFromList() async {
    final added = await showZSheet<List<Map>>(context,
        title: 'Extras, urgent or design fee', body: (ctx) => SoftFields(
            child: PriceFromList(items: _list, start: {
              ..._lines.first.extra,
              'qty': _num(_lines.first.qty.text),
              'size': ?SizeFields.of(_lines.first.w, _lines.first.h),
            })));
    if (added == null || added.isEmpty) return;
    setState(() {
      final blank = _lines.length == 1 && (_num(_lines[0].unitPrice.text) == 0 || _lines[0].extra['priceItemId'] == added.first['priceItemId']);
      final ls = [for (final l in added) _newLine(l)];
      _lines = blank ? ls : [..._lines, ...ls];
    });
  }
}

/// Price from list: choose the item, then the size, extras, urgent and design fee, with what the customer pays above
/// them (PriceAsk). [start]: the quote line it opens with.
class PriceFromList extends StatefulWidget {
  const PriceFromList({super.key, required this.items, this.start = const {}});
  final List<Map> items;
  final Map start;
  @override
  State<PriceFromList> createState() => _PriceFromListState();
}

class _PriceFromListState extends State<PriceFromList> {
  late String _id = widget.items.any((x) => x['id'] == widget.start['priceItemId']) ? '${widget.start['priceItemId']}' : '';
  final _ask = GlobalKey<PriceAskState>();
  List<Map> _lines = const [];

  @override
  Widget build(BuildContext context) {
    final item = widget.items.where((x) => x['id'] == _id).firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Field(
        label: 'Item',
        child: ZSelect(
          value: _id,
          title: 'Item',
          options: [for (final x in widget.items) (value: '${x['id']}', label: '${x['name']}')],
          onChanged: (v) => setState(() => (_id = v, _lines = const [])),
        ),
      ),
      if (item != null) ...[
        const SizedBox(height: 14),
        KeyedSubtree(
          key: ValueKey(_id),
          child: PriceAsk(
            key: _ask,
            item: item,
            design: true,
            start: _id == widget.start['priceItemId'] ? widget.start : const {},
            // It can answer while this is being drawn, so the buttons follow a moment later.
            onPrice: (l) => WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(() => _lines = l) : null),
          ),
        ),
      ],
      const SizedBox(height: 16),
      Wrap(alignment: WrapAlignment.end, spacing: 8, children: [
        ZButton('Cancel', variant: BtnVariant.outline, onPressed: () => Navigator.of(context).pop()),
        ZButton('Use this price',
            onPressed: _lines.isEmpty || ((_lines.first['unitPrice'] as num?) ?? 0) <= 0
                ? null
                : () => Navigator.of(context).pop([
                      for (final (k, l) in _lines.indexed)
                        {
                          ...l,
                          if (k == 0) ...{'priceItemId': _id, 'options': _ask.currentState!.options, 'urgent': _ask.currentState!.urgent} else 'kind': 'design',
                        }
                    ])),
      ]),
    ]);
  }
}
