import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../main.dart';
import '../ui/kit.dart';
import 'page.dart';

/// Where a scanned code may take staff: only pages on our own website (the website's Scanner `target`).
String? scanTarget(String text) {
  final site = Uri.parse(siteUrl);
  final u = Uri.tryParse(text.trim());
  if (u == null) return null;
  final abs = u.hasScheme ? u : site.resolveUri(u);
  // The website's own address, the admin's and each division's (admin., prints.zulhacogroup.com), and the address it had before (codes printed then must keep working).
  const ours = {'zulhacogroup.com', 'www.zulhacogroup.com', 'zulhacogroup.vercel.app'};
  final own = RegExp(r'^(admin|prints|multimedia|apparel|aid)\.zulhacogroup\.com$').hasMatch(abs.host);
  if (!(abs.host == site.host || ours.contains(abs.host) || own) || !(abs.scheme == 'https' || abs.scheme == 'http')) return null;
  var path = abs.path;
  // On its own address the admin leaves /admin out: admin.zulhacogroup.com/orders/ab12 is /admin/orders/ab12 here.
  if (abs.host == 'admin.zulhacogroup.com' && !RegExp(r'^/(v|admin|invoice|quote|account)/').hasMatch(path)) path = '/admin$path';
  if (!RegExp(r'^/(v|admin|invoice|quote|account)/').hasMatch(path)) return null;
  return abs.hasQuery ? '$path?${abs.query}' : path;
}

/// /v/{kind}/{key}/{sig}: a scanned check code (receipt, credit note, payslip, collection code), as the website's
/// check page shows it. Data: GET /api/app/verify. Staff who may hand over a Ready job can Hand over and close.
class VerifyScreen extends StatelessWidget {
  const VerifyScreen({super.key, required this.kind, required this.keyRef, required this.sig});
  final String kind, keyRef, sig;
  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    return DataPage(
      path: '/v',
      gap: 16,
      load: (_) async => Map<String, dynamic>.from(await api.get('/api/app/verify', {'kind': kind, 'key': keyRef, 'sig': sig}) as Map),
      builder: (context, d, reload) {
        final c = C.of(context);
        final ok = d['ok'] == true;
        final (bg, fg) = toneColorsOf(context, ok ? 'success' : 'danger');
        final rows = [for (final r in (d['rows'] as List? ?? const [])) ('${(r as List)[0]}', '${r[1] ?? ''}')];
        final col = d['collect'] as Map?;
        return [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                ZIcon(ok ? 'check' : 'alert', size: 20, color: fg),
                const SizedBox(width: 8),
                Expanded(child: Text('${d['title']}', style: T.lg.copyWith(fontWeight: FontWeight.w600, color: fg))),
              ]),
              if ('${d['sub'] ?? ''}'.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text('${d['sub']}', style: T.sm.copyWith(color: fg)),
              ],
            ]),
          ),
          if (rows.isNotEmpty)
            ZCard(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(children: [
                for (var i = 0; i < rows.length; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: c.line))),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(rows[i].$1, style: T.sm.copyWith(color: c.muted)),
                      const SizedBox(width: 16),
                      Expanded(
                          child: Text(rows[i].$2,
                              textAlign: TextAlign.right, style: T.sm.copyWith(fontWeight: FontWeight.w500, color: c.fg))),
                    ]),
                  ),
              ]),
            ),
          if (col != null)
            if (col['state'] == 'done')
              Text('This job is already marked as collected.', style: T.sm.copyWith(color: c.muted))
            else if (col['state'] == 'not_ready')
              Text('This job is not marked Ready yet, so it cannot be handed over from here.', style: T.sm.copyWith(color: c.muted))
            else
              _Collect(id: '${col['id']}', code: sig, owed: col['owed'] as String?),
          if (d['paper'] == true)
            Text('If anything here differs from the paper you hold, the paper has been changed. Call us on the numbers on our Contact page.',
                style: T.sm.copyWith(color: c.muted)),
        ];
      },
    );
  }
}

class _Collect extends StatefulWidget {
  const _Collect({required this.id, required this.code, this.owed});
  final String id, code;
  final String? owed;
  @override
  State<_Collect> createState() => _CollectState();
}

class _CollectState extends State<_Collect> {
  String state = 'idle'; // idle | busy | done | error
  @override
  Widget build(BuildContext context) {
    final (wbg, wfg) = toneColorsOf(context, 'warning');
    final (sbg, sfg) = toneColorsOf(context, 'success');
    if (state == 'done') {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: sbg, borderRadius: BorderRadius.circular(20)),
        child: Text('Handed over. The job is closed.', style: T.base.copyWith(color: sfg)),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.owed != null) ...[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: wbg, borderRadius: BorderRadius.circular(20)),
          child: Text(
              'There is still ${widget.owed} to pay. Collect it before handing over. If it is not paid, the job closes and the amount is recorded as owed.', style: T.sm.copyWith(color: wfg)),
        ),
        const SizedBox(height: 16),
      ],
      ZButton(state == 'busy' ? 'Saving…' : 'Hand over and close', icon: 'check', block: true, onPressed: state == 'busy'
          ? null
          : () async {
              setState(() => state = 'busy');
              try {
                await ApiScope.read(context)
                    .post('/api/admin/orders/${widget.id}', {'action': 'close', 'how': 'scan', 'code': widget.code});
                if (mounted) setState(() => state = 'done');
              } catch (_) {
                if (mounted) setState(() => state = 'error');
              }
            }),
      if (state == 'error') ...[
        const SizedBox(height: 8),
        Text("That didn't save. Try again.", style: T.sm.copyWith(color: toneColorsOf(context, 'danger').$2)),
      ],
    ]);
  }
}
