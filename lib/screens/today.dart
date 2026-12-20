import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../main.dart';
import 'inbox.dart';
import 'request_detail.dart';
import 'scan.dart';
import 'tasks.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, required this.onOpenTab});
  final void Function(String tab) onOpenTab;
  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    _count();
  }

  Future<void> _count() async {
    try {
      final r = await ApiScope.read(context).get('/api/admin/inbox', {'count': '1'});
      if (mounted) setState(() => _unread = (r['unread'] as num?)?.toInt() ?? 0);
    } catch (_) {}
  }

  String _greeting() {
    final h = lagos(DateTime.now().millisecondsSinceEpoch).hour;
    return h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening');
  }

  void _openTile(Map t) {
    final tab = t['tab'] as String?;
    if (tab == 'tasks') {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TasksScreen()));
    } else if (tab == 'callbacks') {
      widget.onOpenTab('requests');
    } else if (tab != null) {
      widget.onOpenTab(tab);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    final first = (api.me?['name'] as String? ?? '').split(' ').first;
    return Scaffold(
      appBar: AppBar(
        title: Text(first.isEmpty ? 'Today' : '${_greeting()}, $first'),
        actions: [
          IconButton(
            tooltip: 'Scan a job code',
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ScanScreen())),
          ),
          IconButton(
            tooltip: 'Notifications',
            icon: Badge(isLabelVisible: _unread > 0, label: Text(_unread >= 10 ? '9+' : '$_unread'),
                child: const Icon(Icons.notifications_outlined)),
            onPressed: () async {
              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const InboxScreen()));
              _count();
            },
          ),
        ],
      ),
      body: Loader<Map>(
        load: () async => Map.from(await api.get('/api/app/today') as Map),
        builder: (context, d, reload) {
          final tiles = List<Map>.from(d['tiles'] ?? []);
          final reply = List<Map>.from(d['needsReply'] ?? []);
          final tasks = List<Map>.from(d['myTasks'] ?? []);
          return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
            if (tiles.isNotEmpty)
              GridView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    // Grows with the phone's text size setting so the figures never get cut off.
                    mainAxisExtent: 30 + 54 * MediaQuery.textScalerOf(context).scale(10) / 10),
                children: [for (final t in tiles) _Tile(t, onTap: () => _openTile(t))],
              ),
            if (reply.isNotEmpty) ...[
              SectionTitle('Waiting for a reply',
                  action: TextButton(onPressed: () => widget.onOpenTab('requests'), child: const Text('See all'))),
              for (final r in reply) ...[
                JobRow(
                  ref: r['ref'] ?? '',
                  title: r['name'] ?? '',
                  sub: [r['divisionLabel'], r['service'], ago(r['createdMs'])].where((x) => (x ?? '') != '').join(' · '),
                  status: 'New',
                  tone: 'info',
                  onTap: () async {
                    await Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => RequestDetailScreen(id: r['id'])));
                    reload();
                  },
                ),
                const SizedBox(height: 8),
              ],
            ],
            if (tasks.isNotEmpty) ...[
              SectionTitle('My tasks',
                  action: TextButton(
                      onPressed: () =>
                          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TasksScreen())),
                      child: const Text('See all'))),
              for (final t in tasks) ...[
                CardTile(
                  child: Row(children: [
                    Expanded(child: Text(t['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.w500))),
                    if (t['dueDate'] != null) Text(fmtIsoDate(t['dueDate']), style: const TextStyle(fontSize: 12.5)),
                  ]),
                ),
                const SizedBox(height: 8),
              ],
            ],
            if (tiles.isEmpty && reply.isEmpty && tasks.isEmpty)
              const Empty('Nothing needs you right now. Open Profile for the rest of the admin.'),
          ]);
        },
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.t, {this.onTap});
  final Map t;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final v = t['value'] as num? ?? 0;
    final tone = t['tone'] as String?;
    final (_, fg) = toneColors(tone, Theme.of(context).brightness);
    final highlight = tone != null && v > 0;
    return CardTile(
      onTap: t['tab'] != null ? onTap : null,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(t['money'] == true ? naira(v) : '$v',
            style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.4,
                color: highlight ? fg : (Theme.of(context).brightness == Brightness.dark ? Z.dFg : Z.fg))),
        ),
        const SizedBox(height: 2),
        Text(t['label'] ?? '',
            style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
      ]),
    );
  }
}
