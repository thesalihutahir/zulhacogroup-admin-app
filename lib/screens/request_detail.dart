import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'job.dart';
import 'page.dart';
import 'router.dart';

/// /admin/requests/[id]: the job page (job.dart) once the website sends `job` (the job flow, 21 Dec 2026); before
/// that, the older request page: customer, details, files, handling, quotes, conversation, history.
/// Data: GET /api/app/requests/[id] (lib/job-page.js, the same loader as the website page).
class RequestDetailScreen extends StatefulWidget {
  const RequestDetailScreen({super.key, required this.id});
  final String id;
  @override
  State<RequestDetailScreen> createState() => _RequestDetailScreenState();
}

class _RequestDetailScreenState extends State<RequestDetailScreen> {
  final _page = GlobalKey<DataPageState>();

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    return DataPage(
      key: _page,
      path: '/admin/requests/${widget.id}',
      gap: 24,
      load: (_) async => Map<String, dynamic>.from(await api.get('/api/app/requests/${widget.id}') as Map),
      builder: (context, d, reload) {
        if (d['job'] is Map) return jobPage(context, widget.id, d, reload);
        final c = C.of(context);
        final files = List<Map>.from(d['files'] ?? const []);
        final messages = List<Map>.from(d['messages'] ?? const []);
        final history = List<Map>.from(d['history'] ?? const []);
        final details = List<Map>.from(d['details'] ?? d['answers'] ?? const []);
        final muted = T.base.copyWith(color: c.muted, height: 1.5); // plain <p>: body line-height 1.5
        return [
          // Header: back link, reference, division · service · date; status (and Open order) on the right
          Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              GestureDetector(
                onTap: () => Navigator.of(context).maybePop(),
                child: Text('← Requests', style: T.sm.copyWith(color: c.fg, decoration: TextDecoration.underline)),
              ),
              Text('${d['ref']}', style: T.title.copyWith(color: c.fg, height: 1.02)),
              Text(
                  [d['divisionLabel'], if ((d['service'] ?? '') != '') d['service'], webDate((d['createdMs'] as num?)?.toInt())].join(' · '),
                  style: muted),
            ]),
            Row(mainAxisSize: MainAxisSize.min, children: [
              StatusPill('${d['statusLabel'] ?? humanize(d['status'])}', tone: '${d['statusTone'] ?? requestTone(d['status'])}'),
              if (d['order'] != null) ...[
                const SizedBox(width: 8),
                ZButton('Open order', size: 'sm', variant: BtnVariant.outline, onPressed: () => openHref(context, '/admin/orders/${d['order']['id']}')),
              ],
            ]),
          ]),
          SectionCard(title: 'Customer', children: [
            Text([d['name'], if ((d['organisation'] ?? '') != '') d['organisation']].join(' · '), style: T.base.copyWith(color: c.fg)),
            Wrap(children: [
              GestureDetector(onTap: () => callNumber('${d['phone']}'), child: Text('${d['phone']}', style: T.base.copyWith(color: c.fg))),
              Text(' · ', style: T.base.copyWith(color: c.fg)),
              GestureDetector(
                  onTap: () => openExternal('mailto:${d['email']}'), child: Text('${d['email']}', style: T.base.copyWith(color: c.fg))),
            ]),
            if ((d['city'] ?? '') != '') Text('${d['city']}', style: muted),
          ]),
          SectionCard(title: 'Request details', children: [
            for (final a in details)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${a['label']}', style: T.sm.copyWith(color: c.muted)),
                  Text('${a['value']}', style: T.sm.copyWith(color: c.fg)),
                ]),
              ),
          ]),
          SectionCard(title: 'Files', children: [
            if (files.isEmpty) Text('No files.', style: muted),
            for (final f in files)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Expanded(
                    child: Text.rich(TextSpan(children: [
                      TextSpan(text: '${f['name']}'),
                      TextSpan(text: ' · ${f['source']}${f['shared'] == true ? ' · shared' : ''}', style: TextStyle(color: c.muted)),
                    ]), style: T.sm.copyWith(color: c.fg)),
                  ),
                  const SizedBox(width: 8),
                  StatusPill('${f['status']}', tone: '${f['tone']}', dot: false),
                ]),
              ),
            if (files.any((f) => f['status'] == 'pending'))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Pending files are still being scanned and cannot be opened yet.', style: T.sm.copyWith(color: c.muted)),
              ),
            if (d['canEdit'] == true) ...[
              const SizedBox(height: 16),
              Divider(height: 1, color: c.line),
              const SizedBox(height: 16),
              Text('Attach a file (proof, deliverable…)', style: T.sm.copyWith(color: c.muted)),
              const SizedBox(height: 4),
              StaffUpload(requestId: widget.id, onDone: reload),
            ],
          ]),
          if (d['canEdit'] == true)
            RequestActions(
              id: widget.id,
              status: '${d['status']}',
              assignedTo: '${d['assignedTo'] ?? ''}',
              staff: [for (final s in List<Map>.from(d['staffList'] ?? const [])) (value: '${s['uid']}', label: '${s['name']}')],
              statuses: optsFrom(d['statusOptions']),
              onDone: reload,
            ),
          if (d['quotesShown'] == true) QuoteEditor(requestId: widget.id, d: d, onDone: reload),
          SectionCard(title: 'Conversation and notes', children: [
            if (messages.isEmpty) Text('Nothing yet.', style: muted),
            for (final m in messages)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: m['internal'] == true ? const EdgeInsets.all(8) : EdgeInsets.zero,
                decoration: m['internal'] == true
                    ? BoxDecoration(color: c.primary.withValues(alpha: .2), borderRadius: BorderRadius.circular(8))
                    : null,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${m['by']} · ${webDate((m['at'] as num?)?.toInt())} · ${m['kind'] ?? (m['internal'] == true ? 'internal note' : '')}',
                      style: T.xs.copyWith(color: c.muted)),
                  Text('${m['text']}', style: T.sm.copyWith(color: c.fg)),
                ]),
              ),
          ]),
          SectionCard(title: 'History', children: [
            for (final h in history)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: '${webDate((h['at'] as num?)?.toInt())} · ${h['by']}', style: TextStyle(color: c.muted)),
                  TextSpan(text: ' ${(h['to'] ?? '') != '' ? 'Moved to ${h['toLabel'] ?? h['to']}.' : ''} ${h['note'] ?? ''}'),
                ]), style: T.sm.copyWith(color: c.fg)),
              ),
          ]),
        ];
      },
    );
  }
}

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

  static const _ext = ['pdf', 'png', 'jpg', 'jpeg', 'svg', 'ai', 'psd', 'zip', 'docx']; // lib/constants.js ALLOWED_EXT

  Future<void> _take() async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: _ext);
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

