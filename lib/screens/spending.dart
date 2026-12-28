// Expenses and what customers owe (ExpenseForm.jsx, ExpensesView.jsx and Owed to us on the website, approved 27 Dec 2026).
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/sound.dart';
import '../core/spend.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/paper_buttons.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'money_parts.dart';
import 'page.dart';
import 'router.dart';
import 'take_payment.dart' show ErrorBox, MoneyLines, moneyOf;

/// /admin/finance/expenses/new: how much, what for, and where the money came from. The books do the rest.
class AddExpensePage extends StatefulWidget {
  const AddExpensePage({super.key});
  @override
  State<AddExpensePage> createState() => _AddExpensePageState();
}

class _AddExpensePageState extends State<AddExpensePage> {
  final _amount = TextEditingController(), _what = TextEditingController();
  String _picked = '', _from = 'cash', _error = '';
  bool _adding = false, _busy = false;
  Map<String, String>? _bill;

  @override
  void dispose() {
    _amount.dispose();
    _what.dispose();
    super.dispose();
  }

  String get _kind => _picked.isNotEmpty ? _picked : guessSpend(_what.text);

  Future<void> _save() async {
    setState(() => (_busy = true, _error = ''));
    try {
      final r = await ApiScope.read(context).post('/api/admin/expenses', {
        'action': 'submit',
        'expense': {'amount': moneyOf(_amount.text), 'description': _what.text.trim(), 'category': _kind, 'paidFrom': _from, 'bill': _bill},
      });
      Sound.play('success');
      if (!mounted) return;
      toast(context, '${r['message'] ?? 'Saved.'}');
      Navigator.of(context).pushReplacement(routeFor('/admin/finance/expenses'));
    } catch (e) {
      Sound.play('error');
      if (mounted) setState(() => (_error = '$e', _busy = false));
    }
  }

  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/finance/expenses/new',
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/finance/add-expense') as Map),
        foot: (context, d, _) => FootBar([
          ZButton(_from.isEmpty ? 'Ask for approval' : 'Save expense',
              block: true,
              loading: _busy,
              onPressed: _adding || moneyOf(_amount.text) <= 0 || _what.text.trim().length < 3 || _kind.isEmpty ? null : _save),
        ]),
        builder: (context, d, _) {
          final limit = (d['limit'] as num?) ?? 0, always = List.from(d['always'] ?? const []), n = moneyOf(_amount.text);
          final waits = _from.isEmpty || _from == 'jaiz' || always.contains(_kind) || n > limit;
          final from = List<Map>.from(d['paidFrom'] ?? const []);
          const gap = SizedBox(height: 16);
          return [
            const PageHeader(title: 'Add an expense'),
            SoftFields(
              child: ZCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Field(label: 'Amount', child: AmountBox(controller: _amount, label: 'Amount', onChanged: () => setState(() {}))),
                  gap,
                  Field(label: 'What was it for?', child: ZInput(controller: _what, onChanged: (_) => setState(() {}))),
                  gap,
                  Field(
                    label: 'Type',
                    hint: _picked.isEmpty && _kind.isNotEmpty ? 'Chosen from what you typed' : null,
                    child: ZSelect(
                      title: 'Type',
                      placeholder: 'Choose the kind of spending',
                      value: _kind,
                      options: optsFrom(d['kinds']),
                      onChanged: (v) => setState(() => _picked = v),
                    ),
                  ),
                  gap,
                  Field(
                    label: 'Paid from',
                    child: ZSelect(
                      title: 'Paid from',
                      value: _from,
                      options: optsFrom(from),
                      icons: {for (final x in from) '${x['value']}': '${x['icon']}'},
                      onChanged: (v) => setState(() => _from = v),
                    ),
                  ),
                  gap,
                  BillDrop(value: _bill, onChanged: (v) => setState(() => _bill = v), onBusy: (v) => setState(() => _adding = v)),
                ]),
              ),
            ),
            Hint(
                _from.isEmpty
                    ? 'Nothing leaves until a director says yes.'
                    : _from == 'jaiz'
                        ? 'Money from Jaiz waits for both directors.'
                        : always.contains(_kind)
                            ? 'Equipment waits for both directors.'
                            : limit > 0
                                ? 'Above your spending limit of ${naira(limit)}, this waits for a director.'
                                : 'This waits for a director before it goes into the books.',
                icon: waits && n > 0 ? 'clock' : 'info'),
            if (_error.isNotEmpty) ErrorBox(_error),
          ];
        },
      );
}

