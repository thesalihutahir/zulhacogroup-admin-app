import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'page.dart';
import 'router.dart';

const _payMethods = [
  (value: 'transfer', label: 'Bank transfer'),
  (value: 'cash', label: 'Cash'),
  (value: 'paystack', label: 'Paystack'),
  (value: 'other', label: 'Other'),
];

num _num(String v) => num.tryParse(v.replaceAll(',', '')) ?? 0;

/// /admin/orders/[id], as on the website: progress, money, invoices, history, then status, delivery and payments.
/// Data: GET /api/app/orders/[id] (lib/order-page.js, the same loader as the website page).
class OrderDetailScreen extends StatelessWidget {
  const OrderDetailScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    return DataPage(
      path: '/admin/orders/$id',
      gap: 24,
      load: (_) async => Map<String, dynamic>.from(await api.get('/api/app/orders/$id') as Map),
      builder: (context, d, reload) {
        final c = C.of(context);
        final muted = T.base.copyWith(color: c.muted, height: 1.5); // plain <p>: body line-height 1.5
        final pays = List<Map>.from(d['payments'] ?? const []);
        final history = List<Map>.from(d['history'] ?? const []);
        final total = (d['total'] as num?) ?? 0, paid = (d['paid'] as num?) ?? 0;
        return [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () => Navigator.of(context).maybePop(),
                    child: Text(
                      '← Orders',
                      style: T.sm.copyWith(color: c.fg, decoration: TextDecoration.underline),
                    ),
                  ),
                  Text('${d['ref']}', style: T.title.copyWith(color: c.fg, height: 1.02)),
                  Text('${d['divisionLabel']} · ${d['name']} · ${d['phone']}', style: muted),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StatusPill('${d['statusLabel'] ?? humanize(d['status'])}', tone: '${d['statusTone'] ?? orderTone(d['status'])}'),
                  if (d['requestId'] != null)
                    ZButton(
                      'Open request',
                      size: 'sm',
                      variant: BtnVariant.outline,
                      onPressed: () => openHref(context, '/admin/requests/${d['requestId']}'),
                    ),
                  ZButton(
                    'Job label',
                    icon: 'qr',
                    size: 'sm',
                    variant: BtnVariant.outline,
                    onPressed: () => openHref(context, '/admin/orders/$id/label'),
                  ),
                ],
              ),
            ],
          ),
          SectionCard(
            title: 'Progress',
            gap: 16,
            children: [
              OrderProgress(
                steps: [for (final s in List<Map>.from(d['progress'] ?? const [])) (value: '${s['id']}', label: '${s['label']}')],
                status: '${d['status']}',
              ),
            ],
          ),
          SectionCard(
            title: 'Money',
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: 'Total ${naira(total)} · Paid ${naira(paid)} · '),
                    TextSpan(
                      text: 'Balance ${naira(total - paid)}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                style: T.base.copyWith(color: c.fg),
              ),
              if (pays.isNotEmpty) const SizedBox(height: 12),
              for (final p in pays)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text:
                              '${webDate((p['at'] as num?)?.toInt())} · ${naira(p['amount'] as num?)} · ${p['method']}${(p['reference'] ?? '') != '' ? ' · ${p['reference']}' : ''} ',
                        ),
                        TextSpan(
                          text: '(${p['recordedBy']})',
                          style: TextStyle(color: c.muted),
                        ),
                      ],
                    ),
                    style: T.sm.copyWith(color: c.fg),
                  ),
                ),
            ],
          ),
          if (d['invoicesShown'] == true) InvoicePanel(order: d, onDone: reload),
          SectionCard(
            title: 'History',
            children: [
              for (final h in history)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${webDate((h['at'] as num?)?.toInt())} · ${h['by']}',
                          style: TextStyle(color: c.muted),
                        ),
                        TextSpan(text: ' ${(h['to'] ?? '') != '' ? 'Moved to ${h['toLabel'] ?? h['to']}.' : ''} ${h['note'] ?? ''}'),
                      ],
                    ),
                    style: T.sm.copyWith(color: c.fg),
                  ),
                ),
            ],
          ),
          if (d['canEdit'] == true) OrderActions(d: d, onDone: reload),
        ];
      },
    );
  }
}

