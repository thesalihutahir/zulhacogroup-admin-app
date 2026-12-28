import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/motion.dart';
import '../ui/rows.dart';
import 'books.dart' show saveDownload;
import 'order_detail.dart' show InvoicePanel, OrderActions;
import 'page.dart';
import 'request_detail.dart' show QuoteEditor, RequestActions, StaffUpload;
import 'router.dart';
import 'take_payment.dart' show MoneyLines, owesRows, takePayment;

/// /admin/jobs/[id] (app/admin/(panel)/jobs/[id]/page.js): one job from request to handover: the steps, what to do
/// now, the money, then one row for each other part. [pay]: open the payment sheet at once (after a new job, or when
/// the customer agrees). Data: GET /api/app/requests/[id] (lib/job-page.js, the same loader as the website page).
class JobPage extends StatefulWidget {
  const JobPage({super.key, required this.id, this.pay = false});
  final String id;
  final bool pay;
  @override
  State<JobPage> createState() => _JobPageState();
}

class _JobPageState extends State<JobPage> {
  final _page = GlobalKey<DataPageState>();
  late bool _start = widget.pay;
  bool _price = false; // "Change the price" is open

  /// The newest data, so an open part (messages, files) shows what was just added.
  final _live = ValueNotifier<Map<String, dynamic>?>(null);

  @override
  void dispose() {
    _live.dispose();
    super.dispose();
  }

  Future<void> _reload() async => _page.currentState?.reload();

  /// Everything the payment sheet needs, or null when nothing can be paid here.
  Map? _payable(Map<String, dynamic> d) {
    final job = d['job'] as Map, order = job['order'] as Map?;
    if (order == null || (job['can'] as Map?)?['pay'] != true || job['stopped'] == true || ((job['owed'] as num?) ?? 0) <= 0) return null;
    return {'orderId': order['id'], 'name': d['name'], 'what': job['what'], 'owed': job['owed'], 'start': job['startAmount']};
  }

  Future<void> _pay(Map job) async {
    if (await takePayment(context, job)) await _reload();
  }

  Future<void> _agreed() async {
    await _reload();
    final d = _live.value;
    final job = d == null ? null : _payable(d);
    if (job != null && mounted) await _pay(job);
  }