/// /admin/finance/expenses: every expense, newest first. A row opens its details, the bill and what this person may do.
class ExpensesPage extends StatefulWidget {
  const ExpensesPage({super.key});
  @override
  State<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends State<ExpensesPage> {
  String _tab = '', _q = '';

  bool _in(Map r) => _tab.isEmpty || (_tab == 'mine' ? r['mine'] == true : r['state'] == _tab);

  Future<void> _open(Map r, Future<void> Function() reload) async {
    var from = 'transfer';
    final bill = r['bill'] as Map?;
    final done = await workDrawer<bool>(
      context,
      title: '${r['title']}',
      body: (ctx, w) => [
        BigFigure(naira(r['amount'] as num?)),
        MoneyLines(lineRows(r['lines'])),
        if (bill != null)
          ZButton('See the bill',
              icon: 'file', block: true, variant: BtnVariant.soft, onPressed: () => openFile(ctx, '${bill['id']}', '${bill['name'] ?? 'Bill'}')),
        if ('${r['needs'] ?? ''}'.isNotEmpty) Hint('${r['needs']}', icon: 'shield'),
        if (r['canPay'] == true)
          SoftFields(
            child: Field(
              label: 'Paid from',
              child: ZSelect(
                title: 'Paid from',
                value: from,
                options: const [(value: 'cash', label: 'Cash box'), (value: 'transfer', label: 'Moniepoint'), (value: 'jaiz', label: 'Jaiz Bank')],
                icons: const {'cash': 'coins', 'transfer': 'bank', 'jaiz': 'bank'},
                onChanged: (v) => w.set(() => from = v),
              ),
            ),
          ),
      ],
      foot: (ctx, w) {
        Future<void> act(String action, Map<String, dynamic> extra, String said) async {
          final ok = await w.hold(() => send(ctx, '/api/admin/expenses', {'action': action, 'id': r['id'], ...extra}, said));
          if (ok != null && ctx.mounted) Navigator.of(ctx).pop(true);
        }

        if (r['canApprove'] == true) {
          return [
            ZButton('Refuse',
                block: true,
                variant: BtnVariant.outline,
                onPressed: w.busy
                    ? null
                    : () async {
                        final note = await promptSheet(ctx, title: 'Refuse this expense?', label: 'Why', confirmLabel: 'Refuse');
                        if ((note ?? '').isNotEmpty && ctx.mounted) await act('reject', {'note': note}, 'Refused.');
                      }),
            ZButton('Approve', block: true, loading: w.busy, onPressed: () => act('approve', const {}, 'Approved.')),
          ];
        }
        if (r['canPay'] == true) {
          return [ZButton('Mark as paid', block: true, loading: w.busy, onPressed: () => act('paid', {'method': from}, 'Marked as paid.'))];
        }
        if (r['canWithdraw'] == true) {
          return [
            ZButton('Take it back', block: true, variant: BtnVariant.outline, loading: w.busy, onPressed: () => act('delete', const {}, 'Taken back.')),
          ];
        }
        return null;
      },
    );
    if (done == true) await reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/finance/expenses',
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/finance/expenses') as Map),
        builder: (context, d, reload) {
          final rows = List<Map>.from(d['rows'] ?? const []), q = _q.trim().toLowerCase();
          final shown = [for (final r in rows) if (_in(r) && '${r['title']} ${r['sub']}'.toLowerCase().contains(q)) r];
          int n(String s) => rows.where((r) => r['state'] == s).length;
          return [
            PageHeader(title: 'Expenses', actions: [
              ZButton('Add expense', icon: 'plus', onPressed: () async {
                await openHref(context, '/admin/finance/expenses/new');
                await reload();
              }),
            ]),
            ZSearchField(pill: true, hint: 'Search expenses', onChanged: (v) => setState(() => _q = v)),
            Segmented(
              items: const [('', 'All'), ('pending', 'Waiting'), ('approved', 'To pay'), ('mine', 'Mine')],
              badges: {'pending': n('pending'), 'approved': n('approved')},
              current: _tab,
              onChanged: (v) => setState(() => _tab = v),
            ),
            if (shown.isEmpty)
              rows.isEmpty
                  ? const EmptyState(icon: 'receipt', title: 'No expenses yet', body: 'Add one each time money is spent.')
                  : const EmptyState(icon: 'receipt', title: 'Nothing here', body: 'Try another name or filter.')
            else
              Items(key: ValueKey(_tab), children: [
                for (final r in shown)
                  Item(
                    icon: '${r['icon']}',
                    title: '${r['title']}',
                    sub: '${r['sub']}',
                    value: naira(r['amount'] as num?),
                    status: '${r['status']}',
                    statusTone: '${r['tone']}',
                    onTap: () => _open(r, reload),
                  ),
              ]),
          ];
        },
      );
}

/// /admin/finance/invoices: who owes us and how much.
class OwedPage extends StatelessWidget {
  const OwedPage({super.key});
  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/finance/invoices',
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/finance/owed') as Map),
        builder: (context, d, reload) {
          final rows = List<Map>.from(d['rows'] ?? const []), n = rows.length;
          return [
            PageHeader(title: 'Owed to us', actions: [if (n > 0) paperRound(context, title: 'Owed to us', href: '/api/papers/list/owed')]),
            HeroCard(label: n == 1 ? '1 customer owes' : '$n customers owe', amount: d['total'] as num?),
            if (rows.isEmpty)
              const EmptyState(icon: 'success', title: 'Nobody owes us', body: 'Everyone has paid for what they ordered.')
            else
              Items(children: [
                for (final r in rows)
                  Item(
                    icon: 'user',
                    title: '${r['name']}',
                    sub: r['late'] == true ? '${r['sub']}, past the date to pay' : '${r['sub']}',
                    value: naira(r['owed'] as num?),
                    onTap: () async {
                      await openHref(context, '${r['href']}');
                      await reload();
                    },
                  ),
              ]),
            moreItem(context,
                icon: 'folder', title: 'Every invoice', sub: 'Paid and unpaid, with receipts', onTap: () => openHref(context, '/admin/finance/invoices?view=all')),
          ];
        },
      );
}
