import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'page.dart';
import 'router.dart';

const _icon = {'request': 'list', 'approval': 'check', 'money': 'wallet', 'info': 'bell'};

String inboxAgo(num ms, [int? now]) {
  final m = (((now ?? DateTime.now().millisecondsSinceEpoch) - ms) / 60000).round();
  if (m < 1) return 'just now';
  if (m < 60) return '$m min ago';
  if (m < 1440) return '${(m / 60).round()} h ago';
  return '${(m / 1440).round()} d ago';
}

/// /admin/notifications: newest first; tapping one marks it read and opens its page. Data: GET/POST /api/admin/inbox.
class InboxPage extends StatefulWidget {
  const InboxPage({super.key});
  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage> {
  final _page = GlobalKey<DataPageState>();

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/notifications',
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/admin/inbox') as Map),
        builder: (context, d, reload) {
          final c = C.of(context), api = ApiScope.read(context);
          final items = List<Map>.from(d['items'] ?? const []);
          return [
            const PageHeader(title: 'Notifications'),
            if (items.isEmpty)
              const Items(children: [Item(icon: 'check', tone: 'success', title: 'You are all caught up')])
            else
              Items(children: [
                for (final n in items)
                  Item(
                    icon: _icon[n['type']] ?? 'bell',
                    title: '${n['title'] ?? ''}',
                    sub: ['${n['body'] ?? ''}', inboxAgo((n['at'] as num?) ?? 0)].where((x) => x.isNotEmpty).join('\n'),
                    trail: n['read'] == true
                        ? const SizedBox.shrink()
                        : Semantics(
                            label: 'Not read',
                            child: Container(width: 10, height: 10, decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle))),
                    onTap: () async {
                      if (n['read'] != true) {
                        try {
                          await api.post('/api/admin/inbox', {'action': 'read', 'id': n['id']}, idempotent: false);
                        } catch (_) {/* it stays unread until next time */}
                        _page.currentState?.reload();
                      }
                      if (context.mounted && '${n['href'] ?? ''}'.startsWith('/admin')) openHref(context, '${n['href']}');
                    },
                  ),
              ]),
            if (((d['unread'] as num?) ?? 0) > 0)
              Align(
                alignment: Alignment.centerLeft,
                child: ZButton('Mark all as read', size: 'sm', variant: BtnVariant.ghost, onPressed: () async {
                  try {
                    await api.post('/api/admin/inbox', {'action': 'readAll'}, idempotent: false);
                  } catch (_) {/* they stay unread until next time */}
                  await reload();
                }),
              ),
          ];
        },
      );
}
