import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'order_detail.dart' show InvoicePanel, OrderActions;
import 'request_detail.dart' show QuoteEditor, RequestActions, StaffUpload;
import 'router.dart';

/// /admin/requests/[id] since the job flow (21 Dec 2026): one job from request to handover, as on the website
/// (app/admin/(panel)/requests/[id]/page.js): header, the steps, the Now card, quotes while quoting, then tabs.
/// Data: GET /api/app/requests/[id] `job` (lib/job-page.js, the same loader as the website page).
List<Widget> jobPage(BuildContext context, String id, Map<String, dynamic> d, Future<void> Function() reload) {
  final c = C.of(context);
  final job = Map<String, dynamic>.from(d['job'] as Map);
  final order = job['order'] as Map?;
  final muted = T.base.copyWith(color: c.muted, height: 1.5);
  final badge = Map<String, dynamic>.from(job['badge'] as Map? ?? const {});
  return [
    Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
      Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        GestureDetector(
          onTap: () => Navigator.of(context).maybePop(),
          child: Text('← Requests', style: T.sm.copyWith(color: c.fg, decoration: TextDecoration.underline)),
        ),
        Text('${d['ref']}', style: T.title.copyWith(color: c.fg, height: 1.02)),
        Text(
            [
              d['name'],
              d['divisionLabel'],
              if ((d['service'] ?? '') != '') d['service'],
              webDate((d['createdMs'] as num?)?.toInt()),
            ].join(' · '),
            style: muted),
      ]),
      Row(mainAxisSize: MainAxisSize.min, children: [
        StatusPill('${badge['label'] ?? ''}', tone: '${badge['tone'] ?? 'info'}'),
        if (order != null) ...[
          const SizedBox(width: 8),
          ZButton('Job label',
              icon: 'qr', size: 'sm', variant: BtnVariant.outline, onPressed: () => openHref(context, '/admin/orders/${order['id']}/label')),
        ],
      ]),
    ]),
    ZCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        StepTracker(steps: [for (final s in job['steps'] as List? ?? const []) '$s'], current: (job['index'] as num?)?.toInt() ?? 0),
        const SizedBox(height: 16),
        Text('${job['team'] ?? ''}', style: T.sm.copyWith(color: c.muted)),
      ]),
    ),
    if (job['stopped'] != true) JobNow(requestId: id, job: job, onDone: reload),
    if (job['showQuotes'] == true) QuoteEditor(requestId: id, d: d, onDone: reload),
    _JobTabs(id: id, d: d, job: job, reload: reload),
  ];
}

/// StepTracker (components/ui/app.jsx): dots joined by a line, done and current in primary, labels under them.
class StepTracker extends StatelessWidget {
  const StepTracker({super.key, required this.steps, required this.current});
  final List<String> steps;
  final int current;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    Widget line(bool on) => Expanded(child: Container(height: 2, color: on ? c.primary : c.line));
    return Semantics(
      label: 'Progress',
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < steps.length; i++)
          Expanded(
            child: Column(children: [
              SizedBox(
                height: 16,
                child: Row(children: [
                  // The line into this dot (from the one before) and out to the next, each half the step wide
                  i > 0 ? line(i <= current) : const Spacer(),
                  Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: i <= current ? c.primary : c.line,
                      shape: BoxShape.circle,
                      boxShadow: i == current ? [BoxShadow(color: c.primary.withValues(alpha: .2), spreadRadius: 4)] : null,
                    ),
                  ),
                  i < steps.length - 1 ? line(i + 1 <= current) : const Spacer(),
                ]),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                // Words never break in the middle (as on the website); a word wider than its step shrinks to fit.
                child: Semantics(
                  label: '${steps[i]}${i < current ? ' (done)' : i == current ? ' (current)' : ''}',
                  excludeSemantics: true,
                  child: Wrap(alignment: WrapAlignment.center, children: [
                    for (final w in steps[i].split(' '))
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          w,
                          style: TextStyle(
                            fontSize: 11,
                            height: 1.25,
                            fontWeight: i <= current ? FontWeight.w500 : FontWeight.w400,
                            color: i <= current ? c.fg : c.muted,
                          ),
                        ),
                      ),
                  ]),
                ),
              ),
            ]),
          ),
      ]),
    );
  }
}

