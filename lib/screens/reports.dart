import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import '../ui/doc.dart';
import '../ui/forms.dart';
import '../ui/doc_pdf.dart';
import '../ui/print_buttons.dart';
import '../ui/kit.dart';
import 'page.dart';
import 'router.dart';

/// /admin/reports: the last six months of each division's monthly report.
class ReportsPage extends StatelessWidget {
  const ReportsPage({super.key});
  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/reports',
    load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/reports') as Map),
    builder: (context, d, reload) {
      final sections = List<Map>.from(d['sections'] ?? const []);
      return [
        const PageTitle('Monthly reports', sub: 'Each division head submits a report with comments; the Group reviews it.'),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, s) in sections.indexed) ...[
              if (i > 0) const SizedBox(height: 24),
              World(
                division: '${s['slug']}',
                child: Builder(
                  builder: (context) {
                    final c = C.of(context);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '${s['name']}',
                          style: T.lg.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.48, height: 1.1, color: c.ink),
                        ),
                        const SizedBox(height: 12),
                        for (final (j, m) in List<Map>.from(s['months'] ?? const []).indexed) ...[
                          if (j > 0) const SizedBox(height: 12),
                          ZCard(
                            radius: 16,
                            padding: const EdgeInsets.all(16),
                            onTap: () async {
                              await openHref(context, '/admin/reports/${s['slug']}/${m['month']}');
                              await reload();
                            },
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text('${m['label']}', style: T.base.copyWith(color: c.ink)),
                                ),
                                StatusPill('${m['status']}', tone: '${m['tone']}'),
                              ],
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ];
    },
  );
}

/// /admin/reports/{division}/{month}: the report as a document, then the head's comments and the Group review.
class ReportPage extends StatelessWidget {
  const ReportPage({super.key, required this.division, required this.month});
  final String division, month;
  @override
  Widget build(BuildContext context) => World(
    division: division,
    child: DataPage(
      path: '/admin/reports/$division/$month',
      load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/reports/$division/$month') as Map),
      builder: (context, r, reload) {
        final c = C.of(context);
        final table = Map.from(r['table'] ?? const {});
        return [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: () => Navigator.of(context).maybePop(),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ZIcon('left', size: 14, color: c.link),
                      const SizedBox(width: 4),
                      Text('All reports', style: T.sm.copyWith(color: c.link)),
                    ],
                  ),
                ),
              ),
              Text('${r['title']}', style: T.title.copyWith(color: c.ink, height: 1.02)),
              const SizedBox(height: 2),
              Row(
                children: [
                  StatusPill('${r['statusLabel']}', tone: '${r['statusTone']}'),
                  const SizedBox(width: 8),
                  Expanded(child: Text('${r['note']}', style: T.base.copyWith(color: c.muted, height: 1.5))),
                ],
              ),
            ],
          ),
          DocSheet(
            sheet: Map.from(r['sheet'] ?? const {}),
            children: [
              DocTable(
                columns: List<String>.from(table['columns'] ?? const []),
                rows: [for (final row in List.from(table['rows'] ?? const [])) List<String>.from(row)],
              ),
              if ('${r['comment']}'.isNotEmpty) DocCard(label: 'Division comment', child: Text('${r['comment']}')),
              if ('${r['reviewComment']}'.isNotEmpty) DocCard(label: 'Review', child: Text('${r['reviewComment']}')),
            ],
          ),
          _ReportActions(r: r, reload: reload),
        ];
      },
    ),
  );
}

class _ReportActions extends StatefulWidget {
  const _ReportActions({required this.r, required this.reload});
  final Map r;
  final Future<void> Function() reload;
  @override
  State<_ReportActions> createState() => _ReportActionsState();
}

class _ReportActionsState extends State<_ReportActions> {
  late final _comment = TextEditingController(text: '${widget.r['comment'] ?? ''}');
  late final _review = TextEditingController(text: '${widget.r['reviewComment'] ?? ''}');
  bool _busy = false;

  @override
  void dispose() {
    _comment.dispose();
    _review.dispose();
    super.dispose();
  }

  Future<void> _send(String action, String done) async {
    setState(() => _busy = true);
    final ok = await act(
      context,
      () => ApiScope.read(context).post('/api/admin/reports', {
        'division': widget.r['division'],
        'month': widget.r['month'],
        'action': action,
        'comment': _comment.text,
        'reviewComment': _review.text,
      }),
      done: done,
    );
    if (mounted) setState(() => _busy = false);
    if (ok) await widget.reload();
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final r = widget.r, status = r['status'];
    final editable = r['canSubmit'] == true && (status == null || status == 'draft');
    TextStyle h2 = T.lg.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.48, height: 1.1, color: c.ink);
    Text muted(String t) => Text(t, style: T.base.copyWith(color: c.muted, height: 1.5));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ZCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Division head’s comments', style: h2),
              const SizedBox(height: 12),
              if (editable)
                Field(
                  label: 'What happened this month, and what is next?',
                  child: ZInput(controller: _comment, lines: 6),
                )
              else
                muted('${r['comment']}'.isEmpty ? 'No comments.' : '${r['comment']}'),
              if (editable) ...[
                const SizedBox(height: 12),
                ZButton(
                  'Save draft',
                  size: 'sm',
                  variant: BtnVariant.soft,
                  block: true,
                  onPressed: _busy ? null : () => _send('save', 'Draft saved.'),
                ),
                const SizedBox(height: 8),
                ZButton(
                  'Submit for review',
                  size: 'sm',
                  block: true,
                  loading: _busy,
                  onPressed: () async {
                    if (await confirmSheet(
                      context,
                      title: 'Submit this report?',
                      message: 'The numbers are frozen when you submit, and the Group is notified.',
                      confirmLabel: 'Submit',
                    )) {
                      await _send('submit', 'Report submitted.');
                    }
                  },
                ),
              ],
            ],
          ),
        ),
        if (status == 'submitted' || status == 'reviewed') ...[
          const SizedBox(height: 20),
          ZCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Group review', style: h2),
                const SizedBox(height: 12),
                if (r['canReview'] == true && status == 'submitted') ...[
                  Field(
                    label: 'Review comments',
                    child: ZInput(controller: _review, lines: 4),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ZButton(
                      'Mark as reviewed',
                      size: 'sm',
                      loading: _busy,
                      onPressed: () => _send('review', 'Report marked as reviewed.'),
                    ),
                  ),
                ] else
                  muted(
                    '${r['reviewComment']}'.isNotEmpty
                        ? '${r['reviewComment']}'
                        : (status == 'reviewed' ? 'Reviewed.' : 'Waiting for review.'),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        Align(
          alignment: Alignment.centerLeft,
          child: PrintButtons(
            fileName: '${Map.from(r['sheet'] ?? const {})['fileName'] ?? 'Report.pdf'}',
            build: () {
              final table = Map.from(r['table'] ?? const {});
              return buildDocPdf(Map.from(r['sheet'] ?? const {}), [
                DPTable(
                  List<String>.from(table['columns'] ?? const []),
                  [for (final row in List.from(table['rows'] ?? const [])) List<String>.from(row)],
                ),
                if ('${r['comment']}'.isNotEmpty) DPCard('Division comment', '${r['comment']}'),
                if ('${r['reviewComment']}'.isNotEmpty) DPCard('Review', '${r['reviewComment']}'),
              ]);
            },
          ),
        ),
      ],
    );
  }
}