/// OrderProgress: numbered steps down the page; done ones ticked in primary, the current one dark with a ring.
class OrderProgress extends StatelessWidget {
  const OrderProgress({super.key, required this.steps, required this.status});
  final List<Opt> steps;
  final String status;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final held = status == 'on_hold' || status == 'cancelled';
    final cur = steps.indexWhere((s) => s.value == status);
    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          Builder(
            builder: (context) {
              final done = !held && cur > i, now = !held && cur == i, last = i == steps.length - 1;
              // Same box model as the website's <li class="pb-5">: the line sits in the step's own height.
              return Padding(
                padding: EdgeInsets.only(bottom: last ? 0 : 20),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Column(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: done ? c.primary : (now ? c.fg : c.panel),
                              shape: BoxShape.circle,
                              boxShadow: now ? [BoxShadow(color: c.primary.withValues(alpha: .25), spreadRadius: 4)] : null,
                            ),
                            alignment: Alignment.center,
                            child: done
                                ? ZIcon('check', size: 16, color: c.onPrimary)
                                : Text('${i + 1}', style: T.xs.copyWith(color: now ? c.page : c.muted)),
                          ),
                          if (!last)
                            Expanded(
                              child: Container(
                                width: 2,
                                margin: const EdgeInsets.symmetric(vertical: 4),
                                decoration: BoxDecoration(color: done ? c.primary : c.line, borderRadius: BorderRadius.circular(999)),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(steps[i].label, style: T.sm.copyWith(color: now ? c.fg : c.muted)),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// Invoices on an order (InvoicePanel): each with its status, Record payment, Credit note and Void; New invoice.
class InvoicePanel extends StatelessWidget {
  const InvoicePanel({super.key, required this.order, required this.onDone});
  final Map<String, dynamic> order;
  final Future<void> Function() onDone;

  static const _kinds = [
    (value: 'deposit', label: 'Deposit (a percentage of the order)'),
    (value: 'balance', label: 'Balance (what is left to invoice)'),
    (value: 'full', label: 'Full amount from the quote'),
    (value: 'custom', label: 'Custom lines'),
  ];

  Future<void> _run(BuildContext context, String path, Map<String, dynamic> body, String done, [BuildContext? close]) async {
    final api = ApiScope.read(context);
    if (await act(context, () => api.post(path, body), done: done)) {
      if (close != null && close.mounted) Navigator.of(close).pop();
      await onDone();
    }
  }

  void _pay(BuildContext context, Map i) {
    final amount = TextEditingController(text: '${i['open']}'), reference = TextEditingController();
    var method = 'transfer';
    showZDrawer<void>(
      context,
      title: 'Payment on ${i['number']}',
      body: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Field(
              label: 'Amount (₦)',
              child: ZInput(controller: amount, keyboard: const TextInputType.numberWithOptions(decimal: true)),
            ),
            const SizedBox(height: 16),
            Field(
              label: 'Method',
              child: ZSelect(value: method, title: 'Method', options: _payMethods, onChanged: (v) => set(() => method = v)),
            ),
            const SizedBox(height: 16),
            Field(
              label: 'Reference (optional)',
              child: ZInput(controller: reference),
            ),
          ],
        ),
      ),
      footer: (ctx) => [
        ZButton('Cancel', size: 'sm', variant: BtnVariant.outline, onPressed: () => Navigator.of(ctx).pop()),
        ZButton(
          'Record payment',
          size: 'sm',
          onPressed: () {
            if (_num(amount.text) <= 0) return;
            _run(
              context,
              '/api/admin/orders/${order['id']}',
              {'action': 'payment', 'invoiceId': i['id'], 'amount': _num(amount.text), 'method': method, 'reference': reference.text},
              'Payment recorded.',
              ctx,
            );
          },
        ),
      ],
    );
  }

  void _credit(BuildContext context, Map i) {
    final net = TextEditingController(), reason = TextEditingController();
    showZDrawer<void>(
      context,
      title: 'Credit note for ${i['number']}',
      body: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'A credit note reduces what the customer owes, for example after a correction or a discount.',
            style: T.sm.copyWith(color: C.of(ctx).muted),
          ),
          const SizedBox(height: 16),
          Field(
            label: 'Amount before VAT (₦)',
            child: ZInput(controller: net, keyboard: const TextInputType.numberWithOptions(decimal: true)),
          ),
          const SizedBox(height: 16),
          Field(
            label: 'Reason',
            required: true,
            child: ZInput(controller: reason, lines: 2),
          ),
        ],
      ),
      footer: (ctx) => [
        ZButton('Cancel', size: 'sm', variant: BtnVariant.outline, onPressed: () => Navigator.of(ctx).pop()),
        ZButton(
          'Issue credit note',
          size: 'sm',
          onPressed: () {
            if (_num(net.text) <= 0 || reason.text.trim().length < 3) return toast(ctx, 'Enter an amount and a reason.', error: true);
            _run(
              context,
              '/api/admin/invoices',
              {'action': 'credit', 'id': i['id'], 'net': _num(net.text), 'reason': reason.text},
              'Credit note issued.',
              ctx,
            );
          },
        ),
      ],
    );
  }

  void _create(BuildContext context) {
    final defaults = Map<String, dynamic>.from(order['defaults'] ?? const {});
    final dep = defaults['depositPercent'];
    var kind = dep != null ? 'deposit' : 'full', due = '';
    final percent = TextEditingController(text: dep == null ? '' : '$dep'), notes = TextEditingController();
    final items = <(TextEditingController, TextEditingController, TextEditingController)>[
      (TextEditingController(), TextEditingController(text: '1'), TextEditingController()),
    ];
    showZDrawer<void>(
      context,
      title: 'New invoice',
      body: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final c = C.of(ctx);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Order ${order['ref']} · total ${naira(order['total'] as num?)}${defaults['vatRate'] != null && defaults['vatRate'] != 0 ? ' · VAT ${defaults['vatRate']}% is added' : ''}',
                style: T.sm.copyWith(color: c.muted),
              ),
              const SizedBox(height: 16),
              Field(
                label: 'What to invoice',
                child: ZSelect(value: kind, title: 'Invoice type', options: _kinds, onChanged: (v) => set(() => kind = v)),
              ),
              if (kind == 'deposit') ...[
                const SizedBox(height: 16),
                Field(
                  label: 'Deposit percentage',
                  child: ZInput(controller: percent, keyboard: const TextInputType.numberWithOptions(decimal: true)),
                ),
              ],
              if (kind == 'custom') ...[
                const SizedBox(height: 16),
                for (var n = 0; n < items.length; n++) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: c.panel.withValues(alpha: .5), borderRadius: BorderRadius.circular(16)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ZInput(controller: items[n].$1, hint: 'Description'),
                        const SizedBox(height: 8),
                        ZInput(controller: items[n].$2, keyboard: const TextInputType.numberWithOptions(decimal: true)),
                        const SizedBox(height: 8),
                        ZInput(controller: items[n].$3, hint: 'Unit ₦', keyboard: const TextInputType.numberWithOptions(decimal: true)),
                        const SizedBox(height: 8),
                        Semantics(
                          label: 'Remove',
                          child: ZButton(
                            '',
                            icon: 'trash',
                            size: 'sm',
                            block: true,
                            variant: BtnVariant.ghost,
                            onPressed: items.length == 1 ? null : () => set(() => items.removeAt(n)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Align(
                  alignment: Alignment.centerLeft,
                  child: ZButton(
                    'Add a line',
                    icon: 'plus',
                    size: 'sm',
                    variant: BtnVariant.soft,
                    onPressed: () =>
                        set(() => items.add((TextEditingController(), TextEditingController(text: '1'), TextEditingController()))),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Field(
                label: 'Due date',
                hint: 'Defaults to 14 days.',
                child: ZDatePicker(value: due, title: 'Due date', onChanged: (v) => set(() => due = v)),
              ),
              const SizedBox(height: 16),
              Field(
                label: 'Notes (shown on the invoice)',
                child: ZInput(controller: notes, lines: 2),
              ),
            ],
          );
        },
      ),
      footer: (ctx) => [
        ZButton('Cancel', size: 'sm', variant: BtnVariant.outline, onPressed: () => Navigator.of(ctx).pop()),
        ZButton(
          'Issue invoice',
          size: 'sm',
          onPressed: () async {
            if (!await confirmSheet(
              ctx,
              title: 'Issue this invoice?',
              message: 'It is posted to the books and emailed to the customer straight away.',
              confirmLabel: 'Issue invoice',
            )) {
              return;
            }
            if (!ctx.mounted) return;
            _run(
              context,
              '/api/admin/invoices',
              {
                'action': 'create',
                'orderId': order['id'],
                'kind': kind,
                'dueDate': due.isEmpty ? null : due,
                'notes': notes.text,
                if (kind == 'deposit' && _num(percent.text) > 0) 'percent': _num(percent.text),
                if (kind == 'custom')
                  'items': [
                    for (final it in items.where((it) => it.$1.text.isNotEmpty))
                      {'description': it.$1.text, 'qty': _num(it.$2.text), 'unitPrice': _num(it.$3.text)},
                  ],
              },
              'Invoice issued and sent.',
              ctx,
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final invoices = List<Map>.from(order['invoices'] ?? const []);
    final canPay = order['canPay'] == true, canCreate = order['canCreateInvoice'] == true, canVoid = order['canVoid'] == true;
    return ZCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Invoices',
                  style: T.lg.copyWith(fontWeight: FontWeight.w600, color: c.fg),
                ),
              ),
              if (canCreate) ZButton('New invoice', icon: 'plus', size: 'sm', onPressed: () => _create(context)),
            ],
          ),
          const SizedBox(height: 16),
          if (invoices.isEmpty)
            const EmptyState(
              icon: 'receipt',
              title: 'No invoices yet',
              body: 'Invoice a deposit or the full amount once the order is confirmed.',
            ),
          for (final i in invoices) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: c.panel.withValues(alpha: .5), borderRadius: BorderRadius.circular(16)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: LinkText('${i['number']}', onTap: () => openHref(context, '/admin/finance/invoices/${i['id']}'))),
                      StatusPill('${i['statusLabel']}', tone: '${i['tone']}'),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${i['kind']} · ${naira(i['total'] as num?)}${((i['paid'] as num?) ?? 0) > 0 ? ' · paid ${naira(i['paid'] as num?)}' : ''}${((i['credited'] as num?) ?? 0) > 0 ? ' · credited ${naira(i['credited'] as num?)}' : ''}${(i['dueDate'] ?? '') != '' ? ' · due ${i['dueDate']}' : ''}',
                    style: T.sm.copyWith(color: c.muted),
                  ),
                  if (['issued', 'part_paid'].contains(i['status']) && (canPay || canCreate) ||
                      (canVoid && i['status'] == 'issued' && ((i['paid'] as num?) ?? 0) == 0)) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (canPay && ['issued', 'part_paid'].contains(i['status']))
                          ZButton('Record payment', size: 'sm', variant: BtnVariant.soft, onPressed: () => _pay(context, i)),
                        if (canCreate && ['issued', 'part_paid'].contains(i['status']))
                          ZButton('Credit note', size: 'sm', variant: BtnVariant.outline, onPressed: () => _credit(context, i)),
                        if (canVoid && i['status'] == 'issued' && ((i['paid'] as num?) ?? 0) == 0)
                          ZButton(
                            'Void',
                            size: 'sm',
                            variant: BtnVariant.ghost,
                            onPressed: () async {
                              if (await confirmSheet(
                                    context,
                                    title: 'Void ${i['number']}?',
                                    message: 'This reverses the invoice in the books. It cannot be undone.',
                                    confirmLabel: 'Void invoice',
                                    danger: true,
                                  ) &&
                                  context.mounted) {
                                _run(context, '/api/admin/invoices', {'action': 'void', 'id': i['id']}, 'Invoice voided.');
                              }
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

/// OrderActions: update status (with a note and email), delivery and timing, record a payment.
class OrderActions extends StatefulWidget {
  const OrderActions({super.key, required this.d, required this.onDone});
  final Map<String, dynamic> d;
  final Future<void> Function() onDone;
  @override
  State<OrderActions> createState() => _OrderActionsState();
}

class _OrderActionsState extends State<OrderActions> {
  late String _s = '${widget.d['status']}',
      _due = '${widget.d['dueDate'] ?? ''}',
      _method = '${widget.d['delivery']?['method'] ?? 'delivery'}';
  late final _address = TextEditingController(text: '${widget.d['delivery']?['address'] ?? ''}');
  final _note = TextEditingController(), _amount = TextEditingController(), _ref = TextEditingController();
  String _payMethod = 'transfer';
  bool _notify = true, _busy = false;

  Future<bool> _call(Map<String, dynamic> body, String done) async {
    setState(() => _busy = true);
    final api = ApiScope.read(context);
    final ok = await act(context, () => api.post('/api/admin/orders/${widget.d['id']}', body), done: done);
    if (mounted) setState(() => _busy = false);
    if (ok) await widget.onDone();
    return ok;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: 'Update status',
          big: true,
          gap: 16,
          children: [
            Field(
              label: 'Status',
              child: ZSelect(
                value: _s,
                title: 'Order status',
                options: optsFrom(widget.d['statusOptions']),
                onChanged: (v) => setState(() => _s = v),
              ),
            ),
            const SizedBox(height: 16),
            Field(
              label: 'Note shown to the customer',
              child: ZInput(controller: _note),
            ),
            const SizedBox(height: 16),
            ZSwitch(value: _notify, label: 'Email the customer about this change', onChanged: (v) => setState(() => _notify = v)),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: ZButton(
                'Update status',
                size: 'sm',
                onPressed: _busy
                    ? null
                    : () => _call({'action': 'status', 'status': _s, 'note': _note.text, 'notify': _notify}, 'Status updated.'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        SectionCard(
          title: 'Delivery and timing',
          big: true,
          gap: 16,
          children: [
            Field(
              label: 'Due date',
              child: ZDatePicker(value: _due, title: 'Due date', onChanged: (v) => setState(() => _due = v)),
            ),
            const SizedBox(height: 16),
            Field(
              label: 'Method',
              child: ZSelect(
                value: _method,
                title: 'Method',
                options: const [(value: 'delivery', label: 'Delivery'), (value: 'collection', label: 'Collection from Kaduna')],
                onChanged: (v) => setState(() => _method = v),
              ),
            ),
            const SizedBox(height: 16),
            Field(
              label: 'Delivery address or city',
              child: ZInput(controller: _address),
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: ZButton(
                'Save',
                size: 'sm',
                variant: BtnVariant.soft,
                onPressed: _busy
                    ? null
                    : () => _call({'action': 'details', 'dueDate': _due, 'method': _method, 'address': _address.text}, 'Saved.'),
              ),
            ),
          ],
        ),
        if (widget.d['canPay'] == true) ...[
          const SizedBox(height: 20),
          SectionCard(
            title: 'Record a payment',
            big: true,
            gap: 16,
            children: [
              Field(
                label: 'Amount (₦)',
                child: ZInput(
                  controller: _amount,
                  keyboard: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(height: 12),
              Field(
                label: 'Method',
                child: ZSelect(
                  value: _payMethod,
                  title: 'Payment method',
                  options: _payMethods,
                  onChanged: (v) => setState(() => _payMethod = v),
                ),
              ),
              const SizedBox(height: 16),
              Field(
                label: 'Reference (optional)',
                child: ZInput(controller: _ref),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: ZButton(
                  'Record payment',
                  size: 'sm',
                  onPressed: _busy || _num(_amount.text) <= 0
                      ? null
                      : () async {
                          if (await _call({
                            'action': 'payment',
                            'amount': _num(_amount.text),
                            'method': _payMethod,
                            'reference': _ref.text,
                          }, 'Payment recorded.')) {
                            setState(() {
                              _amount.clear();
                              _ref.clear();
                            });
                          }
                        },
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
