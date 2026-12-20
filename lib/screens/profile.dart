import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../main.dart';
import 'inbox.dart';
import 'scan.dart';
import 'tasks.dart';
import 'web.dart';

/// The person, and every other admin module (opened as the website's own pages inside the app).
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  static const _icons = <String, IconData>{
    'apps': Icons.apps, 'bank': Icons.account_balance_outlined, 'book': Icons.menu_book_outlined,
    'box': Icons.inventory_2_outlined, 'briefcase': Icons.work_outline, 'building': Icons.business_outlined,
    'card': Icons.credit_card, 'check': Icons.check_circle_outline, 'clock': Icons.schedule,
    'cog': Icons.settings_outlined, 'coins': Icons.paid_outlined, 'device': Icons.devices_outlined,
    'edit': Icons.edit_outlined, 'file': Icons.description_outlined, 'flag': Icons.flag_outlined,
    'globe': Icons.public, 'grid': Icons.grid_view, 'handheart': Icons.volunteer_activism_outlined,
    'heart': Icons.favorite_border, 'home': Icons.home_outlined, 'image': Icons.image_outlined,
    'info': Icons.info_outline, 'key': Icons.key_outlined, 'leave': Icons.beach_access_outlined,
    'line': Icons.show_chart, 'list': Icons.list_alt, 'lock': Icons.lock_outline,
    'megaphone': Icons.campaign_outlined, 'people': Icons.people_outline, 'pie': Icons.pie_chart_outline,
    'qr': Icons.qr_code, 'receipt': Icons.receipt_long_outlined, 'shield': Icons.shield_outlined,
    'target': Icons.track_changes, 'task': Icons.task_alt, 'users': Icons.group_outlined,
    'wallet': Icons.account_balance_wallet_outlined,
  };
  // Already native in the app: not repeated in the list.
  static const _native = {'/admin', '/admin/requests', '/admin/orders', '/admin/tasks', '/admin/requests/new', '/admin/scan'};

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    final me = api.me ?? {};
    final menu = List<Map>.from(me['menu'] ?? []).where((m) => !_native.contains(m['href'])).toList();
    final sections = <String, List<Map>>{};
    for (final m in menu) {
      (sections[m['section'] as String? ?? 'More'] ??= []).add(m);
    }
    final photo = me['photo'] as String?;
    final name = (me['name'] as String?) ?? '';
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: RefreshIndicator(
        onRefresh: api.refreshMe,
        child: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          ListTile(
            leading: CircleAvatar(
              radius: 24,
              backgroundImage: photo != null && photo.startsWith('http') ? NetworkImage(photo) : null,
              child: photo == null || !photo.startsWith('http') ? Text(name.isEmpty ? '?' : name[0].toUpperCase()) : null,
            ),
            title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text([me['title'], me['email']].where((x) => (x ?? '') != '').join(' · ')),
            onTap: () => openWeb(context, '/admin/me', title: 'Profile'),
          ),
          const Divider(),
          if (api.can('tasks:view_own') && me['tasksOn'] != false)
            ListTile(
              leading: const Icon(Icons.task_alt),
              title: const Text('My tasks'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TasksScreen())),
            ),
          ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('Notifications'),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const InboxScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.qr_code_scanner),
            title: const Text('Scan a code'),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ScanScreen())),
          ),
          for (final e in sections.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
              child: Text(e.key.toUpperCase(),
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, letterSpacing: .6,
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ),
            for (final m in e.value)
              ListTile(
                leading: Icon(_icons[m['icon']] ?? Icons.chevron_right),
                title: Text(m['label'] ?? ''),
                onTap: () => openWeb(context, m['href'], title: m['label']),
              ),
          ],
          const Divider(height: 32),
          ListTile(
            leading: const Icon(Icons.security_outlined),
            title: const Text('Security and two-factor'),
            onTap: () => openWeb(context, '/admin/security', title: 'Security'),
          ),
          ListTile(
            leading: Icon(Icons.logout, color: Theme.of(context).colorScheme.error),
            title: Text('Sign out', style: TextStyle(color: Theme.of(context).colorScheme.error)),
            onTap: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Sign out of the app?'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign out')),
                  ],
                ),
              );
              if (ok == true) await api.signOut();
            },
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Zulhaco Admin · build $appBuild', textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
        ]),
      ),
    );
  }
}
