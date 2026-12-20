import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import 'new_request.dart';
import 'request_detail.dart';

/// Requests, plus website call-back requests for those who can record them.
class RequestsScreen extends StatelessWidget {
  const RequestsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    final callbacks = api.can('requests:create');
    return DefaultTabController(
      length: callbacks ? 2 : 1,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Requests'),
          bottom: callbacks
              ? const TabBar(tabs: [Tab(text: 'Requests'), Tab(text: 'Call-backs')])
              : null,
        ),
        body: TabBarView(children: [const _RequestList(), if (callbacks) const _Callbacks()]),
      ),
    );
  }
}

class _RequestList extends StatefulWidget {
  const _RequestList();
  @override
  State<_RequestList> createState() => _RequestListState();
}

class _RequestListState extends State<_RequestList> with AutomaticKeepAliveClientMixin {
  static const _filters = {'open': 'Open', 'new': 'New', 'quoted': 'Quoted', 'all': 'All'};
  static const _open = ['new', 'contacted', 'quoted', 'accepted'];
  String _f = 'open';
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final api = ApiScope.of(context);
    final labels = Map<String, dynamic>.from(api.me?['labels']?['request'] ?? {});
    return Column(children: [
      SizedBox(
        height: 52,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 8, 16, 4), children: [
          for (final e in _filters.entries)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(label: Text(e.value), selected: _f == e.key, onSelected: (_) => setState(() => _f = e.key)),
            ),
        ]),
      ),
      Expanded(
        child: Loader<List<Map>>(
          load: () async => List<Map>.from((await api.get('/api/app/requests'))['items'] ?? []),
          builder: (context, all, reload) {
            final rows = all
                .where((r) => _f == 'all' || (_f == 'open' ? _open.contains(r['status']) : r['status'] == _f))
                .toList();
            if (rows.isEmpty) return ListView(children: const [Empty('No requests here.')]);
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              itemCount: rows.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final r = rows[i];
                return JobRow(
                  ref: r['ref'] ?? '',
                  title: r['name'] ?? '',
                  sub: [r['divisionLabel'], r['service'], ago(r['createdMs']), if ((r['assignedName'] ?? '') != '') r['assignedName']]
                      .where((x) => (x ?? '') != '')
                      .join(' · '),
                  status: labels[r['status']]?.toString() ?? humanize(r['status']),
                  tone: requestTone(r['status']),
                  onTap: () async {
                    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => RequestDetailScreen(id: r['id'])));
                    reload();
                  },
                );
              },
            );
          },
        ),
      ),
    ]);
  }
}

class _Callbacks extends StatelessWidget {
  const _Callbacks();
  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    return Loader<List<Map>>(
      load: () async => List<Map>.from((await api.get('/api/app/leads'))['items'] ?? []),
      builder: (context, rows, reload) {
        if (rows.isEmpty) {
          return ListView(children: const [Empty('No call-back requests waiting.', icon: Icons.phone_callback_outlined)]);
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          itemCount: rows.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final l = rows[i];
            final wa = l['contactBy'] == 'whatsapp';
            return CardTile(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(l['name'] ?? '', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
                  Text(ago(l['createdMs']), style: const TextStyle(fontSize: 12.5)),
                ]),
                const SizedBox(height: 4),
                Text(l['need'] ?? ''),
                const SizedBox(height: 4),
                Text('${l['phone']} · prefers ${wa ? 'WhatsApp' : 'a call'}',
                    style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  OutlinedButton.icon(
                    onPressed: () => wa ? whatsapp(l['phone']) : callNumber(l['phone']),
                    icon: Icon(wa ? Icons.chat_outlined : Icons.call_outlined, size: 18),
                    label: Text(wa ? 'WhatsApp' : 'Call'),
                  ),
                  FilledButton(
                    onPressed: () async {
                      final done = await Navigator.of(context)
                          .push<bool>(MaterialPageRoute(builder: (_) => NewRequestScreen(lead: l)));
                      if (done == true) reload();
                    },
                    child: const Text('Record as request'),
                  ),
                  TextButton(
                    onPressed: () async {
                      final reason = await askNote(context, 'Dismiss this call-back?', hint: 'Why (spam, duplicate, handled)');
                      if (reason == null || !context.mounted) return;
                      if (await act(context, () => api.post('/api/admin/leads', {'action': 'dismiss', 'id': l['id'], 'reason': reason}),
                          done: 'Dismissed')) {
                        reload();
                      }
                    },
                    child: const Text('Dismiss'),
                  ),
                ]),
              ]),
            );
          },
        );
      },
    );
  }
}