typedef _Line = ({TextEditingController description, TextEditingController qty, TextEditingController unitPrice, Map extra});

/// Quotes on a request (QuoteEditor): each quote with its approvals and actions, then the new or draft quote.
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
  late List<_Line> _lines = [_newLine()];
  final _notes = TextEditingController(), _reason = TextEditingController();
  late final _days = TextEditingController(text: '${widget.d['quoteValidDays'] ?? 14}');
  bool _busy = false;

  static num _num(String v) => num.tryParse(v.replaceAll(',', '')) ?? 0;
  _Line _newLine([Map? from]) => (
        description: TextEditingController(text: '${from?['description'] ?? ''}'),
        qty: TextEditingController(text: '${from?['qty'] ?? 1}'),
        unitPrice: TextEditingController(text: '${from?['unitPrice'] ?? 0}'),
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

  Future<void> _markAccepted(Map q) async {
    final n = TextEditingController();
    final ok = await showZSheet<bool>(context,
        title: 'The client said yes',
        body: (ctx) => Field(label: 'How did the client accept? (The bill is sent to them at once.)', child: ZInput(controller: n, hint: 'Phone call, WhatsApp, in person…', autofocus: true)),
        footer: (ctx) => [
              ZButton('Cancel', size: 'sm', variant: BtnVariant.outline, onPressed: () => Navigator.of(ctx).pop(false)),
              ZButton('Mark accepted', size: 'sm', onPressed: () => Navigator.of(ctx).pop(true)),
            ]);
    if (ok == true) await _run('/api/admin/quotes', {'action': 'mark_accepted', 'quoteId': q['id'], 'note': n.text}, 'Marked as accepted.');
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
                Text('Quote v${q['version']} · ${naira(q['total'] as num?)}', style: T.lg.copyWith(color: c.fg)),
                StatusPill(q['status'] == 'pending_approval' ? 'Waiting for a director' : '${q['statusLabel']}',
                    tone: '${q['tone']}', dot: false),
              ]),
              const SizedBox(height: 16),
              Text(
                  'By ${q['createdByName']}${got > 0 ? ' · approved by $names' : ''}${q['status'] == 'sent' ? ' · waiting for the client to accept' : ''}',
                  style: T.sm.copyWith(color: c.muted)),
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
                  (q['status'] == 'sent' && _canCreate) ||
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
                  if (q['status'] == 'sent' && _canCreate)
                    ZButton('Mark accepted (offline)', size: 'sm', variant: BtnVariant.soft, onPressed: _busy ? null : () => _markAccepted(q)),
                  if (q['status'] == 'accepted' && !hasOrder)
                    ZButton('Create order', size: 'sm', onPressed: _busy
                        ? null
                        : () async {
                            final r = await _run('/api/admin/orders', {'quoteId': q['id']}, 'Order created.');
                            if (r is Map && r['id'] != null && context.mounted) openHref(context, '/admin/orders/${r['id']}');
                          }),
                ]),
              ],
            ]),
          );
        }),
        const SizedBox(height: 16),
      ],
      if (_canCreate)
        SectionCard(title: _qid != null ? 'Edit draft' : 'New quote', big: true, gap: 16, children: [
          for (var i = 0; i < _lines.length; i++) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: c.panel.withValues(alpha: .5), borderRadius: BorderRadius.circular(16)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                ZInput(controller: _lines[i].description, hint: 'Description'),
                const SizedBox(height: 8),
                ZInput(controller: _lines[i].qty, hint: 'Qty', keyboard: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => setState(() {})),
                const SizedBox(height: 8),
                ZInput(
                    controller: _lines[i].unitPrice,
                    hint: 'Unit price ₦',
                    keyboard: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {})),
                const SizedBox(height: 8),
                Semantics(
                  label: 'Remove line',
                  child: ZButton('', icon: 'trash', size: 'sm', block: true, variant: BtnVariant.ghost, onPressed: _lines.length == 1
                      ? null
                      : () => setState(() => _lines.removeAt(i))),
                ),
                if (needs[i] != 'none')
                  Text(
                      needs[i] == 'both'
                          ? 'Below the lowest price (${naira(_lines[i].extra['floorUnitPrice'] as num?)} each): both directors must approve, with a reason.'
                          : 'Below the list price (${naira(_lines[i].extra['listUnitPrice'] as num?)} each): a director must approve.',
                      style: T.xs.copyWith(color: warn)),
              ]),
            ),
            const SizedBox(height: 12),
          ],
          Wrap(spacing: 8, runSpacing: 8, children: [
            if ((widget.d['priceList'] as List?)?.isNotEmpty == true)
              ZButton('Price from list', icon: 'coins', size: 'sm', onPressed: _priceFromList),
            ZButton('Add a line', icon: 'plus', size: 'sm', variant: BtnVariant.soft, onPressed: () => setState(() => _lines.add(_newLine()))),
          ]),
          if (needs.contains('both')) ...[
            const SizedBox(height: 16),
            Field(
              label: 'Why is this below the lowest price?',
              hint: 'Both directors see this when they approve. It is kept with the quote.',
              child: ZInput(controller: _reason, lines: 2),
            ),
          ],
          const SizedBox(height: 16),
          Field(label: 'Notes for the customer', child: ZInput(controller: _notes, lines: 2, hint: 'Payment terms, delivery, anything to confirm…')),
          const SizedBox(height: 16),
          Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.end, alignment: WrapAlignment.spaceBetween, children: [
            SizedBox(width: 128, child: Field(label: 'Valid for (days)', child: ZInput(controller: _days, keyboard: TextInputType.number))),
            Text('Total ${naira(_total)}', style: T.xl.copyWith(color: c.fg)),
          ]),
          const SizedBox(height: 16),
          ZButton('Save draft', size: 'sm', block: true, variant: BtnVariant.soft, onPressed: _busy
              ? null
              : () async {
                  if (await _run('/api/admin/quotes', {'action': 'save', ..._body()}, 'Draft saved.') != null) _reset();
                }),
          const SizedBox(height: 8),
          ZButton('Send to client', size: 'sm', block: true, onPressed: _busy
              ? null
              : () async {
                  if (await _run('/api/admin/quotes', {'action': 'send', ..._body()}, 'Quote sent to the client.') != null) _reset();
                }),
        ]),
    ]);
  }

  Future<void> _priceFromList() async {
    final added = await showZSheet<List<Map>>(context,
        title: 'Price from list', body: (ctx) => PriceFromList(items: List<Map>.from(widget.d['priceList'] ?? const [])));
    if (added == null || added.isEmpty) return;
    setState(() {
      final blank = _lines.length == 1 && _lines[0].description.text.isEmpty && _num(_lines[0].unitPrice.text) == 0;
      final ls = [for (final l in added) _newLine(l)];
      _lines = blank ? ls : [..._lines, ...ls];
    });
  }
}

