import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../main.dart';
import '../ui/paper_buttons.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'money_parts.dart';
import 'page.dart';
import 'router.dart';
import 'take_payment.dart' show MoneyLines;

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

          const add = '/admin/finance/expenses/new', out = '/admin/money/send';
          final totals = d['totals'] as Map?, spend = d['canSpend'] == true, canSend = d['canSend'] == true;
          return [
            PageHeader(title: 'Money', actions: [
              RoundButton('refresh', label: 'Refresh', filled: true, onTap: reload),
              if (spend) ZButton('Add expense', icon: 'plus', onPressed: () => go(add)),
            ]),
            if (totals != null)
              HeroCard(
                label: 'Total money, all accounts and cash',
                amount: totals['total'] as num?,
                warn: totals['low'] as String?,
                note: 'See where it is',
                onTap: () => go('/admin/money/where'),
                buttons: [
                  if (canSend) HeroButton('Send money', icon: 'arrow-out', main: true, onTap: () => go(out)),
                  if (spend) HeroButton('Add expense', icon: 'receipt', main: !canSend, onTap: () => go(add)),
                ],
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

/// /admin/money/where: every account and the cash box from our books, and Paystack checked against its own figure.
class WhereMoneyIsPage extends StatelessWidget {
  const WhereMoneyIsPage({super.key});
  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/money/where',
        gap: 0,
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/money/where') as Map),
        builder: (context, d, reload) {
          final x = d['compare'] as Map?, diff = (x?['diff'] as num?) ?? 0;
          return [
            PageHeader(
              title: 'Where the money is',
              sub: 'Total ${naira(d['total'] as num?)}',
              actions: [RoundButton('refresh', label: 'Refresh', filled: true, onTap: reload)],
            ),
            Items(children: [
              for (final p in List<Map>.from(d['places'] ?? const []))
                Item(
                  icon: '${p['icon']}',
                  title: '${p['name']}',
                  sub: '${p['note'] ?? ''}',
                  value: naira(p['amount'] as num?),
                  onTap: p['href'] == null ? null : () => openHref(context, '${p['href']}'),
                ),
            ]),
            if (x != null) ...[
              const Head('Our books and the bank'),
              if (x['error'] != null)
                WarnCard('${x['error']}')
              else
                linesCard(MoneyLines([
                  ('Paystack says', naira(x['amount'] as num?), false),
                  ('Our books say', naira(x['ours'] as num?), false),
                  if (((x['moving'] as num?) ?? 0) != 0) ('On its way out', naira(x['moving'] as num?), false),
                  ('Difference', StatusPill(diff == 0 ? 'None' : naira(diff.abs()), tone: diff == 0 ? 'success' : 'warning'), false),
                ])),
            ],
            const SizedBox(height: 16),
            Hint(diff != 0
                ? 'Paystack may still be working on a payment or a payout. Open Paystack to see what is waiting.'
                : 'Only Paystack can report its balance by itself today. Moniepoint and Jaiz show what our books say, checked against the bank statement.'),
          ];
        },
      );
}

/// /admin/money/account/ID: one bank account, its balance in our books, and what went in and out of it.
class AccountPage extends StatelessWidget {
  const AccountPage({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/money/account',
        gap: 0,
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/money/account', {'id': id}) as Map),
        builder: (context, d, reload) {
          final rows = List<Map>.from(d['rows'] ?? const []), match = d['match'] as String?;
          return [
            PageHeader(title: '${d['name']}', sub: d['sub'] as String?),
            HeroCard(label: 'Balance in our books', amount: d['balance'] as num?, note: '${d['note'] ?? ''}', buttons: [
              if (match != null)
                HeroButton('Match with the bank', main: true, onTap: () async {
                  await openHref(context, match);
                  await reload();
                }),
            ]),
            const Head('Money in and out'),
            if (rows.isEmpty)
              const EmptyState(icon: 'bank', title: 'Nothing yet', body: 'Money that goes through this account shows here.')
            else
              Items(children: [
                for (final r in rows) Item(icon: '${r['icon']}', title: '${r['name']}', sub: '${r['when']}', value: '${r['text']}'),
              ]),
            if (d['more'] == true)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
                child: Text('These are the latest. Transactions has the rest.', style: T.sm.copyWith(color: C.of(context).muted)),
              ),
          ];
        },
      );
}

/// The rows that fit a search and a filter (lib/core/money-view.js findRows).
List<Map> findRows(List<Map> rows, {String kind = '', String q = ''}) {
  final t = q.trim().toLowerCase();
  final digits = RegExp(r'^[₦\d,.\s]+$').hasMatch(t) ? t.replaceAll(RegExp(r'[^\d.]'), '') : '';
  String plain(num n) => n == n.truncate() ? '${n.truncate()}' : '$n';
  return [
    for (final r in rows)
      if ((kind.isEmpty || r['kind'] == kind) &&
          (t.isEmpty ||
              '${r['name']} ${r['account']} ${r['ref']}'.toLowerCase().contains(t) ||
              (digits.isNotEmpty && plain(((r['amount'] as num?) ?? 0).abs()).startsWith(digits))))
        r,
  ];
}

/// /admin/money/transactions: every payment in and out, by day.
class TransactionsPage extends StatefulWidget {
  const TransactionsPage({super.key});
  @override
  State<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends State<TransactionsPage> {
  String _q = '', _kind = '';
  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/money/transactions',
        gap: 0,
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/money/transactions') as Map),
        builder: (context, d, _) {
          final days = List<Map>.from(d['days'] ?? const []), more = d['more'] == true;
          final shown = [
            for (final x in days) (day: '${x['day']}', rows: findRows(List<Map>.from(x['rows'] ?? const []), kind: _kind, q: _q)),
          ].where((x) => x.rows.isNotEmpty).toList();
          return [
            PageHeader(title: 'Transactions', actions: [
              if (days.isNotEmpty)
                paperRound(
                  context,
                  title: 'Transactions',
                  href: '${Uri(path: '/api/papers/list/transactions', queryParameters: {'kind': _kind, 'q': _q})}',
                  csv: '${Uri(path: '/api/admin/transactions', queryParameters: {'kind': _kind, 'q': _q})}',
                ),
            ]),
            ZSearchField(pill: true, hint: 'Name, amount or reference', onChanged: (v) => setState(() => _q = v)),
            const SizedBox(height: 12),
            Segmented(
              items: const [('', 'All'), ('in', 'Money in'), ('out', 'Money out'), ('move', 'Between accounts')],
              current: _kind,
              onChanged: (v) => setState(() => _kind = v),
            ),
            for (final x in shown) ...[
              Head(x.day),
              Items(children: [
                for (final r in x.rows)
                  Item(
                    icon: '${r['icon']}',
                    title: '${r['name']}',
                    sub: '${r['ref'] ?? ''}'.isEmpty ? '${r['account']}' : '${r['account']}, ${r['ref']}',
                    value: '${r['text']}',
                    status: '${r['status'] ?? ''}',
                    statusTone: '${r['tone'] ?? 'neutral'}',
                  ),
              ]),
            ],
            if (shown.isEmpty) ...[
              const SizedBox(height: 12),
              days.isEmpty
                  ? const EmptyState(icon: 'list', title: 'No money in or out yet', body: 'Every payment in and out shows here.')
                  : const EmptyState(icon: 'list', title: 'Nothing found', body: 'Try another name, amount or reference.'),
            ],
            if (more || d['canPost'] == true) ...[
              const SizedBox(height: 12),
              moreItem(context,
                  icon: 'folder',
                  title: 'Full ledger',
                  sub: more ? 'Older entries, and both sides of each one' : 'Both sides of every entry, for the accountant',
                  onTap: () => openHref(context, '/admin/finance/ledger')),
            ],
          ];
        },
      );
}