/// JobNow's Note: an icon and plain words in a soft box (bg-panel text-muted unless a tone is given).
class _Note extends StatelessWidget {
  const _Note(this.text, {this.icon = 'info', this.tone});
  final String text, icon;
  final String? tone;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final (bg, fg) = tone == null ? (c.panel, c.muted) : toneColorsOf(context, tone!);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: ZIcon(icon, size: 18, color: fg)),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: T.sm.copyWith(color: fg))),
      ]),
    );
  }
}

/// What to do now on a job (components/admin/JobNow.jsx): one clear action for the step it is on. Steps that need
/// nobody (payment arriving, the client approving) only say what the job is waiting for.
class JobNow extends StatefulWidget {
  const JobNow({super.key, required this.requestId, required this.job, required this.onDone});
  final String requestId;
  final Map<String, dynamic> job;
  final Future<void> Function() onDone;
  @override
  State<JobNow> createState() => _JobNowState();
}

class _JobNowState extends State<JobNow> {
  final _note = TextEditingController(), _code = TextEditingController();
  bool _busy = false;

  Map get _order => widget.job['order'] as Map? ?? const {};
  Map get _can => widget.job['can'] as Map? ?? const {};
  num get _owed => (widget.job['owed'] as num?) ?? 0;

  Future<bool> _act(Map<String, dynamic> body, String done) async {
    setState(() => _busy = true);
    final api = ApiScope.read(context);
    final ok = await act(context, () => api.post('/api/admin/orders/${_order['id']}', body), done: done);
    if (mounted) setState(() => _busy = false);
    if (ok) await widget.onDone();
    return ok;
  }

  Widget _card(String title, List<Widget> children) => SectionCard(title: title, big: true, gap: 16, children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 16), children[i]],
      ]);

  @override
  Widget build(BuildContext context) {
    final step = '${widget.job['step']}';
    final produce = _can['produce'] == true;
    switch (step) {
      case 'payment':
        final inv = widget.job['invoice'] as Map?;
        return _card('Waiting for payment', [
          _Note(
              inv != null
                  ? 'The client has invoice ${inv['number']} for ${naira(inv['total'] as num?)}. A card or online transfer moves the job to Design by itself.'
                  : 'The client has accepted. A payment moves the job to Design by itself.',
              icon: 'wallet'),
          if (_can['pay'] == true) const _Note('Paid in cash or to the bank directly? Record it under Money, and the job moves on.'),
        ]);
      case 'design':
        final waiting = _order['status'] == 'proof_sent';
        final proofs = (widget.job['proofs'] as num?)?.toInt() ?? 0;
        return _card(waiting ? 'Waiting for the client to approve the proof' : 'Design and proof', [
          waiting
              ? const _Note(
                  'The client is looking at the proof. When they approve it, the job moves to production by itself. If they ask for changes, you will see them in the Chat and the job comes back here.',
                  icon: 'clock')
              : const _Note('Upload the proof, then press Send proof. The client approves it in their account, as many rounds as needed.'),
          if (produce) ...[
            StaffUpload(requestId: widget.requestId, proof: true, onDone: widget.onDone),
            if (proofs > 0) Text('$proofs proof file(s) shared with the client so far.', style: T.sm.copyWith(color: C.of(context).muted)),
            Field(label: 'Message to the client (optional)', child: ZInput(controller: _note, lines: 2)),
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ZButton(waiting ? 'Send the new proof' : 'Send proof', icon: 'mail', onPressed: _busy || proofs == 0
                  ? null
                  : () async {
                      if (await _act({'action': 'send_proof', 'note': _note.text}, 'Proof sent to the client.')) _note.clear();
                    }),
              if (!waiting) ...[
                const SizedBox(height: 8),
                ZButton('No proof needed: start production', variant: BtnVariant.outline, onPressed: _busy
                    ? null
                    : () => _act({'action': 'start_production', 'note': 'No proof needed.'}, 'Moved to production.')),
              ],
            ]),
          ],
        ]);
      case 'production':
        return _card('In production', [
          _Note(
              'When the job is finished and checked, press Ready. The client gets their collection code at once${_owed > 0 ? ', with a bill for the balance of ${naira(_owed)}' : ''}.'),
          if (produce)
            Align(
              alignment: Alignment.centerLeft,
              child: ZButton('Ready', icon: 'check', onPressed: _busy ? null : () => _act({'action': 'ready'}, 'Marked ready. The client has been told.')),
            ),
        ]);
      case 'ready':
        return _card('Hand over', [
          if (_owed > 0)
            _Note(
                '${naira(_owed)} is still owed. Collect it before handing over. If it is not paid, the job still closes and the amount is recorded as owed for Finance.',
                icon: 'alert',
                tone: 'warning'),
          if (produce) ...[
            Field(
              label: "The client's collection code",
              hint: 'The 8 letters and numbers under their QR code',
              child: ZInput(controller: _code, hint: 'AB12CD34', caps: true, onChanged: (_) => setState(() {})),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ZButton('Hand over and close', icon: 'check', onPressed: _busy || _code.text.trim().length < 8
                  ? null
                  : () => _act({'action': 'close', 'code': _code.text}, 'Handed over. The job is closed.')),
              const SizedBox(height: 8),
              ZButton('Scan instead', icon: 'qr', variant: BtnVariant.outline, onPressed: () => openHref(context, '/admin/scan')),
            ]),
          ],
          const _Note('Delivered outside Kaduna? The client confirms it in their account and the job closes by itself.'),
        ]);
      case 'done':
        return _card('Done', [
          _order['debt'] == true
              ? _Note('Closed with ${naira(_owed)} still owed. It is listed under Money, Invoices, Owed after handover.',
                  icon: 'alert', tone: 'warning')
              : _Note('This job is closed${_order['closedHow'] == 'client' ? '. The client confirmed they received it.' : '.'}',
                  icon: 'check', tone: 'success'),
        ]);
    }
    return const SizedBox.shrink(); // quote: the quote card below is the action
  }
}

