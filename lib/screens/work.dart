import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import '../ui/kit.dart';
import 'page.dart';
import 'router.dart';

/// Two inputs side by side (`grid grid-cols-2 gap-3`).
class Grid2 extends StatelessWidget {
  const Grid2({super.key, required this.children, this.gap = 12});
  final List<Widget> children;
  final double gap;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < children.length; i += 2) ...[
          if (i > 0) SizedBox(height: gap),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: children[i]),
            SizedBox(width: gap),
            Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox.shrink()),
          ]),
        ],
      ]);
}

/// The warning box (`rounded-row bg-warning-bg px-3 py-2 text-sm text-warning-fg`).
class WarningBox extends StatelessWidget {
  const WarningBox(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = toneColorsOf(context, 'warning');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
      child: Text(text, style: T.sm.copyWith(color: fg)),
    );
  }
}

// ───────────────────────────── Approvals ─────────────────────────────

/// /admin/approvals: quotes waiting for this person's approval, oldest first.
class ApprovalsPage extends StatefulWidget {
  const ApprovalsPage({super.key});
  @override
  State<ApprovalsPage> createState() => _ApprovalsPageState();
}

class _ApprovalsPageState extends State<ApprovalsPage> {
  final _page = GlobalKey<DataPageState>();
  String? _busy;

  Future<void> _approve(Map q) async {
    setState(() => _busy = '${q['id']}');
    final ok = await act(context, () => ApiScope.read(context).post('/api/admin/quotes', {'action': 'approve_send', 'quoteId': q['id']}),
        done: q['completes'] == true ? 'Quote approved and sent.' : 'Approval recorded.');
    if (mounted) setState(() => _busy = null);
    if (ok) _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/approvals',
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/approvals') as Map),
        builder: (context, d, _) {
          final c = C.of(context);
          final rows = List<Map>.from(d['items'] ?? const []);
          return [
            const PageTitle('Approvals', sub: 'Quotes waiting for your approval, oldest first.'),
            if (rows.isEmpty)
              ZCard(child: Text('Nothing is waiting for your approval.', style: T.base.copyWith(color: c.muted, height: 1.5)))
            else
              Column(children: [
                for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SizedBox(height: 8), _quote(context, rows[i])],
              ]),
          ];
        },
      );

  Widget _quote(BuildContext context, Map q) {
    final c = C.of(context);
    final items = List<Map>.from(q['items'] ?? const []);
    final ref = '${q['ref']}';
    return ZCard(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.start, spacing: 12, runSpacing: 12, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text.rich(TextSpan(children: [
              TextSpan(
                text: ref,
                style: T.base.copyWith(
                    fontWeight: FontWeight.w600, color: c.fg, decoration: q['canOpen'] == true ? TextDecoration.underline : null),
              ),
              TextSpan(text: '  ${q['divisionLabel'] ?? ''}', style: T.sm.copyWith(color: c.muted)),
            ])),
            Text('${q['line'] ?? ''}', style: T.sm.copyWith(color: c.muted)),
          ]).tapped(q['canOpen'] == true ? () => openHref(context, '/admin/jobs/${q['requestId']}') : null),
          Text('${q['total'] ?? ''}', style: T.lg.copyWith(fontWeight: FontWeight.w600, color: c.fg, fontFeatures: T.tabular)),
        ]),
        const SizedBox(height: 12),
        for (var i = 0; i < items.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: c.fg.withValues(alpha: .1)))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Text.rich(TextSpan(style: T.sm.copyWith(color: c.fg), children: [
                  TextSpan(text: '${items[i]['description']} '),
                  TextSpan(text: '× ${items[i]['qty']}', style: TextStyle(color: c.muted)),
                ])),
              ),
              const SizedBox(width: 12),
              Text('${items[i]['amount']}', style: T.sm.copyWith(color: c.fg, fontFeatures: T.tabular)),
            ]),
          ),
        if ('${q['notes'] ?? ''}'.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('${q['notes']}', style: T.sm.copyWith(color: c.muted)),
        ],
        if (q['override'] != null) ...[const SizedBox(height: 8), WarningBox('${q['override']}')],
        const SizedBox(height: 12),
        if (q['ok'] == true)
          Align(
            alignment: Alignment.centerLeft,
            child: ZButton(q['completes'] == true ? 'Approve and send' : 'Approve',
                size: 'sm', icon: 'check', loading: _busy == '${q['id']}', onPressed: _busy != null ? null : () => _approve(q)),
          )
        else
          Text('${q['reason'] ?? ''}', style: T.sm.copyWith(color: c.muted)),
      ]),
    );
  }
}

extension on Widget {
  Widget tapped(VoidCallback? onTap) => onTap == null ? this : GestureDetector(onTap: onTap, child: this);
}