  Widget _card(List<Widget> children) => ZCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children));

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/jobs/${widget.id}',
        load: (ctx) async {
          final d = Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/requests/${widget.id}') as Map);
          _live.value = d;
          return d;
        },
        builder: (context, d, reload) {
          final c = C.of(context);
          final job = Map<String, dynamic>.from(d['job'] as Map);
          final order = job['order'] as Map?, op = job['orderPage'] as Map?;
          final phone = '${d['phone'] ?? ''}', name = '${d['name'] ?? ''}', first = name.split(' ').first;
          final payable = _payable(d);
          if (_start) {
            _start = false;
            if (payable != null) WidgetsBinding.instance.addPostFrameCallback((_) => _pay(payable));
          }
          final files = List<Map>.from(d['files'] ?? const []), asked = _asked(context, d);
          final editor = QuoteEditor(key: const ValueKey('price'), requestId: widget.id, d: d, onDone: reload);
          return [
            PageHeader(
              title: name,
              sub: order != null
                  ? 'Job ${job['orderNo'] ?? d['ref']}'
                  : '${job['assisted'] == true ? 'Written down' : 'Sent online'} ${fmtWhen((d['createdMs'] as num?)?.toInt())}',
              actions: [
                if (phone.isNotEmpty) ...[
                  RoundButton('phone', label: 'Call $name', filled: true, onTap: () => callNumber(phone)),
                  RoundButton('whatsapp',
                      label: 'WhatsApp $name',
                      filled: true,
                      onTap: () => whatsapp(phone, 'Hello $first, this is Zulhaco about ${job['ref'] ?? d['ref']}.')),
                ],
                if (order != null)
                  RoundButton('printer', label: 'Label', filled: true, onTap: () => openHref(context, '/admin/orders/${order['id']}/label')),
              ],
            ),
            _card([
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Text(
                      '${job['what'] ?? ''}${'${job['dueLabel'] ?? ''}'.isEmpty ? '' : '. ${order != null ? 'Due' : 'Needed by'} ${job['dueLabel']}'}',
                      style: T.sm.copyWith(fontSize: 13, color: c.muted)),
                ),
                if (job['stopped'] == true || job['held'] == true) ...[
                  const SizedBox(width: 8),
                  StatusPill('${(job['badge'] as Map?)?['label'] ?? (job['stopped'] == true ? 'Stopped' : 'On hold')}',
                      tone: job['stopped'] == true ? 'danger' : 'warning'),
                ],
              ]),
              const SizedBox(height: 16),
              StepTracker(steps: [for (final s in job['steps'] as List? ?? const []) '$s'], current: (job['index'] as num?)?.toInt() ?? 0),
            ]),
            if (order == null && (asked != null || files.isNotEmpty))
              _card([
                Text('What they asked for', style: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: c.fg)),
                if (asked != null) ...[const SizedBox(height: 8), asked],
                for (final f in files) _fileRow(context, f),
              ]),
            if (job['stopped'] != true && _hasNow(job)) JobNow(requestId: widget.id, job: job, name: first, onDone: reload, onAgreed: _agreed),
            if (job['showQuotes'] == true && order == null)
              if (job['quoteOut'] == null)
                editor
              else ...[
                Semantics(
                  button: true,
                  expanded: _price,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => _price = !_price),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(children: [
                        Text('Change the price', style: T.base.copyWith(fontWeight: FontWeight.w500, color: c.link)),
                        const SizedBox(width: 8),
                        ZIcon(_price ? 'up' : 'down', size: 16, color: c.link),
                      ]),
                    ),
                  ),
                ),
                if (_price) editor,
              ],
            if (order != null)
              _card([
                MoneyLines(owesRows({'total': op?['total'], 'paid': op?['paid'], 'owed': job['owed']})),
                if (payable != null) ...[const SizedBox(height: 14), ZButton('Take payment', block: true, onPressed: () => _pay(payable))],
              ]),
            Items(children: _rows(context, d, job, op)),
          ];
        },
      );

  // A price that is not sent yet is worked on in the price box, so there is nothing else to say.
  static bool _hasNow(Map job) => !{'request', 'quote'}.contains(job['step']) || job['quoteOut'] != null;

  /// Their own words, or null when they left none.
  Widget? _asked(BuildContext context, Map d) {
    final c = C.of(context);
    final answers = List<Map>.from(d['answers'] ?? const []);
    if (answers.isEmpty) return null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < answers.length; i++) ...[
        if (i > 0) const SizedBox(height: 12),
        if (answers.length > 1) Text('${answers[i]['label']}', style: T.sm.copyWith(fontSize: 13, color: c.muted)),
        Text('${answers[i]['value']}', style: T.base.copyWith(height: 1.5, color: c.fg)),
      ],
    ]);
  }

  Widget _fileRow(BuildContext context, Map f) {
    final clean = f['status'] == 'clean', pending = f['status'] == 'pending', proof = f['kind'] == 'proof';
    return Item(
      icon: proof ? 'image' : 'file',
      tone: clean || pending ? null : 'danger',
      title: '${f['name']}',
      sub: [
        proof ? 'Proof' : (f['source'] == 'customer' ? 'From the customer' : 'From staff'),
        clean ? 'safe to open' : (pending ? 'still being checked' : 'blocked, not safe'),
      ].join(', '),
      onTap: clean ? () => saveDownload(context, '/api/files/${f['id']}') : null,
    );
  }

  String _count(int n, String one, String more) => n == 1 ? '1 $one' : '$n $more';

  List<Widget> _rows(BuildContext context, Map<String, dynamic> d, Map job, Map? op) {
    const into = {'cash': 'Cash box', 'transfer': 'Moniepoint', 'jaiz': 'Jaiz', 'pos': 'Moniepoint', 'paystack': 'Paystack'};
    final messages = List<Map>.from(d['messages'] ?? const []), files = List<Map>.from(d['files'] ?? const []);
    final last = messages.where((m) => m['internal'] != true).lastOrNull;
    final proofs = files.where((f) => f['kind'] == 'proof').length, art = files.length - proofs;
    final history = List<Map>.from(job['history'] ?? const []), can = job['can'] as Map? ?? const {};
    final change = can['assign'] == true || op?['canEdit'] == true;
    final said = '${last?['text'] ?? ''}'.replaceAll(RegExp(r'\s+'), ' ');
    final bills = List.from(op?['invoices'] ?? const []).length;
    void open(String title, Widget Function(BuildContext ctx, Map<String, dynamic> d) body, {bool canvas = true}) => showZDrawer<void>(
          context,
          title: title,
          canvas: canvas,
          body: (_) => ValueListenableBuilder(valueListenable: _live, builder: (ctx, v, _) => body(ctx, v ?? d)),
        );
    return [
      for (final p in List<Map>.from(op?['payments'] ?? const []))
        Item(
          icon: 'arrow-in',
          title: '${naira(p['amount'] as num?)} received',
          sub: [
            into['${p['method']}'.toLowerCase()] ?? '${p['method']}',
            fmtWhen((p['at'] as num?)?.toInt()),
            if ('${p['recordedBy'] ?? ''}'.isNotEmpty) 'taken by ${p['recordedBy']}',
          ].join(', '),
        ),
      Item(
          icon: 'mail',
          title: 'Messages',
          sub: said.isEmpty ? 'None yet' : '“${said.length > 80 ? said.substring(0, 80) : said}”',
          onTap: () => open('Messages', _chat, canvas: false)),
      Item(
          icon: 'file',
          title: 'Files',
          sub: files.isEmpty ? 'None yet' : [if (art > 0) _count(art, 'file', 'files'), if (proofs > 0) _count(proofs, 'proof', 'proofs')].join(' and '),
          onTap: () => open('Files', _files)),
      Item(icon: 'user', title: 'Customer and delivery', sub: '${d['phone'] ?? ''}', onTap: () => open('Customer and delivery', _details, canvas: false)),
      if (op?['invoicesShown'] == true)
        Item(
            icon: 'receipt',
            title: 'Bills and receipts',
            sub: _count(bills, 'bill', 'bills'),
            onTap: () => open('Bills and receipts',
                (ctx, d) => InvoicePanel(order: Map<String, dynamic>.from((d['job'] as Map)['orderPage'] as Map), onDone: _reload))),
      Item(
          icon: 'clock',
          title: 'Everything that happened',
          sub: _count(history.length, 'entry', 'entries'),
          onTap: () => open('Everything that happened', _history, canvas: false)),
      if (change)
        Item(icon: 'cog', title: 'Change or stop this job', sub: 'Due date, delivery, hold or cancel', onTap: () => open('Change or stop this job', _change)),
    ];
  }

  Widget _chat(BuildContext context, Map<String, dynamic> d) {
    final c = C.of(context);
    final messages = List<Map>.from(d['messages'] ?? const []);
    final (wbg, wfg) = toneColorsOf(context, 'warning');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (messages.isEmpty) Text('No messages yet.', style: T.base.copyWith(color: c.muted)),
      for (final m in messages)
        Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: m['internal'] == true ? const EdgeInsets.all(12) : EdgeInsets.zero,
          decoration: m['internal'] == true ? BoxDecoration(color: wbg, borderRadius: BorderRadius.circular(16)) : null,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${m['by']}, ${fmtWhen((m['at'] as num?)?.toInt())}${m['internal'] == true ? ', team note' : ''}',
                style: T.sm.copyWith(fontSize: 13, color: m['internal'] == true ? wfg : c.muted)),
            const SizedBox(height: 2),
            Text('${m['text']}', style: T.base.copyWith(height: 1.5, color: m['internal'] == true ? wfg : c.fg)),
          ]),
        ),
      if (((d['job'] as Map)['can'] as Map?)?['chat'] == true) ...[
        const SizedBox(height: 8),
        SoftFields(child: ChatBox(requestId: widget.id, onDone: _reload)),
      ],
    ]);
  }

  Widget _files(BuildContext context, Map<String, dynamic> d) {
    final files = List<Map>.from(d['files'] ?? const []);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (files.isEmpty)
        Text('No files yet.', style: T.base.copyWith(color: C.of(context).muted))
      else
        Items(children: [for (final f in files) _fileRow(context, f)]),
      if (((d['job'] as Map)['can'] as Map?)?['chat'] == true) ...[
        const SizedBox(height: 16),
        SoftFields(child: ZCard(child: StaffUpload(requestId: widget.id, onDone: _reload))),
      ],
    ]);
  }

  Widget _details(BuildContext context, Map<String, dynamic> d) {
    final job = d['job'] as Map, delivery = job['delivery'] as Map? ?? const {}, asked = _asked(context, d);
    String v(dynamic x) => '${x ?? ''}'.trim();
    final artwork = List<Map>.from(d['details'] ?? const []).where((x) => x['label'] == 'Artwork').firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (asked != null) ...[asked, const SizedBox(height: 24)],
      MoneyLines([
        ('Customer', [d['name'], d['organisation']].map(v).where((x) => x.isNotEmpty).join(', '), false),
        if (v(d['phone']).isNotEmpty) ('Phone', v(d['phone']), false),
        if (v(d['email']).isNotEmpty) ('Email', v(d['email']), false),
        if (v(d['city']).isNotEmpty) ('City', v(d['city']), false),
        if (artwork != null) ('Artwork', v(artwork['value']), false),
        if (v(job['dueLabel']).isNotEmpty) ('Needed by', v(job['dueLabel']), false),
        (
          'How they get it',
          delivery['method'] == 'collection' ? 'They collect it' : ['We deliver it', v(delivery['address'])].where((x) => x.isNotEmpty).join(', '),
          false
        ),
        ('Front desk', v(job['frontDesk']).isEmpty ? 'Nobody yet' : v(job['frontDesk']), false),
        if (job['order'] != null) ('Production', v(job['production']).isEmpty ? 'Nobody yet' : v(job['production']), false),
      ]),
      const SizedBox(height: 20),
      Row(children: [
        if (v(d['phone']).isNotEmpty) Expanded(child: ZButton('Call', icon: 'phone', variant: BtnVariant.soft, block: true, onPressed: () => callNumber(v(d['phone'])))),
        if (v(d['phone']).isNotEmpty && v(d['email']).isNotEmpty) const SizedBox(width: 10),
        if (v(d['email']).isNotEmpty)
          Expanded(child: ZButton('Email', icon: 'mail', variant: BtnVariant.soft, block: true, onPressed: () => openExternal('mailto:${v(d['email'])}'))),
      ]),
    ]);
  }

  Widget _history(BuildContext context, Map<String, dynamic> d) {
    final c = C.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final h in List<Map>.from((d['job'] as Map)['history'] ?? const []))
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(['${h['label'] ?? ''}'.isEmpty ? '' : 'Moved to ${h['label']}.', '${h['note'] ?? ''}'].where((x) => x.isNotEmpty).join(' '),
                style: T.base.copyWith(height: 1.5, color: c.fg)),
            const SizedBox(height: 2),
            Text('${h['by']}, ${fmtWhen((h['at'] as num?)?.toInt())}', style: T.sm.copyWith(fontSize: 13, color: c.muted)),
          ]),
        ),
    ]);
  }

  // Rare cases only: reassign, drop a request, put a job on hold or cancel it, change the delivery details.
  Widget _change(BuildContext context, Map<String, dynamic> d) {
    final job = d['job'] as Map, op = job['orderPage'] as Map?;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if ((job['can'] as Map?)?['assign'] == true) ...[
        RequestActions(
          id: widget.id,
          status: '${d['status']}',
          assignedTo: '${d['assignedTo'] ?? ''}',
          staff: [for (final s in List<Map>.from(d['staffList'] ?? const [])) (value: '${s['uid']}', label: '${s['name']}')],
          statuses: optsFrom(d['statusOptions']),
          chat: false,
          title: 'Sales person and request status',
          onDone: _reload,
        ),
        const SizedBox(height: 16),
      ],
      if (op?['canEdit'] == true) OrderActions(d: {...Map<String, dynamic>.from(op!), 'canPay': false}, onDone: _reload),
    ]);
  }
}