/// Price from list (PriceCalculator): product, quantity, extras, urgent, design fee and the worked-out price.
/// The price is worked out by the website (POST /api/app/price), with the same rules as everywhere else.
class PriceFromList extends StatefulWidget {
  const PriceFromList({super.key, required this.items});
  final List<Map> items;
  @override
  State<PriceFromList> createState() => _PriceFromListState();
}

class _PriceFromListState extends State<PriceFromList> {
  String _id = '';
  final _qty = TextEditingController(), _design = TextEditingController();
  List<int> _opts = [];
  bool _urgent = false;
  Map? _p;
  List<Map> _lines = [];
  Timer? _t;

  Map? get _item => widget.items.where((x) => x['id'] == _id).firstOrNull;

  void _calc() {
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 250), () async {
      if (_item == null) return;
      try {
        final r = await ApiScope.read(context).post('/api/app/price',
            {'itemId': _id, 'qty': int.tryParse(_qty.text) ?? 0, 'options': _opts, 'urgent': _urgent, 'design': int.tryParse(_design.text) ?? 0},
            idempotent: false);
        if (mounted) setState(() => (_p = Map.from(r['price'] as Map), _lines = List<Map>.from(r['lines'] ?? const [])));
      } catch (e) {
        if (mounted) toast(context, '$e', error: true);
      }
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final it = _item, p = _p;
    Widget row(String k, String v, {TextStyle? style}) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            Expanded(child: Text(k, style: T.sm.copyWith(color: c.muted))),
            Text(v, style: (style ?? T.sm).copyWith(color: c.fg, fontFeatures: T.tabular)),
          ]),
        );
    const rows = [('materials', 'Materials'), ('labour', 'Labour'), ('options', 'Extras'), ('setup', 'Setup'), ('overheads', 'Overheads'), ('urgent', 'Urgent (under 48 hours)')];
    final bd = Map<String, dynamic>.from(p?['breakdown'] ?? const {});
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Field(
        label: 'Product',
        child: ZSelect(
          value: _id,
          title: 'Product',
          options: [for (final x in widget.items) (value: '${x['id']}', label: '${x['name']}')],
          onChanged: (v) {
            final x = widget.items.firstWhere((x) => x['id'] == v);
            setState(() {
              _id = v;
              _qty.text = '${((x['minQty'] as num?) ?? 0) > 1 ? x['minQty'] : 1}';
              _opts = [];
              _p = null;
            });
            _calc();
          },
        ),
      ),
      if (it != null) ...[
        const SizedBox(height: 12),
        Field(
            label: 'Quantity (${(it['unit'] ?? '') == '' ? 'units' : it['unit']})',
            child: ZInput(controller: _qty, keyboard: TextInputType.number, onChanged: (_) => _calc())),
        if ((it['options'] as List?)?.isNotEmpty == true) ...[
          const SizedBox(height: 12),
          Text('Extras', style: T.sm.copyWith(color: c.muted)),
          for (var i = 0; i < (it['options'] as List).length; i++)
            ZCheckbox(
              value: _opts.contains(i),
              label: '${it['options'][i]['label']} (+${naira(it['options'][i]['costPerUnit'] as num?)} each)',
              onChanged: (v) {
                setState(() => v ? _opts.add(i) : _opts.remove(i));
                _calc();
              },
            ),
        ],
        const SizedBox(height: 12),
        ZSwitch(
            value: _urgent,
            label: 'Urgent: needed in under 48 hours',
            onChanged: (v) {
              setState(() => _urgent = v);
              _calc();
            }),
        const SizedBox(height: 12),
        Field(
          label: 'Design fee (₦)',
          hint: 'Leave empty when the customer brings a ready design. Added as its own line.',
          child: ZInput(controller: _design, keyboard: TextInputType.number, onChanged: (_) => _calc()),
        ),
        if (p != null && ((p['qty'] as num?) ?? 0) > 0) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(20)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (k, l) in rows)
                if (((bd[k] as num?) ?? 0) != 0) row(l, naira(bd[k] as num?)),
              Divider(height: 8, color: c.line),
              row('Our cost', naira(p['cost'] as num?)),
              row('Profit (${p['marginPct']}% of the price)', naira(p['profit'] as num?)),
              Divider(height: 16, color: c.line),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Price to customer', style: T.sm.copyWith(color: c.fg)),
                    Text('${naira(p['unitPrice'] as num?)} each × ${p['qty']}', style: T.xs.copyWith(color: c.muted)),
                  ]),
                ),
                Text(naira(p['total'] as num?), style: T.xl.copyWith(fontWeight: FontWeight.w600, color: c.fg, fontFeatures: T.tabular)),
              ]),
              if (((p['designFee'] as num?) ?? 0) > 0) row('Design (its own line)', naira(p['designFee'] as num?)),
              Divider(height: 16, color: c.line),
              Text(
                  'Lowest price: ${naira(p['floor'] as num?)} (${naira(p['floorUnit'] as num?)} each). Only a director may go lower than the list price, and only both directors, with a reason, below this.',
                  style: T.xs.copyWith(color: c.muted)),
              const SizedBox(height: 4),
              Text(
                  ((p['deposit'] as num?) ?? 0) >= ((p['jobTotal'] as num?) ?? 0)
                      ? 'Paid in full before work starts: ${naira(p['jobTotal'] as num?)}.'
                      : 'Deposit before any supplier is paid: ${naira(p['deposit'] as num?)} of ${naira(p['jobTotal'] as num?)}.',
                  style: T.xs.copyWith(color: c.muted)),
              if (p['market'] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                      'Market price for this quantity: ${naira(p['market'] as num?)} (${((p['vsMarketPct'] as num?) ?? 0) > 0 ? '+' : ''}${p['vsMarketPct']}%)',
                      style: T.xs.copyWith(color: c.muted)),
                ),
              for (final w in List.from(p['warnings'] ?? const []))
                Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: toneColorsOf(context, 'warning').$1, borderRadius: BorderRadius.circular(16)),
                  child: Text('$w', style: T.sm.copyWith(color: toneColorsOf(context, 'warning').$2)),
                ),
            ]),
          ),
        ],
      ],
      const SizedBox(height: 16),
      Wrap(alignment: WrapAlignment.end, spacing: 8, children: [
        ZButton('Cancel', variant: BtnVariant.outline, onPressed: () => Navigator.of(context).pop()),
        ZButton('Add to quote', onPressed: _lines.isEmpty
            ? null
            : () => Navigator.of(context).pop([
                  for (var k = 0; k < _lines.length; k++)
                    {
                      ..._lines[k],
                      if (k == 0) ...{'priceItemId': _id, 'options': _opts, 'urgent': _urgent} else 'kind': 'design',
                    }
                ])),
      ]),
    ]);
  }
}
