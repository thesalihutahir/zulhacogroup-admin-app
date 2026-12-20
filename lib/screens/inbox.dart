import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'router.dart';

const _icon = {'request': 'list', 'approval': 'check', 'task': 'task', 'leave': 'calendar', 'money': 'wallet', 'info': 'bell'};

String inboxAgo(num ms, [int? now]) {
  final m = (((now ?? DateTime.now().millisecondsSinceEpoch) - ms) / 60000).round();
  if (m < 1) return 'just now';
  if (m < 60) return '$m min ago';
  if (m < 1440) return '${(m / 60).round()} h ago';
  return '${(m / 1440).round()} d ago';
}

/// The bell's Notifications drawer (NotificationBell): newest first, unread tinted with a dot, Mark all as read.
/// Tapping one marks it read and opens its page. Data: GET/POST /api/admin/inbox.
Future<void> showInbox(BuildContext context) {
  final api = ApiScope.read(context);
  final data = ValueNotifier<Map>({'items': [], 'unread': 0, 'loading': true});
  api.get('/api/admin/inbox').then((d) => data.value = Map.from(d as Map), onError: (_) => data.value = {'items': [], 'unread': 0});
  return showZDrawer<void>(
    context,
    title: 'Notifications',
    body: (ctx) => ValueListenableBuilder<Map>(
      valueListenable: data,
      builder: (ctx, d, _) {
        final c = C.of(ctx);
        final items = List<Map>.from(d['items'] ?? const []);
        if (d['loading'] == true) return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
        if (items.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Center(child: Text('You are all caught up.', style: T.base.copyWith(color: c.muted))),
          );
        }
        return Column(children: [
          for (final n in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: n['read'] == true ? Colors.transparent : c.tint,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    if (n['read'] != true) {
                      data.value = {
                        ...d,
                        'unread': ((d['unread'] as num? ?? 1) - 1).clamp(0, 1 << 30),
                        'items': [for (final x in items) x['id'] == n['id'] ? {...x, 'read': true} : x],
                      };
                      api.post('/api/admin/inbox', {'action': 'read', 'id': n['id']}, idempotent: false).ignore();
                    }
                    Navigator.of(ctx).pop();
                    if ('${n['href'] ?? ''}'.startsWith('/admin')) openHref(context, '${n['href']}');
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: ZIcon(_icon[n['type']] ?? 'bell', size: 20, color: c.link),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${n['title'] ?? ''}', style: T.base.copyWith(color: c.fg)),
                          if ('${n['body'] ?? ''}'.isNotEmpty)
                            Text('${n['body']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.sm.copyWith(color: c.muted)),
                          Text(inboxAgo((n['at'] as num?) ?? 0), style: T.xs.copyWith(color: c.muted)),
                        ]),
                      ),
                      if (n['read'] != true)
                        Container(
                          margin: const EdgeInsets.only(top: 8, left: 12),
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle),
                        ),
                    ]),
                  ),
                ),
              ),
            ),
        ]);
      },
    ),
    footer: (ctx) => [
      ValueListenableBuilder<Map>(
        valueListenable: data,
        builder: (ctx, d, _) => ((d['unread'] as num?) ?? 0) > 0
            ? GestureDetector(
                onTap: () {
                  data.value = {
                    ...d,
                    'unread': 0,
                    'items': [for (final x in List<Map>.from(d['items'] ?? const [])) {...x, 'read': true}],
                  };
                  api.post('/api/admin/inbox', {'action': 'readAll'}, idempotent: false).ignore();
                },
                child: Text('Mark all as read', style: T.sm.copyWith(color: C.of(ctx).link, decoration: TextDecoration.underline)),
              )
            : const SizedBox.shrink(),
      ),
    ],
  ).whenComplete(data.dispose);
}
