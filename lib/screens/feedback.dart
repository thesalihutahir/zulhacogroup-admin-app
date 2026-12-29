import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'page.dart';
import 'router.dart';

/// /admin/customers/feedback (FeedbackList.jsx): what customers said after their job. Buttons only for who may put it
/// on the website. Data: GET /api/app/customers/feedback.
class FeedbackPage extends StatefulWidget {
  const FeedbackPage({super.key});
  @override
  State<FeedbackPage> createState() => _FeedbackPageState();
}

class _FeedbackPageState extends State<FeedbackPage> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/customers/feedback',
        gap: 12,
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/customers/feedback') as Map),
        builder: (context, d, reload) {
          final c = C.of(context), items = List<Map>.from(d['items'] ?? const []);

          Future<void> send(Map t, String action, String done) async {
            setState(() => _busy = true);
            final api = ApiScope.read(context);
            final ok = await act(context, () => api.post('/api/admin/marketing/testimonials', {'id': t['id'], 'action': action}), done: done);
            if (mounted) setState(() => _busy = false);
            if (ok) await reload();
          }

          Widget button(Map t, String label, String action, String done, [BtnVariant look = BtnVariant.primary]) =>
              ZButton(label, size: 'sm', variant: look, onPressed: _busy ? null : () => send(t, action, done));

          Widget card(Map t) {
            final waiting = t['status'] == 'pending', shown = t['status'] == 'approved', small = T.sm.copyWith(color: c.muted);
            return ZCard(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Semantics(
                    label: '${t['rating']} out of 5',
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      for (var n = 1; n <= 5; n++)
                        Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: ZIcon('star', size: 18, color: n <= ((t['rating'] as num?) ?? 0) ? c.link : c.line),
                        ),
                    ]),
                  ),
                  const Spacer(),
                  StatusPill('${t['statusLabel']}', tone: '${t['tone']}'),
                ]),
                const SizedBox(height: 12),
                Text('${t['text']}', style: T.base.copyWith(color: c.fg)),
                const SizedBox(height: 12),
                Text('${t['about']}', style: small),
                if (t['job'] != null)
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: c.link, minimumSize: const Size(44, 44), padding: EdgeInsets.zero),
                    onPressed: () => openHref(context, '/admin/jobs/${t['job']}'),
                    child: Text('${t['ref']}', style: small.copyWith(fontWeight: FontWeight.w600, color: c.link, decoration: TextDecoration.underline, decorationColor: c.link)),
                  ),
                if (d['canEdit'] == true) ...[
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    if (!shown)
                      button(t, 'Show on website', 'approve', 'It now shows on the website.', waiting ? BtnVariant.primary : BtnVariant.soft),
                    if (waiting) button(t, 'Keep private', 'reject', 'Kept private.', BtnVariant.outline),
                    if (shown) button(t, 'Take off website', 'reject', 'Taken off the website.', BtnVariant.soft),
                    if (!waiting)
                      ZButton('Delete', size: 'sm', variant: BtnVariant.ghost, onPressed: _busy
                          ? null
                          : () async {
                              if (await confirmSheet(context,
                                  title: 'Delete this feedback?', message: 'This cannot be undone.', confirmLabel: 'Delete', danger: true)) {
                                await send(t, 'delete', 'Deleted.');
                              }
                            }),
                  ]),
                ],
              ]),
            );
          }

          final waiting = [for (final t in items) if (t['status'] == 'pending') t];
          final rest = [for (final t in items) if (t['status'] != 'pending') t];
          return [
            PageHeader(title: 'Feedback', sub: '${d['sub'] ?? ''}'),
            if (items.isEmpty) const EmptyState(icon: 'star', title: 'No feedback yet', body: 'Customers can rate a job once it is finished.'),
            if (waiting.isNotEmpty) ...[const Head('Waiting', top: 0), for (final t in waiting) card(t)],
            if (rest.isNotEmpty) ...[Head('Checked', top: waiting.isEmpty ? 0 : 12), for (final t in rest) card(t)],
          ];
        },
      );
}