/// The job page's tabs (JobTabs): Details, Chat, Files, Money, History and, for those who may, More.
class _JobTabs extends StatefulWidget {
  const _JobTabs({required this.id, required this.d, required this.job, required this.reload});
  final String id;
  final Map<String, dynamic> d, job;
  final Future<void> Function() reload;
  @override
  State<_JobTabs> createState() => _JobTabsState();
}

class _JobTabsState extends State<_JobTabs> {
  late String _tab = '${widget.job['startTab'] ?? 'details'}';

  @override
  Widget build(BuildContext context) {
    final d = widget.d, job = widget.job;
    final can = job['can'] as Map? ?? const {};
    final op = job['orderPage'] as Map?;
    final messages = List<Map>.from(d['messages'] ?? const []), files = List<Map>.from(d['files'] ?? const []);
    final more = can['assign'] == true || op?['canEdit'] == true;
    final tabs = [
      ('details', 'Details'),
      ('chat', 'Chat'),
      ('files', 'Files'),
      ('money', 'Money'),
      ('history', 'History'),
      if (more) ('more', 'More'),
    ];
    if (!tabs.any((t) => t.$1 == _tab)) _tab = 'details';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Align(
        alignment: Alignment.centerLeft,
        child: Segmented(
          items: tabs,
          badges: {'chat': messages.length, 'files': files.length},
          current: _tab,
          onChanged: (v) => setState(() => _tab = v),
        ),
      ),
      const SizedBox(height: 16),
      switch (_tab) {
        'chat' => _chat(context, messages, can['chat'] == true),
        'files' => _files(context, files, can['chat'] == true),
        'money' => _money(context, op),
        'history' => _history(context),
        'more' => _more(op, can['assign'] == true),
        _ => _details(context),
      },
    ]);
  }

  Widget _details(BuildContext context) {
    final c = C.of(context), d = widget.d;
    final details = List<Map>.from(d['details'] ?? const []);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionCard(title: 'Client', children: [
        Text([d['name'], if ((d['organisation'] ?? '') != '') d['organisation']].join(' · '), style: T.base.copyWith(color: c.fg)),
        Wrap(children: [
          GestureDetector(onTap: () => callNumber('${d['phone']}'), child: Text('${d['phone']}', style: T.base.copyWith(color: c.fg))),
          Text(' · ', style: T.base.copyWith(color: c.fg)),
          GestureDetector(onTap: () => openExternal('mailto:${d['email']}'), child: Text('${d['email']}', style: T.base.copyWith(color: c.fg))),
        ]),
        if ((d['city'] ?? '') != '') Text('${d['city']}', style: T.base.copyWith(color: c.muted)),
      ]),
      const SizedBox(height: 16),
      SectionCard(title: 'What they asked for', children: [
        for (final a in details)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${a['label']}', style: T.sm.copyWith(color: c.muted)),
              Text('${a['value']}', style: T.sm.copyWith(color: c.fg)),
            ]),
          ),
      ]),
    ]);
  }

  Widget _chat(BuildContext context, List<Map> messages, bool canChat) {
    final c = C.of(context);
    return ZCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (messages.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 16), child: Text('No messages yet.', style: T.base.copyWith(color: c.muted))),
        for (final m in messages)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: m['internal'] == true ? const EdgeInsets.all(8) : EdgeInsets.zero,
            decoration:
                m['internal'] == true ? BoxDecoration(color: c.primary.withValues(alpha: .2), borderRadius: BorderRadius.circular(8)) : null,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${m['by']} · ${webDate((m['at'] as num?)?.toInt())} · ${m['who'] ?? m['kind'] ?? ''}', style: T.xs.copyWith(color: c.muted)),
              Text('${m['text']}', style: T.sm.copyWith(color: c.fg)),
            ]),
          ),
        if (canChat) ChatBox(requestId: widget.id, onDone: widget.reload),
      ]),
    );
  }

  Widget _files(BuildContext context, List<Map> files, bool canAttach) {
    final c = C.of(context);
    return ZCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (files.isEmpty) Text('No files.', style: T.base.copyWith(color: c.muted)),
        for (final f in files)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Expanded(
                child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: '${f['name']}'),
                      TextSpan(text: ' · ${f['who'] ?? f['source']}', style: TextStyle(color: c.muted)),
                    ]),
                    style: T.sm.copyWith(color: c.fg)),
              ),
              const SizedBox(width: 8),
              StatusPill('${f['status']}', tone: '${f['tone']}', dot: false),
            ]),
          ),
        if (files.any((f) => f['status'] == 'pending'))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Files still being checked for viruses cannot be opened yet.', style: T.sm.copyWith(color: c.muted)),
          ),
        if (canAttach) ...[
          const SizedBox(height: 16),
          Divider(height: 1, color: c.line),
          const SizedBox(height: 16),
          Text('Attach a file', style: T.sm.copyWith(color: c.muted)),
          const SizedBox(height: 4),
          StaffUpload(requestId: widget.id, onDone: widget.reload),
        ],
      ]),
    );
  }

  Widget _money(BuildContext context, Map? op) {
    final c = C.of(context);
    if (op == null) return ZCard(child: Text('Nothing to pay until the client accepts a quote.', style: T.base.copyWith(color: c.muted)));
    final pays = List<Map>.from(op['payments'] ?? const []);
    final total = (op['total'] as num?) ?? 0, paid = (op['paid'] as num?) ?? 0;
    final owed = (widget.job['owed'] as num?) ?? 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ZCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text.rich(
              TextSpan(children: [
                TextSpan(text: 'Total ${naira(total)} · Paid ${naira(paid)} · '),
                TextSpan(text: 'Still to pay ${naira(owed)}', style: const TextStyle(fontWeight: FontWeight.w600)),
              ]),
              style: T.base.copyWith(color: c.fg)),
          if (pays.isNotEmpty) const SizedBox(height: 12),
          for (final p in pays)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text.rich(
                  TextSpan(children: [
                    TextSpan(
                        text:
                            '${webDate((p['at'] as num?)?.toInt())} · ${naira(p['amount'] as num?)} · ${p['method']}${(p['reference'] ?? '') != '' ? ' · ${p['reference']}' : ''} '),
                    TextSpan(text: '(${p['recordedBy']})', style: TextStyle(color: c.muted)),
                  ]),
                  style: T.sm.copyWith(color: c.fg)),
            ),
        ]),
      ),
      if (op['invoicesShown'] == true) ...[
        const SizedBox(height: 16),
        InvoicePanel(order: Map<String, dynamic>.from(op), onDone: widget.reload),
      ],
    ]);
  }

  Widget _history(BuildContext context) {
    final c = C.of(context);
    final history = List<Map>.from(widget.job['history'] ?? const []);
    return ZCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final h in history)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${webDate((h['at'] as num?)?.toInt())} · ${h['by']}', style: TextStyle(color: c.muted)),
                  TextSpan(text: ' ${(h['label'] ?? '') != '' ? 'Moved to ${h['label']}.' : ''} ${h['note'] ?? ''}'),
                ]),
                style: T.sm.copyWith(color: c.fg)),
          ),
      ]),
    );
  }

  // Rare cases only: reassign, drop a request, put a job on hold or cancel it, change the delivery details.
  Widget _more(Map? op, bool assign) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (assign)
          RequestActions(
            id: widget.id,
            status: '${widget.d['status']}',
            assignedTo: '${widget.d['assignedTo'] ?? ''}',
            staff: [for (final s in List<Map>.from(widget.d['staffList'] ?? const [])) (value: '${s['uid']}', label: '${s['name']}')],
            statuses: optsFrom(widget.d['statusOptions']),
            chat: false,
            title: 'Sales person and request status',
            onDone: widget.reload,
          ),
        if (assign && op?['canEdit'] == true) const SizedBox(height: 16),
        if (op?['canEdit'] == true) OrderActions(d: {...Map<String, dynamic>.from(op!), 'canPay': false}, onDone: widget.reload),
      ]);
}