/// StepTracker (components/ui/app.jsx): dots joined by a line, done and current in primary, labels under them.
class StepTracker extends StatelessWidget {
  const StepTracker({super.key, required this.steps, required this.current});
  final List<String> steps;
  final int current;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    TextStyle style(int i) => T.xs.copyWith(
        fontSize: 11, height: 1.3, fontWeight: i <= current ? FontWeight.w500 : FontWeight.w400, color: i <= current ? c.fg : c.muted);
    // Each step is as wide as its longest word, so all the words are one size (and shrink together on a small screen).
    int wide(int i) => [
          for (final w in steps[i].split(' '))
            (TextPainter(text: TextSpan(text: w, style: style(i)), textDirection: TextDirection.ltr)..layout()).width.ceil() + 6
        ].reduce((a, b) => a > b ? a : b);
    final slow = Motion.of(context, 420);
    Widget line(bool on) => Expanded(child: AnimatedContainer(duration: slow, height: 2, color: on ? c.primary : c.line));
    return Semantics(
      label: 'Progress',
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < steps.length; i++)
          Expanded(
            flex: wide(i),
            child: Column(children: [
              SizedBox(
                height: 16,
                child: Row(children: [
                  // The line into this dot (from the one before) and out to the next, each half the step wide
                  i > 0 ? line(i <= current) : const Spacer(),
                  AnimatedContainer(
                    duration: slow,
                    curve: Curves.easeOut,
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
              Semantics(
                label: '${steps[i]}${i < current ? ' (done)' : i == current ? ' (current)' : ''}',
                excludeSemantics: true,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(steps[i].replaceAll(' ', '\n'), textAlign: TextAlign.center, style: style(i)),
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
/// nobody (payment arriving, the customer approving) only say what the job is waiting for.
class JobNow extends StatefulWidget {
  const JobNow({super.key, required this.requestId, required this.job, required this.name, required this.onDone, required this.onAgreed});
  final String requestId, name;
  final Map<String, dynamic> job;
  final Future<void> Function() onDone, onAgreed;
  @override
  State<JobNow> createState() => _JobNowState();
}

class _JobNowState extends State<JobNow> {
  final _note = TextEditingController(), _code = TextEditingController();
  bool _busy = false, _adding = false;

  @override
  void dispose() {
    _note.dispose();
    _code.dispose();
    super.dispose();
  }

  Map get _order => widget.job['order'] as Map? ?? const {};
  Map get _can => widget.job['can'] as Map? ?? const {};
  num get _owed => (widget.job['owed'] as num?) ?? 0;

  Future<bool> _post(String path, Map<String, dynamic> body, String done, [Future<void> Function()? then]) async {
    setState(() => _busy = true);
    final api = ApiScope.read(context);
    final ok = await act(context, () => api.post(path, body), done: done);
    if (mounted) setState(() => _busy = false);
    if (ok) await (then ?? widget.onDone)();
    return ok;
  }

  Future<bool> _act(Map<String, dynamic> body, String done) => _post('/api/admin/orders/${_order['id']}', body, done);

  Widget _card(String title, List<Widget> children) => ZCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: T.lg.copyWith(fontWeight: FontWeight.w600, letterSpacing: -.35, color: C.of(context).fg)),
          for (final w in children) ...[const SizedBox(height: 14), w],
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final c = C.of(context), who = widget.name;
    switch ('${widget.job['step']}') {
      case 'request' || 'quote':
        final q = widget.job['quoteOut'] as Map?;
        if (q == null) return const SizedBox.shrink();
        final pay = _can['pay'] == true;
        return _card('Waiting for the customer’s answer', [
          Text('The price is ${naira(q['total'] as num?)}. They can accept it on their link or in their account, or tell you here.',
              style: T.base.copyWith(color: c.muted)),
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_can['quote'] == true)
              ZButton(pay ? 'They agreed: take payment' : 'They agreed',
                  icon: pay ? 'wallet' : 'check',
                  loading: _busy,
                  onPressed: () => _post('/api/admin/quotes', {'action': 'mark_accepted', 'quoteId': q['id'], 'note': 'Agreed with staff.'}, 'Price agreed.',
                      pay ? widget.onAgreed : null)),
            if ('${q['message'] ?? ''}'.isNotEmpty) ...[
              const SizedBox(height: 8),
              ZButton('Send on WhatsApp', icon: 'whatsapp', variant: BtnVariant.outline, onPressed: () => whatsapp('${q['phone'] ?? ''}', '${q['message']}')),
            ],
          ]),
        ]);
      case 'payment':
        final inv = widget.job['invoice'] as Map?;
        return _card('Waiting for payment', [
          _Note(
              inv != null
                  ? 'The customer has invoice ${inv['number']} for ${naira(inv['total'] as num?)}. A card or online transfer moves the job to Design by itself.'
                  : 'The customer has agreed. A payment moves the job to Design by itself.',
              icon: 'wallet'),
        ]);
      case 'design':
        return _design(context);
      case 'production':
        return _card('In production', [
          _Note(
              'When the job is finished and checked, press Ready. The client gets their collection code at once${_owed > 0 ? ', with a bill for the balance of ${naira(_owed)}' : ''}.'),
          if (_can['produce'] == true)
            ZButton('Ready', icon: 'check', loading: _busy, onPressed: () => _act({'action': 'ready'}, 'Marked ready. The client has been told.')),
        ]);
      case 'ready':
        return _card('Hand over', [
          if (_owed > 0)
            _Note(
                '${naira(_owed)} is still owed. Collect it before handing over. If it is not paid, the job still closes and the amount is recorded as owed for Finance.',
                icon: 'alert',
                tone: 'warning'),
          if (_can['handover'] == true) ...[
            SoftFields(
              child: Field(
                label: 'The customer’s collection code',
                hint: 'The 8 letters and numbers on the receipt or in their account',
                child: ZInput(controller: _code, hint: 'K7M4 PX2R', caps: true, onChanged: (_) => setState(() {})),
              ),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ZButton('Hand over and close', icon: 'check', loading: _busy, onPressed: _code.text.replaceAll(RegExp(r'\s'), '').length < 8
                  ? null
                  : () => _act({'action': 'close', 'code': _code.text}, 'Handed over. The job is closed.')),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: ZButton('Scan', icon: 'qr', block: true, variant: BtnVariant.outline, onPressed: () => _handOver(''))),
                const SizedBox(width: 8),
                Expanded(child: ZButton('No code', block: true, variant: BtnVariant.outline, onPressed: () => _handOver('?job=${widget.requestId}'))),
              ]),
            ]),
          ],
          const _Note('Delivered outside Kaduna? The client confirms it in their account and the job closes by itself.'),
        ]);
      case 'done':
        return _card('Done', [
          _order['debt'] == true
              ? _Note('Closed with ${naira(_owed)} still owed. It is listed under Money, Invoices, Owed after handover.', icon: 'alert', tone: 'warning')
              : _Note('This job is closed${_order['closedHow'] == 'client' ? '. $who confirmed they received it.' : '.'}', icon: 'check', tone: 'success'),
        ]);
    }
    return const SizedBox.shrink();
  }

