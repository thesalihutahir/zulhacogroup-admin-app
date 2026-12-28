import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../ui/doc.dart';
import '../ui/kit.dart';
import '../ui/paper_buttons.dart';
import 'page.dart';
import 'router.dart' show openHref;
import 'take_payment.dart' show MoneyLines;

// ───────────────────────────── /admin/orders/{id}/label ─────────────────────────────

/// The job's label, one for each package, for the 80 mm roll printer (LabelDesk.jsx). Data: GET /api/app/orders/{id}/label.
class JobLabelPage extends StatefulWidget {
  const JobLabelPage({super.key, required this.id});
  final String id;
  @override
  State<JobLabelPage> createState() => _JobLabelPageState();
}

class _JobLabelPageState extends State<JobLabelPage> {
  int _n = 1;
  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/orders/${widget.id}/label',
    load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/orders/${widget.id}/label') as Map),
    builder: (context, l, reload) {
      final c = C.of(context);
      return [
        PageHeader(title: 'Job label', sub: '${l['ref'] ?? ''}, for the 80 mm roll printer'),
        ZCard(child: MoneyLines([for (final x in List<List>.from(l['lines'] ?? const [])) ('${x[0]}', '${x[1]}', false)])),
        ZCard(
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Packages', style: T.base.copyWith(fontWeight: FontWeight.w600, color: c.fg)),
                Text('One label for each', style: T.sm.copyWith(fontSize: 13, color: c.muted)),
              ]),
            ),
            RoundButton('minus', label: 'One package less', onTap: _n < 2 ? null : () => setState(() => _n--)),
            SizedBox(
              width: 40,
              child: Text('$_n', textAlign: TextAlign.center, style: T.section.copyWith(color: c.fg, fontFeatures: T.tabular)),
            ),
            RoundButton('plus', label: 'One package more', onTap: _n > 49 ? null : () => setState(() => _n++)),
          ]),
        ),
        PaperButtons(href: '/api/papers/label/${widget.id}?n=$_n', printLabel: _n > 1 ? 'Print $_n labels' : 'Print label'),
      ];
    },
  );
}

// ───────────────────────────── /admin/pay/{id} ─────────────────────────────

/// One payslip as a document, with Download, Print and Share. Data: GET /api/app/pay/{id} (loadPayslip).
class PayslipPage extends StatelessWidget {
  const PayslipPage({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/pay/$id',
    load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/pay/$id') as Map),
    builder: (context, d, reload) {
      final doc = Map.from(d['doc'] ?? const {});
      final deductions = [
        for (final r in List<List>.from(d['deductions'] ?? const [])) [for (final x in r) '$x'],
      ];
      final net = ('Net pay', '${d['netPay'] ?? ''}', true);
      return [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            RoundButton('left',
                label: 'Back',
                filled: true,
                onTap: () => Navigator.of(context).canPop() ? Navigator.of(context).pop() : openHref(context, '${d['back']}')),
            PaperButtons(href: '/api/papers/payslip/${Uri.encodeComponent(id)}'),
          ],
        ),
        DocumentView(
          d: doc,
          children: [
            DocTable(columns: const ['Deductions', 'Amount'], rows: deductions),
            DocTotals(totals: [net]),
          ],
        ),
      ];
    },
  );
}
