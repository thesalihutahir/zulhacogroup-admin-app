import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'page.dart';
import 'router.dart';

String _digits(Object? s) => '${s ?? ''}'.replaceAll(RegExp(r'\D'), '');

/// filterJobs (lib/core/jobs-list.js): no step means every open job; a search looks through every step, so a
/// finished job can still be found.
List<Map> filterJobs(List<Map> rows, {String q = '', String step = '', String division = ''}) {
  final needle = q.trim().toLowerCase(), num = _digits(q);
  return rows.where((r) {
    if (division.isNotEmpty && r['division'] != division) return false;
    final open = r['step'] != 'done' && r['step'] != 'stopped';
    if (step.isNotEmpty ? r['step'] != step : (needle.isEmpty && !open)) return false;
    return needle.isEmpty ||
        '${r['ref']} ${r['name']} ${r['organisation'] ?? ''} ${r['what'] ?? ''}'.toLowerCase().contains(needle) ||
        (num.length >= 4 && _digits(r['phone']).contains(num));
  }).toList();
}

/// /admin/jobs, as on the website (JobsView.jsx): every job in one list, filtered by its step.
/// Data: GET /api/app/jobs (the same rows as the website page).
class JobsPage extends StatefulWidget {
  const JobsPage({super.key, this.step, this.division});
  final String? step, division;
  @override
  State<JobsPage> createState() => _JobsPageState();
}

class _JobsPageState extends State<JobsPage> {
  late String _step = widget.step ?? '', _division = widget.division ?? '';
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    return DataPage(
      path: '/admin/jobs',
      gap: 16,
      load: (_) async => Map<String, dynamic>.from(await api.get('/api/app/jobs') as Map),
      builder: (context, d, reload) {
        final all = List<Map>.from(d['rows'] ?? const []);
        final used = {for (final r in all) r['division']};
        final rows = filterJobs(all, q: _q, step: _step, division: _division);
        final chips = List<Map>.from(d['chips'] ?? const []);
        final open = all.where((r) => r['step'] != 'done' && r['step'] != 'stopped').length;
        final code = d['canHandOver'] == true && RegExp(r'\d').hasMatch(_q) && RegExp(r'^[A-Z2-9]{4}\s?[A-Z2-9]{4}$').hasMatch(_q.toUpperCase());
        final leads = List<Map>.from(d['leads'] ?? const []);
        return [
          PageTitle('Jobs', sub: '$open open'),
          if (leads.isNotEmpty)
            CallbackLeads(
              leads: leads,
              names: {for (final x in List<Map>.from(d['divisions'] ?? const [])) '${x['slug']}': x['name']},
              onChanged: reload,
            ),
          ZSearchField(pill: true, hint: 'Name, phone, job or code', onChanged: (v) => setState(() => _q = v.trim())),
          if (used.length > 1)
            ZSelect(
              value: _division,
              title: 'Division',
              placeholder: 'All divisions',
              options: [
                (value: '', label: 'All divisions'),
                for (final x in List<Map>.from(d['divisions'] ?? const []))
                  if (used.contains(x['slug'])) (value: '${x['slug']}', label: '${x['name']}'),
              ],
              onChanged: (v) => setState(() => _division = v),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: Segmented(
              items: [for (final x in chips) ('${x['id']}', '${x['label']}')],
              badges: {for (final x in chips) '${x['id']}': (x['badge'] as num?)?.toInt() ?? 0},
              current: _step,
              onChanged: (v) => setState(() => _step = v),
            ),
          ),
          if (code)
            ZButton('Hand over the job with this code',
                icon: 'qr', variant: BtnVariant.soft, onPressed: () => openHref(context, '/admin/scan?code=${Uri.encodeQueryComponent(_q)}')),
          if (rows.isEmpty)
            EmptyState(
              icon: 'briefcase',
              title: all.isEmpty ? 'No jobs yet' : 'No jobs here',
              body: _q.isNotEmpty
                  ? 'Try the customer’s name, phone number or job number.'
                  : all.isNotEmpty
                      ? 'Jobs show here when they reach this step.'
                      : 'Walk-in jobs and online requests will show here.',
              action: all.isEmpty && d['canCreate'] == true
                  ? ZButton('New job', icon: 'plus', onPressed: () => openHref(context, '/admin/jobs/new'))
                  : null,
            )
          else
            ZCard(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Column(children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: C.of(context).line),
                  _JobRow(rows[i], onTap: () async {
                    await openHref(context, '/admin/jobs/${rows[i]['id']}');
                    await reload();
                  }),
                ],
              ]),
            ),
        ];
      },
    );
  }
}

