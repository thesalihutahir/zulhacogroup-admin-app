import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import 'links.dart';

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});
  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  final key = GlobalKey<LoaderState<Map>>();
  @override
  Widget build(BuildContext context) {
    final api = ApiScope.read(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications'), actions: [
        TextButton(
          onPressed: () async {
            if (await act(context, () => api.post('/api/admin/inbox', {'action': 'readAll'}, idempotent: false))) {
              key.currentState?.reload();
            }
          },
          child: const Text('Mark all read'),
        ),
      ]),
      body: Loader<Map>(
        key: key,
        load: () async => Map.from(await api.get('/api/admin/inbox') as Map),
        builder: (context, d, reload) {
          final items = List<Map>.from(d['items'] ?? []);
          if (items.isEmpty) {
            return ListView(children: const [Empty('No notifications yet.', icon: Icons.notifications_none)]);
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final n = items[i];
              final unread = n['read'] != true;
              return ListTile(
                leading: Icon(unread ? Icons.circle : Icons.circle_outlined,
                    size: 10, color: unread ? Theme.of(context).colorScheme.primary : Colors.transparent),
                minLeadingWidth: 10,
                title: Text(n['title'] ?? '', style: TextStyle(fontWeight: unread ? FontWeight.w600 : FontWeight.w400)),
                subtitle: Text([n['body'] ?? '', ago(n['at'])].where((x) => x != '').join('\n')),
                isThreeLine: (n['body'] ?? '') != '',
                onTap: () async {
                  if (unread) api.post('/api/admin/inbox', {'action': 'read', 'id': n['id']}, idempotent: false).ignore();
                  final href = n['href'] as String?;
                  if (href != null && href.isNotEmpty) await openAdminLink(context, href);
                  reload();
                },
              );
            },
          );
        },
      ),
    );
  }
}
