import 'package:material_ui/material_ui.dart';

import '../core/sound.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'lock_screen.dart';
import 'page.dart';
import 'router.dart';

/// /admin/settings: the company first, then "You" with two choices kept on this phone, the records and the website's text.
class SettingsHome extends StatelessWidget {
  const SettingsHome({super.key});

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    final all = [for (final i in List<Map>.from(api.me?['menu'] ?? const [])) if (i['section'] == 'settings') i];
    List<Map> group(String g) => all.where((i) => '${i['group'] ?? ''}' == g).toList();
    Widget list(String g) => Items(children: [
          for (final i in group(g))
            Item(icon: '${i['icon']}', title: '${i['label']}', sub: '${i['sub'] ?? ''}', onTap: () => openHref(context, '${i['href']}')),
        ]);
    final lock = LockScope.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return PageList(path: '/admin/settings', gap: 0, children: [
      const PageHeader(title: 'Settings'),
      if (group('').isNotEmpty) list(''),
      Head('You', top: group('').isEmpty ? 0 : 22),
      if (group('You').isNotEmpty) ...[list('You'), const SizedBox(height: 12)],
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
        Item(icon: 'moon', title: 'Dark screen', trail: ZSwitch(value: dark, onChanged: (v) => api.setTheme(v ? 'dark' : 'light'))),
      ]),
      for (final g in const ['Records', 'Website text'])
        if (group(g).isNotEmpty) ...[Head(g), list(g)],
    ]);
  }
}