class _JobRow extends StatelessWidget {
  const _JobRow(this.r, {required this.onTap});
  final Map r;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final what = '${r['what'] ?? ''}', due = '${r['dueLabel'] ?? ''}';
    final showDue = due.isNotEmpty && r['step'] != 'done' && r['step'] != 'stopped';
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 72),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Row(children: [
            IconCircle('${r['icon'] ?? 'briefcase'}', size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('${r['name']}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: T.base.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.14, color: c.fg)),
                if (what.isNotEmpty || showDue)
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: what),
                      if (showDue && what.isNotEmpty) const TextSpan(text: ', '),
                      if (showDue)
                        r['late'] == true
                            ? TextSpan(text: 'Late, $due', style: TextStyle(fontWeight: FontWeight.w500, color: toneColorsOf(context, 'danger').$2))
                            : TextSpan(text: 'due $due'),
                    ]),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: T.sm.copyWith(color: c.muted),
                  ),
              ]),
            ),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
              Text(r['total'] == null ? 'No price yet' : naira(r['total'] as num?),
                  style: T.base.copyWith(fontWeight: FontWeight.w600, fontFeatures: T.tabular, color: c.fg)),
              const SizedBox(height: 4),
              StatusPill('${r['stepLabel']}', tone: '${r['tone']}'),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Website "call me back" requests waiting for a call (CallbackLeads.jsx). Make one a job, or dismiss it.
class CallbackLeads extends StatelessWidget {
  const CallbackLeads({super.key, required this.leads, required this.names, required this.onChanged});
  final List<Map> leads;
  final Map<String, dynamic> names;
  final Future<void> Function() onChanged;

  static String _ago(int ms) {
    final m = ((DateTime.now().millisecondsSinceEpoch - ms) / 60000).round();
    return m < 60 ? '${m < 1 ? 1 : m} min ago' : (m < 1440 ? '${(m / 60).round()} h ago' : '${(m / 1440).round()} d ago');
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final api = ApiScope.read(context);
    return ZCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
          Text('Call-back requests', style: T.section.copyWith(color: c.fg)),
          StatusPill('${leads.length}', tone: 'warning', dot: false),
        ]),
        const SizedBox(height: 2),
        Text('From the website. Call or message them, then make it a job. Unhandled ones are deleted after 30 days.',
            style: T.sm.copyWith(color: c.muted)),
        const SizedBox(height: 4),
        for (var i = 0; i < leads.length; i++) ...[
          if (i > 0) Divider(height: 1, color: c.line),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(TextSpan(children: [
                TextSpan(text: '${leads[i]['name']} ', style: const TextStyle(fontWeight: FontWeight.w500)),
                TextSpan(
                    text: '· ${names[leads[i]['division']] ?? leads[i]['division']} · ${_ago((leads[i]['createdMs'] as num?)?.toInt() ?? 0)}',
                    style: T.sm.copyWith(color: c.muted)),
              ]), style: T.base.copyWith(color: c.fg)),
              Text('${leads[i]['need'] ?? ''}', style: T.sm.copyWith(color: c.fg)),
              Text('Prefers ${leads[i]['contactBy'] == 'whatsapp' ? 'WhatsApp' : 'a call'}: ${leads[i]['phone']}',
                  style: T.sm.copyWith(color: c.muted)),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (leads[i]['contactBy'] == 'whatsapp')
                  ZButton('WhatsApp',
                      icon: 'whatsapp',
                      size: 'sm',
                      variant: BtnVariant.outline,
                      onPressed: () => whatsapp('${leads[i]['phone']}',
                          'Hello ${'${leads[i]['name']}'.split(' ').first}, this is Zulhaco. You asked us to get in touch about: ${leads[i]['need']}'))
                else
                  ZButton('Call', icon: 'phone', size: 'sm', variant: BtnVariant.outline, onPressed: () => callNumber('${leads[i]['phone']}')),
                ZButton('Make it a job', icon: 'plus', size: 'sm', onPressed: () async {
                  await openHref(context, '/admin/jobs/new?lead=${leads[i]['id']}');
                  await onChanged();
                }),
                ZButton('Dismiss', size: 'sm', variant: BtnVariant.ghost, onPressed: () async {
                  if (await act(context, () => api.post('/api/admin/leads', {'id': leads[i]['id'], 'action': 'dismiss'}), done: 'Dismissed.')) {
                    await onChanged();
                  }
                }),
              ]),
            ]),
          ),
        ],
      ]),
    );
  }
}
