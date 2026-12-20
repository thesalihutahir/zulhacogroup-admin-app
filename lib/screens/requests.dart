import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'new_request.dart';
import 'page.dart';
import 'router.dart';

/// /admin/requests, as on the website: title with New request, call-back requests, search and filters,
/// then List (cards) or Board. Data: GET /api/app/requests (the same rows as the website page).
class RequestsPage extends StatefulWidget {
  const RequestsPage({super.key, this.status, this.division, this.source});
  final String? status, division, source;
  @override
  State<RequestsPage> createState() => _RequestsPageState();
}

class _RequestsPageState extends State<RequestsPage> {
  late String _status = widget.status ?? '', _division = widget.division ?? '', _source = widget.source ?? '';
  String _q = '', _view = 'list';
  final _page = GlobalKey<DataPageState>();

  bool _match(Map r) =>
      (_source.isEmpty || (_source == 'assisted' ? r['source'] != 'online' : r['source'] == _source)) &&
      (_status.isEmpty || r['status'] == _status) &&
      (_division.isEmpty || r['division'] == _division) &&
      (_q.isEmpty || '${r['ref']} ${r['name']} ${r['phone']} ${r['serviceTitle']}'.toLowerCase().contains(_q.toLowerCase()));

  String _waitTone(Map r) {
    final w = (r['waiting'] as num?) ?? 0;
    return w >= ((r['target'] as num?) ?? 1e9) ? 'danger' : (w >= ((r['warn'] as num?) ?? 1e9) ? 'warning' : 'success');
  }

  Future<void> _move(String id, String title, String to, String toLabel) async {
    final note = TextEditingController();
    final ok = await showZSheet<bool>(
      context,
      title: 'Change status',
      body: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(children: [
          const TextSpan(text: 'Move '),
          TextSpan(text: title),
          const TextSpan(text: ' to '),
          TextSpan(text: toLabel),
          const TextSpan(text: '?'),
        ]), style: T.base.copyWith(color: C.of(ctx).fg)),
        const SizedBox(height: 16),
        Field(label: 'Note (optional)', child: ZInput(controller: note)),
      ]),
      footer: (ctx) => [
        ZButton('Cancel', size: 'sm', variant: BtnVariant.outline, onPressed: () => Navigator.of(ctx).pop(false)),
        ZButton('Move', size: 'sm', onPressed: () => Navigator.of(ctx).pop(true)),
      ],
    );
    if (ok != true || !mounted) return;
    final api = ApiScope.read(context);
    if (await act(context, () => api.post('/api/admin/requests/$id', {'action': 'status', 'status': to, 'note': note.text.trim()}),
        done: 'Status updated.')) {
      _page.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    return DataPage(
      key: _page,
      path: '/admin/requests',
      load: (_) async => Map<String, dynamic>.from(await api.get('/api/app/requests') as Map),
      builder: (context, d, reload) {
        final rows = List<Map>.from(d['items'] ?? const []).where(_match).toList();
        final statuses = optsFrom(d['statuses']);
        final sourceLabels = Map<String, dynamic>.from(d['sourceLabels'] ?? const {});
        final statusLabel = {for (final s in statuses) s.value: s.label};
        return [
          PageTitle('Requests',
              action: d['canCreate'] == true
                  ? ZButton('New request', icon: 'plus', size: 'sm', onPressed: () => openHref(context, '/admin/requests/new'))
                  : null),
          if ((d['leads'] as List?)?.isNotEmpty == true)
            CallbackLeads(
              leads: List<Map>.from(d['leads']),
              names: Map<String, dynamic>.from(d['divisionNames'] ?? const {}),
              onChanged: reload,
            ),
          Column(children: [
            ZSearchField(hint: 'Search reference, name, phone…', onChanged: (v) => setState(() => _q = v.trim())),
            const SizedBox(height: 12),
            ZSelect(value: _source, options: optsFrom(d['sources']), placeholder: 'All sources', title: 'Source', onChanged: (v) => setState(() => _source = v)),
            const SizedBox(height: 12),
            ZSelect(
                value: _status,
                options: [(value: '', label: 'All statuses'), ...statuses],
                placeholder: 'All statuses',
                title: 'Status',
                onChanged: (v) => setState(() => _status = v)),
            const SizedBox(height: 12),
            ZSelect(
                value: _division,
                options: [(value: '', label: 'All divisions'), ...optsFrom(d['divisions'])],
                placeholder: 'All divisions',
                title: 'Division',
                onChanged: (v) => setState(() => _division = v)),
          ]),
          Align(
            alignment: Alignment.centerLeft,
            child: Segmented(items: const [('list', 'List'), ('board', 'Board')], current: _view, onChanged: (v) => setState(() => _view = v)),
          ),
          if (_view == 'list')
            DataCards<Map>(
              rows: rows,
              empty: const EmptyState(icon: 'list', title: 'No requests match', body: 'Try clearing a filter.'),
              columns: [
                (label: 'Request', cell: (r) => LinkText('${r['ref']}', onTap: () => openHref(context, '/admin/requests/${r['id']}'))),
                (
                  label: 'Customer',
                  cell: (r) => TwoLine(
                        '${r['name']}',
                        '${r['phone'] ?? ''}',
                        badge: (r['source'] ?? 'online') != 'online'
                            ? StatusPill('${sourceLabels[r['source']] ?? humanize(r['source'])}', tone: 'info', dot: false)
                            : null,
                      )
                ),
                (label: 'Division', cell: (r) => TwoLine('${r['divisionLabel'] ?? ''}', '${r['serviceTitle'] ?? ''}')),
                (label: 'Status', cell: (r) => StatusPill(statusLabel[r['status']] ?? humanize(r['status']), tone: requestTone(r['status']))),
                (label: 'Assigned', cell: (r) => Text((r['assignedName'] ?? '') == '' ? '–' : '${r['assignedName']}')),
                (
                  label: 'Waiting',
                  cell: (r) => r['waiting'] == null ? const Text('–') : StatusPill('${r['waiting']} min', tone: _waitTone(r), dot: false)
                ),
                (label: 'Received', cell: (r) => Text(webDate((r['createdMs'] as num?)?.toInt()))),
              ],
            )
          else
            ZBoard(
              columns: statuses,
              items: [
                for (final r in rows)
                  (
                    id: '${r['id']}',
                    col: '${r['status']}',
                    title: '${r['ref']}',
                    subtitle: '${r['name']} · ${r['divisionLabel']}',
                    badge: r['status'] == 'new' && r['waiting'] != null ? (tone: _waitTone(r), text: '${r['waiting']} min waiting') : null,
                  ),
              ],
              onOpen: (i) => openHref(context, '/admin/requests/${i.id}'),
              onMove: (i, to) => _move(i.id, i.title, to, statusLabel[to] ?? to),
            ),
        ];
      },
    );
  }
}

/// Website "call me back" requests waiting for a call (CallbackLeads.jsx). Record one as a request, or dismiss it.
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
        Text('From the website. Call or message them, then record what they need as a request. Unhandled ones are deleted after 30 days.',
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
                ZButton('Record as request', icon: 'plus', size: 'sm', onPressed: () async {
                  await (shellNav.currentState ?? Navigator.of(context)).push(MaterialPageRoute(
                      settings: const RouteSettings(name: '/admin/requests/new'),
                      builder: (_) => NewRequestScreen(lead: leads[i])));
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
