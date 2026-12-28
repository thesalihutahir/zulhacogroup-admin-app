import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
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

/// /admin/jobs, as on the website (JobsView.jsx): every job in one list, filtered by its step. [owes]: the jobs with
/// something left to pay; choosing one opens its payment sheet. Data: GET /api/app/jobs.
class JobsPage extends StatefulWidget {
  const JobsPage({super.key, this.step, this.division, this.q, this.owes = false});
  final String? step, division, q;
  final bool owes;
  @override
  State<JobsPage> createState() => _JobsPageState();
}

class _JobsPageState extends State<JobsPage> {
  late String _step = widget.step ?? '', _division = widget.division ?? '', _q = widget.q ?? '';
  late final _search = TextEditingController(text: _q);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context), paying = widget.owes;
    return DataPage(
      path: '/admin/jobs',
      gap: 14,
      load: (_) async => Map<String, dynamic>.from(await api.get('/api/app/jobs') as Map),
      builder: (context, d, reload) {
        final every = List<Map>.from(d['rows'] ?? const []);
        final all = paying ? every.where((r) => ((r['owed'] as num?) ?? 0) > 0 && r['step'] != 'stopped').toList() : every;
        final used = {for (final r in all) r['division']};
        final rows = paying && _q.isEmpty
            ? all.where((r) => _division.isEmpty || r['division'] == _division).toList()
            : filterJobs(all, q: _q, step: _step, division: _division);
        final chips = List<Map>.from(d['chips'] ?? const []);
        final open = all.where((r) => r['step'] != 'done' && r['step'] != 'stopped').length;
        final code = d['canHandOver'] == true && RegExp(r'\d').hasMatch(_q) && RegExp(r'^[A-Z2-9]{4}\s?[A-Z2-9]{4}$').hasMatch(_q.toUpperCase());
        final leads = List<Map>.from(d['leads'] ?? const []);
        final divisions = List<Map>.from(d['divisions'] ?? const []);
        Future<void> go(String href) async {
          await openHref(context, href);
          await reload();
        }

        return [
          PageHeader(
            title: paying ? 'Take payment' : 'Jobs',
            sub: paying ? 'Choose the job they are paying for' : '$open open',
            back: paying ? true : null,
            tools: paying ? const [] : ['search', if (d['canHandOver'] == true) 'scan'],
            action: !paying && d['canCreate'] == true ? ZButton('New job', icon: 'plus', onPressed: () => go('/admin/jobs/new')) : null,
          ),
          if (!paying && leads.isNotEmpty)
            CallbackLeads(leads: leads, names: {for (final x in divisions) '${x['slug']}': x['name']}, onChanged: reload),
          ZSearchField(controller: _search, pill: true, hint: 'Name, phone, job or code', onChanged: (v) => setState(() => _q = v.trim())),
          if (!paying)
            Segmented(
              items: [for (final x in chips) ('${x['id']}', '${x['label']}')],
              badges: {for (final x in chips) '${x['id']}': (x['badge'] as num?)?.toInt() ?? 0},
              current: _step,
              onChanged: (v) => setState(() => _step = v),
            ),
          if (used.length > 1)
            Segmented(
              items: [
                ('', 'All divisions'),
                for (final x in divisions)
                  if (used.contains(x['slug'])) ('${x['slug']}', '${x['name']}'),
              ],
              current: _division,
              onChanged: (v) => setState(() => _division = v),
            ),
          if (code)
            ZButton('Hand over the job with this code',
                icon: 'qr', variant: BtnVariant.soft, onPressed: () => go('/admin/scan?code=${Uri.encodeQueryComponent(_q)}')),
          if (rows.isEmpty)
            EmptyState(
              icon: 'briefcase',
              title: all.isNotEmpty
                  ? 'No jobs here'
                  : paying
                      ? 'Nobody owes anything'
                      : 'No jobs yet',
              body: _q.isNotEmpty
                  ? 'Try the customer’s name, phone number or job number.'
                  : all.isNotEmpty
                      ? 'Jobs show here when they reach this step.'
                      : paying
                          ? 'Jobs with something left to pay show here.'
                          : 'Walk-in jobs and online requests will show here.',
              action: all.isEmpty && d['canCreate'] == true && !paying ? ZButton('New job', icon: 'plus', onPressed: () => go('/admin/jobs/new')) : null,
            )
          else
            Items(key: ValueKey('$_step$_division'), children: [
              for (final r in rows) JobItem(r, owed: paying, onTap: () => go('/admin/jobs/${r['id']}${paying ? '?pay=1' : ''}')),
            ]),
        ];
      },
    );
  }
}

/// Website "call me back" requests waiting for a call (CallbackLeads.jsx). Make one a job, or dismiss it.
class CallbackLeads extends StatefulWidget {
  const CallbackLeads({super.key, required this.leads, required this.names, required this.onChanged});
  final List<Map> leads;
  final Map<String, dynamic> names;
  final Future<void> Function() onChanged;
  @override
  State<CallbackLeads> createState() => _CallbackLeadsState();
}

class _CallbackLeadsState extends State<CallbackLeads> {
  bool _open = false;

  static String _ago(int ms) {
    final m = ((DateTime.now().millisecondsSinceEpoch - ms) / 60000).round();
    return m < 60 ? '${m < 1 ? 1 : m} min ago' : (m < 1440 ? '${(m / 60).round()} h ago' : '${(m / 1440).round()} d ago');
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final api = ApiScope.read(context);
    final leads = widget.leads, names = widget.names, onChanged = widget.onChanged;
    return ZCard(
      padding: const EdgeInsets.all(6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Item(
          icon: 'phone',
          tone: 'warning',
          title: leads.length == 1 ? '1 person wants a call back' : '${leads.length} people want a call back',
          sub: 'Sent from the website',
          trail: ZIcon(_open ? 'up' : 'down', size: 16, color: c.muted),
          onTap: () => setState(() => _open = !_open),
        ),
        if (_open) ...[
        for (var i = 0; i < leads.length; i++) ...[
          Divider(height: 1, color: c.line.withValues(alpha: .6)),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(TextSpan(children: [
                TextSpan(text: '${leads[i]['name']}', style: const TextStyle(fontWeight: FontWeight.w500)),
                TextSpan(
                    text: ', ${names[leads[i]['division']] ?? leads[i]['division']}, ${_ago((leads[i]['createdMs'] as num?)?.toInt() ?? 0)}',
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
        ],
      ]),
    );
  }
}
