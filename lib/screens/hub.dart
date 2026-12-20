import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../ui/kit.dart';
import 'page.dart';
import 'router.dart';

/// /admin/hub/{hub}: the pages of one hub as icon tiles, from the menu the website gave this person.
class HubPage extends StatelessWidget {
  const HubPage({super.key, required this.hub});
  final String hub;
  @override
  Widget build(BuildContext context) {
    final me = ApiScope.of(context).me ?? const {};
    final h = List<Map>.from(me['hubs'] ?? const []).where((x) => x['id'] == hub && hub != 'today').firstOrNull;
    final items = List<Map>.from(me['menu'] ?? const []).where((i) => i['hub'] == hub).toList();
    return PageList(path: '/admin/hub/$hub', gap: 0, children: [
      if (h == null)
        const EmptyState(icon: 'alert', title: 'Page not found')
      else ...[
        PageHeader(title: '${h['label']}', sub: '${h['intro'] ?? ''}'),
        if (items.isEmpty)
          const EmptyState(icon: 'lock', title: 'Nothing here for your role', body: 'Ask a Super Admin or the CEO if you need access.')
        else
          TileGrid(items: [for (final i in items) (href: '${i['href']}', label: '${i['label']}', icon: '${i['icon'] ?? 'apps'}')]),
      ],
    ]);
  }
}

/// TileGrid (ui/app.jsx): two columns of white cards, 112px high at least, icon circle on top, label below.
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.items});
  final List<({String href, String label, String icon})> items;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    Widget tile(({String href, String label, String icon}) t) => ZCard(
          padding: const EdgeInsets.all(16),
          onTap: () => openHref(context, t.href),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 80),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              IconCircle(t.icon, size: 40),
              const SizedBox(height: 12),
              Text(t.label, style: T.base.copyWith(fontWeight: FontWeight.w500, height: 1.375, color: c.fg)),
            ]),
          ),
        );
    return Column(children: [
      for (var i = 0; i < items.length; i += 2) ...[
        if (i > 0) const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: tile(items[i])),
            const SizedBox(width: 12),
            Expanded(child: i + 1 < items.length ? tile(items[i + 1]) : const SizedBox.shrink()),
          ]),
        ),
      ],
    ]);
  }
}