  Future<void> _handOver(String q) async {
    await openHref(context, '/admin/scan$q');
    await widget.onDone();
  }

  /// The proof as a picture (approved 27 Dec 2026): what was sent, when, and the button to send a new one.
  Widget _design(BuildContext context) {
    final c = C.of(context), who = widget.name;
    final proof = widget.job['proof'] as Map? ?? const {};
    final n = (proof['count'] as num?)?.toInt() ?? 0, waiting = _order['status'] == 'proof_sent', may = _can['produce'] == true;
    final sent = fmtWhen((proof['sentAt'] as num?)?.toInt());
    return ZCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: n > 0 ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
          if (n > 0) ...[ProofPicture(file: proof['file'] as String?, picture: proof['picture'] == true), const SizedBox(width: 16)],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(waiting ? 'Proof $n is with $who' : (n > 0 ? 'Proof $n is not sent yet' : 'Design and proof'),
                  style: T.base.copyWith(fontSize: 15, height: 1.35, fontWeight: FontWeight.w600, letterSpacing: -.15, color: c.fg)),
              const SizedBox(height: 6),
              Text(
                  waiting
                      ? '${sent.isEmpty ? '' : 'Sent $sent. '}Printing can start once $who approves it.'
                      : n > 0
                          ? 'Send it so $who can approve it.'
                          : 'Add the proof as a picture or PDF. $who approves it before printing starts.',
                  style: T.sm.copyWith(fontSize: 13, height: 1.45, color: c.muted)),
              if (may && !_adding) ...[
                const SizedBox(height: 14),
                ZButton(waiting ? 'Send new proof' : (n > 0 ? 'Send proof' : 'Add the proof'),
                    size: 'sm',
                    block: n > 0,
                    variant: waiting ? BtnVariant.outline : BtnVariant.primary,
                    onPressed: () => setState(() => _adding = true)),
              ],
            ]),
          ),
        ]),
        if (may && _adding)
          SoftFields(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SizedBox(height: 16),
              StaffUpload(requestId: widget.requestId, proof: true, onDone: widget.onDone),
              const SizedBox(height: 14),
              Field(label: 'Message to $who, if needed', child: ZInput(controller: _note, lines: 2)),
              const SizedBox(height: 14),
              ZButton('Send proof to $who', icon: 'mail', block: true, loading: _busy, onPressed: n == 0
                  ? null
                  : () async {
                      if (await _act({'action': 'send_proof', 'note': _note.text}, 'Proof sent to $who.') && mounted) {
                        setState(() {
                          _note.clear();
                          _adding = false;
                        });
                      }
                    }),
            ]),
          ),
        if (may && !waiting)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _busy ? null : () => _act({'action': 'start_production', 'note': 'No proof needed.'}, 'Moved to production.'),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  alignment: Alignment.centerLeft,
                  child: Text('No proof needed, start printing', style: T.sm.copyWith(fontWeight: FontWeight.w600, color: c.fg)),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// The latest proof: a picture when it is one, a file tile otherwise. A tap shows it on the whole screen.
