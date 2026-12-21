import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../ui/doc.dart';
import '../ui/forms.dart';
import '../ui/doc_pdf.dart';
import '../ui/print_buttons.dart';
import '../ui/kit.dart';
import 'page.dart';
import 'router.dart';

/// /admin/finance/invoices, as on the website (InvoicesView.jsx): Open, Overdue, Owed after handover, Paid, All, a search,
/// then the rows. ?view=debtors opens on Owed after handover (jobs closed with money still owed).
/// Data: GET /api/app/finance/invoices (loadInvoices, the same rows as the website page).
class InvoicesPage extends StatefulWidget {
  const InvoicesPage({super.key, this.start = 'open'});
  final String start;
  @override
  State<InvoicesPage> createState() => _InvoicesPageState();
}

class _InvoicesPageState extends State<InvoicesPage> {
  late String _tab = widget.start;
  String _q = '';

  static bool _open(Map r) => r['status'] == 'issued' || r['status'] == 'part_paid';

  bool _show(Map r) =>
      (_tab == 'all' || (_tab == 'open' ? _open(r) : (_tab == 'overdue'
                  ? r['overdue'] == true
                  : (_tab == 'debtors' ? r['debt'] == true : r['status'] == _tab)))) &&
      (_q.isEmpty || '${r['number']} ${r['ref']} ${r['customer']}'.toLowerCase().contains(_q.toLowerCase()));

  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/finance/invoices',
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/finance/invoices') as Map),
        builder: (context, d, _) {
          final all = List<Map>.from(d['rows'] ?? const []);
          return [
            const PageTitle('Invoices', sub: 'Everything you have billed, and what is still owed.'),
            Align(
              alignment: Alignment.centerLeft,
              child: Segmented(
                items: const [('open', 'Open'), ('overdue', 'Overdue'), ('debtors', 'Owed after handover'), ('paid', 'Paid'), ('all', 'All')],
                badges: {
                  'open': all.where(_open).length,
                  'overdue': all.where((r) => r['overdue'] == true).length,
                  'debtors': all.where((r) => r['debt'] == true).length,
                },
                current: _tab,
                onChanged: (v) => setState(() => _tab = v),
              ),
            ),
            ZSearchField(hint: 'Search invoice, order or customer…', onChanged: (v) => setState(() => _q = v.trim())),
            DataCards<Map>(
              rows: all.where(_show).toList(),
              empty: const EmptyState(icon: 'receipt', title: 'No invoices here'),
              onTap: (r) => openHref(context, '/admin/finance/invoices/${r['id']}'),
              columns: [
                (label: 'Invoice', cell: (r) => LinkText('${r['number']}', onTap: () => openHref(context, '/admin/finance/invoices/${r['id']}'))),
                (label: 'Order', cell: (r) => Text('${r['ref'] ?? ''}')),
                (label: 'Customer', cell: (r) => Text('${r['customer'] ?? ''}')),
                (label: 'Division', cell: (r) => Text('${r['divisionLabel'] ?? ''}')),
                (label: 'Total', cell: (r) => Text('${r['totalText']}')),
                (label: 'Owed', cell: (r) => Text('${r['owedText']}')),
                (
                  label: 'Due',
                  cell: (r) => Text((r['dueDate'] ?? '') == '' ? '–' : '${r['dueDate']}',
                      style: r['overdue'] == true ? TextStyle(color: toneColorsOf(context, 'danger').$2) : null),
                ),
                (label: 'Status', cell: (r) => StatusPill('${r['statusLabel']}', tone: '${r['tone']}')),
              ],
            ),
          ];
        },
      );
}

/// /admin/finance/invoices/ID: the invoice (or its receipt) as a document, then its payments and credit notes.
/// Data: GET /api/app/finance/invoices/ID (loadInvoice + documentData).
class InvoicePage extends StatefulWidget {
  const InvoicePage({super.key, required this.id, this.query = const {}});
  final String id;
  final Map<String, String> query;
  @override
  State<InvoicePage> createState() => _InvoicePageState();
}

class _InvoicePageState extends State<InvoicePage> {
  final _page = GlobalKey<DataPageState>();
  late Map<String, String> _q = Map.of(widget.query);

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/finance/invoices',
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/finance/invoices/${widget.id}', _q) as Map),
        builder: (context, d, _) {
          final c = C.of(context);
          if (d['notFound'] == true) return [const EmptyState(icon: 'receipt', title: 'Invoice not found')];
          Widget list(String title, List items, String none) => ZCard(
                padding: const EdgeInsets.all(20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(title, style: T.h.copyWith(color: c.ink)),
                  ),
                  if (items.isEmpty)
                    Text(none, style: T.sm.copyWith(color: c.muted))
                  else
                    for (var i = 0; i < items.length; i++)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                            border: i == items.length - 1 ? null : Border(bottom: BorderSide(color: c.line.withValues(alpha: .6)))),
                        child: Row(children: [
                          Expanded(child: Text('${items[i]['label']}', style: T.sm.copyWith(color: c.fg))),
                          const SizedBox(width: 12),
                          Text('${items[i]['amount']}', style: T.sm.copyWith(color: c.fg)),
                        ]),
                      ),
                ]),
              );
          return [
            Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
              GestureDetector(
                onTap: () => openHref(context, '/admin/orders/${d['orderId']}'),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  ZIcon('left', size: 14, color: c.fg),
                  const SizedBox(width: 4),
                  Flexible(child: Text('Back to order ${d['ref']}', style: T.sm.copyWith(color: c.fg))),
                ]),
              ),
              for (final s in List<Map>.from(d['switches'] ?? const []))
                ZButton('${s['label']}', size: 'sm', variant: BtnVariant.outline, icon: 'receipt', onPressed: () {
                  setState(() => _q = {for (final e in Map.from(s['query'] ?? const {}).entries) '${e.key}': '${e.value}'});
                  _page.currentState?.reload();
                }),
              PrintButtons(
                fileName: '${Map.from(Map.from(d['doc'] ?? const {})['sheet'] ?? const {})['fileName'] ?? 'Invoice.pdf'}',
                build: () {
                  final doc = Map.from(d['doc'] ?? const {});
                  return buildDocPdf(Map.from(doc['sheet'] ?? const {}), documentParts(doc));
                },
              ),
            ]),
            DocumentView(d: Map.from(d['doc'] ?? const {})),
            list('Payments', List.from(d['payments'] ?? const []), 'None yet.'),
            list('Credit notes', List.from(d['credits'] ?? const []), 'None.'),
          ];
        },
      );
}
