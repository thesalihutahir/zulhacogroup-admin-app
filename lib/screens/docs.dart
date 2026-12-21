import 'package:barcode/barcode.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../ui/doc.dart';
import '../ui/doc_pdf.dart';
import '../ui/kit.dart';
import '../ui/print_buttons.dart';
import 'page.dart';
import 'router.dart' show openHref;

// ───────────────────────────── /admin/orders/{id}/label ─────────────────────────────

/// A small label to stick on finished work; staff scan it to open the job. Data: GET /api/app/orders/{id}/label.
/// Print makes a 100 × 150 mm page.
class JobLabelPage extends StatelessWidget {
  const JobLabelPage({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/orders/$id/label',
    gap: 16,
    load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/orders/$id/label') as Map),
    builder: (context, l, reload) {
      final c = C.of(context);
      final k = DocColors.of('${l['world'] ?? 'group'}');
      final base = TextStyle(fontFamily: 'Inter', fontSize: 14, height: 1.5, color: k.deep, fontFeatures: T.tabular);
      return [
        Row(
          children: [
            Expanded(child: Text('Print on a 100 × 150 mm label, or on A4 and cut it out.', style: T.sm.copyWith(color: c.muted))),
            const SizedBox(width: 12),
            PrintButtons(
              label: 'Print label',
              download: false,
              fileName: 'Job-label_${l['ref']}.pdf',
              build: () => buildLabelPdf(l),
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 380),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: k.deep, width: 2),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(color: const Color(0xFF0C1D32).withValues(alpha: .08), offset: const Offset(0, 1), blurRadius: 2),
                BoxShadow(color: const Color(0xFF0C1D32).withValues(alpha: .08), offset: const Offset(0, 8), blurRadius: 24),
              ],
            ),
            child: DefaultTextStyle(
              style: base,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      SvgPicture.asset('assets/brand/logo-${l['world'] ?? 'group'}.svg', height: 28),
                      const SizedBox(width: 8),
                      Text('${l['name'] ?? ''}', style: base.copyWith(fontWeight: FontWeight.w600)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '${l['ref'] ?? ''}',
                    style: base.copyWith(fontSize: 30, height: 1.1, fontWeight: FontWeight.w700, letterSpacing: -0.6),
                  ),
                  const SizedBox(height: 14),
                  // `dl` grid: auto-width terms, 4px rows, 14px between the columns.
                  Table(
                    columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth()},
                    children: [
                      for (final (i, x) in List<List>.from(l['lines'] ?? const []).indexed)
                        TableRow(
                          children: [
                            Padding(
                              padding: EdgeInsets.only(right: 14, top: i > 0 ? 4 : 0),
                              child: Text('${x[0]}', style: TextStyle(color: k.muted)),
                            ),
                            Padding(
                              padding: EdgeInsets.only(top: i > 0 ? 4 : 0),
                              child: Text('${x[1]}', style: const TextStyle(fontWeight: FontWeight.w500)),
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Center(
                    child: SvgPicture.string(
                      Barcode.qrCode().toSvg('${l['url']}', width: 150, height: 150, drawText: false, color: 0x0C1D32),
                      width: 150,
                      height: 150,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('Scan to open this job', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: k.muted)),
                ],
              ),
            ),
          ),
        ),
      ];
    },
  );
}

// ───────────────────────────── /admin/pay/{id} ─────────────────────────────

/// One payslip as a document, with Print and Download PDF. Data: GET /api/app/pay/{id} (loadPayslip).
class PayslipPage extends StatelessWidget {
  const PayslipPage({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/pay/$id',
    load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/pay/$id') as Map),
    builder: (context, d, reload) {
      final c = C.of(context);
      final doc = Map.from(d['doc'] ?? const {});
      final sheet = Map.from(doc['sheet'] ?? const {});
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
            InkWell(
              onTap: () => Navigator.of(context).canPop() ? Navigator.of(context).pop() : openHref(context, '${d['back']}'),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ZIcon('left', size: 14, color: c.fg),
                  const SizedBox(width: 4),
                  Text('Back', style: T.sm.copyWith(color: c.fg)),
                ],
              ),
            ),
            PrintButtons(
              fileName: '${sheet['fileName'] ?? 'Payslip.pdf'}',
              build: () => buildDocPdf(sheet, [
                ...documentParts(doc),
                DPTable(const ['Deductions', 'Amount'], deductions),
                DPTotals([net]),
              ]),
            ),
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