/// ChatBox: write to the client (email and phone notification), or leave a note only staff see.
class ChatBox extends StatefulWidget {
  const ChatBox({super.key, required this.requestId, required this.onDone});
  final String requestId;
  final Future<void> Function() onDone;
  @override
  State<ChatBox> createState() => _ChatBoxState();
}

class _ChatBoxState extends State<ChatBox> {
  final _body = TextEditingController();
  bool _busy = false;

  Future<void> _call(String action, String done) async {
    setState(() => _busy = true);
    final api = ApiScope.read(context);
    final ok = await act(context, () => api.post('/api/admin/requests/${widget.requestId}', {'action': action, 'body': _body.text}), done: done);
    if (mounted) setState(() => _busy = false);
    if (ok) {
      _body.clear();
      await widget.onDone();
    }
  }

  @override
  Widget build(BuildContext context) {
    final empty = _body.text.trim().isEmpty;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(
        label: 'Message',
        child: ZInput(
            controller: _body, lines: 3, hint: 'Write to the client, or leave a note for the team…', onChanged: (_) => setState(() {})),
      ),
      const SizedBox(height: 8),
      ZButton('Send to client', icon: 'mail', size: 'sm', block: true, onPressed: _busy || empty ? null : () => _call('message', 'Sent to the client.')),
      const SizedBox(height: 8),
      ZButton('Team note only', size: 'sm', block: true, variant: BtnVariant.outline, onPressed: _busy || empty ? null : () => _call('note', 'Note saved.')),
    ]);
  }
}

/// /admin/orders/[id]: the website now opens the order's job page. Orders made without a request keep their own page.
class OrderToJob extends StatefulWidget {
  const OrderToJob({super.key, required this.id, required this.fallback});
  final String id;
  final Widget Function() fallback;
  @override
  State<OrderToJob> createState() => _OrderToJobState();
}

class _OrderToJobState extends State<OrderToJob> {
  late final Future<dynamic> _order = ApiScope.read(context).get('/api/app/orders/${widget.id}');
  @override
  Widget build(BuildContext context) {
    final fallback = widget.fallback;
    return FutureBuilder<dynamic>(
      future: _order,
      builder: (context, s) {
        final rid = s.data is Map ? (s.data as Map)['requestId'] : null;
        if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (rid == null) return fallback();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) (shellNav.currentState ?? Navigator.of(context)).pushReplacement(routeFor('/admin/requests/$rid'));
        });
        return const Center(child: CircularProgressIndicator());
      },
    );
  }
}
