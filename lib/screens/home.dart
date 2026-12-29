import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../main.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'page.dart';
import 'router.dart';

/// Home, the same as the website's (lib/home-page.js): the money first for the people who run the company, four big
/// buttons at the front desk, the jobs to design and print for production. Data: GET /api/app/home?v=2.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin',
        gap: 0,
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/home', {'v': '2'}) as Map),
        builder: (context, h, reload) {
          Future<void> open(String href) async {
            await openHref(context, href);
            await reload();
          }

          final kind = '${h['kind']}', desk = kind == 'desk';
          final needs = List<Map>.from(h['needs'] ?? const []), jobs = List<Map>.from(h['jobs'] ?? const []);
          final counts = List<Map>.from(h['counts'] ?? const []);
          final leads = (h['leads'] as num?)?.toInt() ?? 0, openCount = (h['openCount'] as num?)?.toInt() ?? 0;
          final callBack = leads > 0
              ? Item(
                  icon: 'phone',
                  tone: 'warning',
                  title: leads == 1 ? '1 person wants a call back' : '$leads people want a call back',
                  sub: 'Sent from the website',
                  onTap: () => open('/admin/jobs'))
              : null;
          List<Widget> needRows(String Function(Map n) tone) => [
                for (final n in needs)
                  Item(icon: '${n['icon']}', tone: tone(n), title: '${n['title']}', sub: '${n['sub'] ?? ''}', onTap: () => open('${n['href']}')),
              ];
          Widget jobRow(Map r) => JobItem(r, onTap: () => open('/admin/jobs/${r['id']}'));
          return [
            PageHeader(
              title: '${h['hello'] ?? 'Hello'}',
              tools: desk
                  ? const ['search', 'bell']
                  : h['canHandOver'] == true
                      ? const ['search', 'scan']
                      : const ['search', 'bell'],
              action: h['canCreate'] == true && !desk ? ZButton('New job', icon: 'plus', onPressed: () => open('/admin/jobs/new')) : null,
            ),
            if (kind == 'company') ...[
              HeroCard(
                label: 'Total money, all accounts and cash',
                amount: h['totals']?['total'] as num?,
                warn: h['totals']?['low'] as String?,
                note: '3 accounts and the cash box',
                onTap: () => open('/admin/money/where'),
              ),
              const Head('Needs you'),
              Items(children: [
                if (needs.isEmpty) const Item(icon: 'check', tone: 'success', title: 'Nothing is waiting for you'),
                ...needRows((n) => n['kind'] == 'issue' ? 'danger' : (n['kind'] == 'bank' ? '' : 'warning')),
              ]),
              if (h['seesJobs'] == true) ...[
                Head('Jobs now', link: 'See all', onLink: () => open('/admin/jobs')),
                if (jobs.isEmpty && callBack == null)
                  EmptyState(
                    icon: 'briefcase',
                    title: 'No jobs yet',
                    body: 'Walk-in jobs and online requests will show here.',
                    action: h['canCreate'] == true ? ZButton('New job', icon: 'plus', onPressed: () => open('/admin/jobs/new')) : null,
                  )
                else
                  Items(children: [
                    ?callBack,
                    for (final x in counts)
                      Item(icon: '${x['icon']}', tone: '${x['tone'] ?? ''}', title: '${x['title']}', sub: '${x['sub']}', onTap: () => open('${x['href']}')),
                    if (counts.isEmpty && openCount > 0)
                      Item(icon: 'briefcase', title: '$openCount open', sub: 'Nothing due this week', onTap: () => open('/admin/jobs')),
                  ]),
              ],
            ],
            if (desk) ...[
              _Tiles([
                (label: 'New job', icon: 'plus', main: true, onTap: () => open('/admin/jobs/new')),
                (label: 'Take payment', icon: 'wallet', main: false, onTap: () => open('/admin/jobs?owes=1')),
                if (h['canHandOver'] == true) (label: 'Hand over', icon: 'qr', main: false, onTap: () => open('/admin/scan')),
                if (h['findsCustomers'] == true) (label: 'Find customer', icon: 'user', main: false, onTap: () => open('/admin/customers')),
              ]),
              if (needs.isNotEmpty) ...[const Head('Needs you'), Items(children: needRows((_) => 'warning'))],
              Head('Waiting for you', link: 'See all', onLink: () => open('/admin/jobs')),
              Items(children: [
                ?callBack,
                for (final r in jobs) jobRow(r),
                if (jobs.isEmpty && callBack == null) const Item(icon: 'check', tone: 'success', title: 'Nobody is waiting'),
              ]),
              if (h['cashBox'] is num) ...[
                const Head('Cash box'),
                Items(children: [
                  Item(
                      icon: 'coins',
                      title: '${naira(h['cashBox'] as num)} in the box',
                      sub: 'Count it before you close',
                      onTap: () => open('/admin/money/cash')),
                ]),
              ],
            ],
            if (kind == 'work') ...[
              if (needs.isNotEmpty) ...[const Head('Needs you', top: 8), Items(children: needRows((_) => 'warning'))],
              if (h['seesJobs'] == true) ...[
                Head('To design and print', top: needs.isEmpty ? 8 : 22, link: 'See all', onLink: () => open('/admin/jobs')),
                Items(children: [
                  for (final r in jobs) jobRow(r),
                  if (jobs.isEmpty) const Item(icon: 'check', tone: 'success', title: 'Nothing to design or print'),
                ]),
              ],
            ],
            if (kind == 'system')
              Items(children: [
                Item(icon: 'device', title: 'System health', sub: 'Email, uploads and background jobs', onTap: () => open('/admin/system')),
                Item(icon: 'users', title: 'Staff and positions', sub: 'Who can sign in', onTap: () => open('/admin/users')),
                Item(icon: 'clock', title: 'Who did what', sub: 'Every change, with name and time', onTap: () => open('/admin/activity')),
              ]),
          ];
        },
      );
}

typedef _TileOf = ({String label, String icon, bool main, VoidCallback onTap});

/// The front desk's big buttons, two on a line.
class _Tiles extends StatelessWidget {
  const _Tiles(this.items);
  final List<_TileOf> items;

  Widget _tile(BuildContext context, _TileOf t) {
    final c = C.of(context);
    final bg = t.main ? (c.dark ? c.primary : c.hero) : c.card, fg = t.main ? (c.dark ? c.onPrimary : c.onHero) : c.fg;
    return ZCard(
      color: bg,
      onTap: t.onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 82),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          t.main ? IconCircle(t.icon, size: 42, bg: fg.withValues(alpha: .15), fg: fg) : IconCircle(t.icon, size: 42),
          const SizedBox(height: 14),
          Text(t.label, style: T.lg.copyWith(fontWeight: FontWeight.w600, letterSpacing: -.16, color: fg)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        for (var i = 0; i < items.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _tile(context, items[i])),
            const SizedBox(width: 12),
            Expanded(child: i + 1 < items.length ? _tile(context, items[i + 1]) : const SizedBox.shrink()),
          ]),
        ],
      ]);
}