class ProofPicture extends StatefulWidget {
  const ProofPicture({super.key, required this.file, required this.picture});
  final String? file; // null while it is still being checked for viruses
  final bool picture;
  @override
  State<ProofPicture> createState() => _ProofPictureState();
}

class _ProofPictureState extends State<ProofPicture> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ProofPicture old) {
    super.didUpdateWidget(old);
    if (old.file != widget.file || old.picture != widget.picture) {
      _bytes = null;
      _load();
    }
  }

  Future<void> _load() async {
    final id = widget.file;
    if (id == null || !widget.picture) return;
    try {
      final f = await ApiScope.read(context).download('/api/files/$id', {'view': '1'});
      if (mounted && widget.file == id) setState(() => _bytes = f.bytes);
    } catch (_) {/* the tile then offers the file itself */}
  }

  void _show() => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (ctx) => Scaffold(
          backgroundColor: C.of(ctx).canvas,
          body: SafeArea(
            child: Column(children: [
              Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 12), child: PageHeader(close: true, onBack: () => Navigator.of(ctx).pop())),
              Expanded(child: InteractiveViewer(maxScale: 6, child: Center(child: Image.memory(_bytes!, semanticLabel: 'The latest proof')))),
            ]),
          ),
        ),
      ));

  @override
  Widget build(BuildContext context) {
    final c = C.of(context), file = widget.file;
    return Semantics(
      button: file != null,
      label: _bytes != null ? 'See the proof' : (file != null ? 'Download the proof' : 'The proof is being checked'),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: _bytes != null ? _show : (file == null ? null : () => saveDownload(context, '/api/files/$file')),
        child: Container(
          width: 104,
          height: 130,
          clipBehavior: Clip.antiAlias,
          foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: c.line)),
          decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(18)),
          child: _bytes != null
              ? Image.memory(_bytes!, fit: BoxFit.cover, errorBuilder: (_, _, _) => Center(child: ZIcon('file', size: 28, color: c.muted)))
              : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  ZIcon('file', size: 28, color: c.muted),
                  const SizedBox(height: 6),
                  Text(file == null ? 'Being checked' : 'Open the file', style: T.sm.copyWith(fontSize: 12, color: c.muted)),
                ]),
        ),
      ),
    );
  }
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
          if (context.mounted) (shellNav.currentState ?? Navigator.of(context)).pushReplacement(routeFor('/admin/jobs/$rid'));
        });
        return const Center(child: CircularProgressIndicator());
      },
    );
  }
}
