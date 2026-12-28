import 'package:material_ui/material_ui.dart';

import '../core/sound.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'lock_screen.dart';
import '../core/widgets.dart';
import 'page.dart';
import 'router.dart';

/// The pages behind one row of Settings (SETTINGS_LISTS in the website's lib/nav.js): address, title, line under it, icon, group.
const settingsLists = [
  ('/admin/settings/website', 'Website', 'Request form, services, photos, articles', 'apps', 'Website text'),
  ('/admin/settings/records', 'Records', 'Company papers, who did what, privacy', 'folder', 'Records'),
];

/// The settings pages this person may open, of one group ('' = on the Settings screen itself).
List<Map> settingsGroup(BuildContext context, String group) => [
      for (final i in List<Map>.from(ApiScope.of(context).me?['menu'] ?? const []))
        if (i['section'] == 'settings' && '${i['group'] ?? ''}' == group) i,
    ];

Widget settingsRow(BuildContext context, Map i) =>
    Item(icon: '${i['icon']}', title: '${i['label']}', sub: '${i['sub'] ?? ''}', onTap: () => openHref(context, '${i['href']}'));

/// /admin/settings/website and /admin/settings/records: a short list.
class SettingsListPage extends StatelessWidget {
  const SettingsListPage({super.key, required this.path});
  final String path;
  @override
  Widget build(BuildContext context) {
    final (_, title, _, _, group) = settingsLists.firstWhere((l) => l.$1 == path);
    return PageList(path: path, gap: 0, children: [
      PageHeader(title: title),
      Items(children: [for (final i in settingsGroup(context, group)) settingsRow(context, i)]),
    ]);
  }
}

/// /admin/settings (made shorter 28 Dec 2026): one list for the company, then the choices kept on this phone.
class SettingsHome extends StatelessWidget {
  const SettingsHome({super.key});

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context), own = settingsGroup(context, '');
    // The Staff page leads to Staff details, so that has a row here only for someone who cannot open the Staff page.
    final rows = [
      if (!own.any((i) => i['href'] == '/admin/users')) ...settingsGroup(context, 'Staff'),
      ...own,
      for (final (href, label, sub, icon, group) in settingsLists)
        if (settingsGroup(context, group).isNotEmpty) {'href': href, 'label': label, 'sub': sub, 'icon': icon},
    ];
    final lock = LockScope.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return PageList(path: '/admin/settings', gap: 0, children: [
      const PageHeader(title: 'Settings'),
      if (rows.isNotEmpty) ...[
        Items(children: [for (final i in rows) settingsRow(context, i)]),
        const SizedBox(height: 12),
      ],
      Items(children: [
        ValueListenableBuilder(
          valueListenable: Sound.on,
          builder: (_, on, _) => Item(
            icon: 'megaphone',
            title: 'Action sounds',
            trail: ZSwitch(
              value: on,
              onChanged: (v) async {
                await Sound.set(v);
                if (v) Sound.play('success');
              },
            ),
          ),
        ),
        if (lock != null)
          Item(
            icon: 'fingerprint',
            title: 'Fingerprint unlock',
            sub: 'Asked when the app opens, or after a minute away',
            trail: ZSwitch(value: lock.on, onChanged: lock.busy ? null : (v) => switchLock(context, v)),
          ),
        // Only while it is set up; it is turned on from the transfer itself, after the password.
        if (lock != null && lock.sends)
          Item(
            icon: 'send',
            title: 'Send money by fingerprint',
            sub: 'Instead of typing your password',
            trail: ZSwitch(
              value: true,
              onChanged: lock.busy
                  ? null
                  : (_) async {
                      await lock.stopSending();
                      if (context.mounted) toast(context, 'Off. You will type your password to send money.');
                    },
            ),
          ),
        Item(icon: 'moon', title: 'Dark screen', trail: ZSwitch(value: dark, onChanged: (v) => api.setTheme(v ? 'dark' : 'light'))),
      ]),
    ]);
  }
}
