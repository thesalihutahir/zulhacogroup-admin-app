import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../main.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'page.dart';
import 'router.dart';

Future<Map<String, dynamic>> _load(BuildContext ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/money') as Map);

/// /admin/money (lib/money-page.js): the total first, then every money page this person may open, with what waits on it.
class MoneyPage extends StatelessWidget {
  const MoneyPage({super.key});
  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/money',
        load: _load,
        builder: (context, d, reload) {
          Future<void> go(String href) async {
            await openHref(context, href);
            await reload();
          }

          const add = '/admin/finance/expenses?new=1';
          final totals = d['totals'] as Map?, spend = d['canSpend'] == true;
          return [
            PageHeader(title: 'Money', action: spend ? ZButton('Add expense', icon: 'plus', onPressed: () => go(add)) : null),
            if (totals != null)
              HeroCard(
                label: 'Total money, all accounts and cash',
                amount: totals['total'] as num?,
                note: 'See where it is',
                onTap: () => go('/admin/money/where'),
                buttons: [if (spend) HeroButton('Add expense', icon: 'receipt', main: true, onTap: () => go(add))],
              ),
            Items(children: [
              for (final p in List<Map>.from(d['pages'] ?? const []))
                Item(
                  icon: '${p['icon']}',
                  title: '${p['label']}',
                  sub: '${p['sub'] ?? ''}',
                  tone: ((p['waiting'] as num?) ?? 0) > 0 ? 'warning' : null,
                  onTap: () => go('${p['href']}'),
                ),
            ]),
          ];
        },
      );
}

/// /admin/money/where: each account and the cash box, from the books.
class WhereMoneyIsPage extends StatelessWidget {
  const WhereMoneyIsPage({super.key});
  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/money/where',
        load: _load,
        builder: (context, d, reload) {
          final totals = d['totals'] as Map?;
          if (totals == null) {
            return const [PageHeader(title: 'Where the money is'), EmptyState(icon: 'lock', title: 'You cannot see this', body: 'Ask a director for access.')];
          }
          return [
            PageHeader(
              title: 'Where the money is',
              sub: 'Total ${naira(totals['total'] as num?)}',
              actions: [RoundButton('refresh', label: 'Refresh', filled: true, onTap: reload)],
            ),
            Items(children: [
              for (final p in List<Map>.from(totals['places'] ?? const []))
                Item(
                  icon: '${p['icon']}',
                  title: '${p['name']}',
                  sub: '${p['note'] ?? ''}',
                  value: naira(p['amount'] as num?),
                  onTap: p['href'] == null ? null : () => openHref(context, '${p['href']}'),
                ),
            ]),
            const Hint(
                'These are the amounts in our books. Match them with the bank statement and count the cash box to be sure they are right.'),
          ];
        },
      );
}
