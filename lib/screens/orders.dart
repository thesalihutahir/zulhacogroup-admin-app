import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'page.dart';
import 'router.dart';

/// /admin/orders, as on the website (OrdersView.jsx): search, division, Show completed, then List, Board or Calendar.
/// Data: GET /api/app/orders (the same rows as the website page).
class OrdersPage extends StatefulWidget {
  const OrdersPage({super.key, this.division});
  final String? division;
  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  late String _division = widget.division ?? '';
  String _q = '', _view = 'list';
  bool _showDone = false;
  final _page = GlobalKey<DataPageState>();

  bool _match(Map r) =>
      (_showDone || !const ['completed', 'cancelled'].contains(r['status'])) &&
      (_division.isEmpty || r['division'] == _division) &&
      (_q.isEmpty || '${r['ref']} ${r['name']}'.toLowerCase().contains(_q.toLowerCase()));

  num _balance(Map r) => ((r['total'] as num?) ?? 0) - ((r['paid'] as num?) ?? 0);

  Future<void> _move(String id, String title, String to, String toLabel) async {
    final note = TextEditingController();
    var notify = true;
    final ok = await showZSheet<bool>(
      context,
      title: 'Change order status',
      body: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Move $title to $toLabel?', style: T.base.copyWith(color: C.of(ctx).fg)),
          const SizedBox(height: 16),
          Field(label: 'Note for the customer (optional)', child: ZInput(controller: note)),
          const SizedBox(height: 16),
          ZSwitch(value: notify, label: 'Email the customer', onChanged: (v) => set(() => notify = v)),
        ]),
      ),
      footer: (ctx) => [
        ZButton('Cancel', size: 'sm', variant: BtnVariant.outline, onPressed: () => Navigator.of(ctx).pop(false)),
        ZButton('Move', size: 'sm', onPressed: () => Navigator.of(ctx).pop(true)),
      ],
    );
    if (ok != true || !mounted) return;
    final api = ApiScope.read(context);
    if (await act(context,
        () => api.post('/api/admin/orders/$id', {'action': 'status', 'status': to, 'note': note.text.trim(), 'notify': notify}),
        done: 'Status updated.')) {
      _page.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    return DataPage(
      key: _page,
      path: '/admin/orders',
      load: (_) async => Map<String, dynamic>.from(await api.get('/api/app/orders') as Map),
      builder: (context, d, reload) {
        final all = List<Map>.from(d['items'] ?? const []);
        final rows = all.where(_match).toList();
        final labels = Map<String, dynamic>.from(d['statusLabels'] ?? const {});
        final divisions = optsFrom(d['divisions']);
        final present = {for (final r in all) '${r['division']}'}.toList();
        final boardDiv = _division.isNotEmpty ? _division : (present.isNotEmpty ? present.first : 'prints');
        final board = Map<String, dynamic>.from(d['board'] ?? const {});
        final cols = [
          for (final c in List<Map>.from(board[boardDiv] ?? board['core'] ?? const [])) (value: '${c['id']}', label: '${c['label']}'),
        ];
        String label(String? s) => '${labels[s] ?? humanize(s)}';
        return [
          const PageTitle('Orders'),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ZSearchField(hint: 'Search order or customer…', onChanged: (v) => setState(() => _q = v.trim())),
            const SizedBox(height: 12),
            ZSelect(
                value: _division,
                options: [(value: '', label: 'All divisions'), ...divisions],
                placeholder: 'All divisions',
                title: 'Division',
                onChanged: (v) => setState(() => _division = v)),
            const SizedBox(height: 12),
            ZSwitch(value: _showDone, label: 'Show completed', onChanged: (v) => setState(() => _showDone = v)),
          ]),
          Align(
            alignment: Alignment.centerLeft,
            child: Segmented(
                items: const [('list', 'List'), ('board', 'Board'), ('calendar', 'Calendar')],
                current: _view,
                onChanged: (v) => setState(() => _view = v)),
          ),
          if (_view == 'list')
            DataCards<Map>(
              rows: rows,
              empty: const EmptyState(icon: 'box', title: 'No orders'),
              columns: [
                (label: 'Order', cell: (r) => LinkText('${r['ref']}', onTap: () => openHref(context, '/admin/orders/${r['id']}'))),
                (label: 'Customer', cell: (r) => Text('${r['name'] ?? ''}')),
                (label: 'Division', cell: (r) => Text('${r['divisionLabel'] ?? ''}')),
                (label: 'Status', cell: (r) => StatusPill(label(r['status']), tone: orderTone(r['status']))),
                (label: 'Total', cell: (r) => Text(naira(r['total'] as num?))),
                (label: 'Balance', cell: (r) => Text(naira(_balance(r)))),
                (label: 'Due', cell: (r) => Text((r['dueDate'] ?? '') == '' ? '–' : '${r['dueDate']}')),
              ],
            ),
          if (_view == 'board')
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (_division.isEmpty && present.length > 1)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                      'Showing ${divisions.where((x) => x.value == boardDiv).firstOrNull?.label ?? boardDiv}. Choose a division above to switch.',
                      style: T.sm.copyWith(color: C.of(context).muted)),
                ),
              ZBoard(
                columns: cols,
                items: [
                  for (final r in rows.where((r) => r['division'] == boardDiv))
                    (
                      id: '${r['id']}',
                      col: '${r['status']}',
                      title: '${r['ref']}',
                      subtitle: '${r['name']}${(r['dueDate'] ?? '') != '' ? ' · due ${r['dueDate']}' : ''}',
                      badge: _balance(r) > 0 ? (tone: 'neutral', text: 'Balance ${naira(_balance(r))}') : null,
                    ),
                ],
                onOpen: (i) => openHref(context, '/admin/orders/${i.id}'),
                onMove: (i, to) => _move(i.id, i.title, to, label(to)),
              ),
            ]),
          if (_view == 'calendar') DueCalendar(orders: rows, label: label),
        ];
      },
    );
  }
}

/// Calendar of due dates (OrdersView.jsx Calendar): month with arrows, Mon-first grid, dots in each division's colour,
/// today outlined; a day with orders opens the list of them.
class DueCalendar extends StatefulWidget {
  const DueCalendar({super.key, required this.orders, required this.label});
  final List<Map> orders;
  final String Function(String?) label;
  @override
  State<DueCalendar> createState() => _DueCalendarState();
}

class _DueCalendarState extends State<DueCalendar> {
  static const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  late DateTime _m = DateTime(DateTime.now().year, DateTime.now().month);

  String _key(int d) => '${_m.year}-${'${_m.month}'.padLeft(2, '0')}-${'$d'.padLeft(2, '0')}';
  List<Map> _on(int d) => widget.orders.where((o) => o['dueDate'] == _key(d)).toList();

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final now = DateTime.now();
    final todayKey = '${now.year}-${'${now.month}'.padLeft(2, '0')}-${'${now.day}'.padLeft(2, '0')}';
    final lead = (DateTime(_m.year, _m.month, 1).weekday + 6) % 7;
    final days = DateTime(_m.year, _m.month + 1, 0).day;
    return ZCard(
      padding: const EdgeInsets.all(16),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(children: [
            RoundButton('left', label: 'Previous month', onTap: () => setState(() => _m = DateTime(_m.year, _m.month - 1))),
            Expanded(child: Text('${_months[_m.month - 1]} ${_m.year}', textAlign: TextAlign.center, style: T.lg.copyWith(color: c.fg))),
            RoundButton('right', label: 'Next month', onTap: () => setState(() => _m = DateTime(_m.year, _m.month + 1))),
          ]),
        ),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
          childAspectRatio: 1.6,
          children: [
            for (final d in const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'])
              Center(child: Text(d, style: T.xs.copyWith(color: c.muted))),
          ],
        ),
        LayoutBuilder(builder: (context, box) {
          final w = (box.maxWidth - 6 * 4) / 7;
          return Wrap(spacing: 4, runSpacing: 4, children: [
            for (var i = 0; i < lead; i++) SizedBox(width: w, height: 56),
            for (var d = 1; d <= days; d++)
              Builder(builder: (context) {
                final list = _on(d);
                return SizedBox(
                  width: w,
                  child: Material(
                    color: list.isNotEmpty ? c.panel.withValues(alpha: .7) : Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: _key(d) == todayKey ? BorderSide(color: c.link) : BorderSide.none,
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: list.isEmpty ? null : () => _day(d, list),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 56),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Text('$d', style: T.sm.copyWith(color: c.fg)),
                            const SizedBox(height: 4),
                            Wrap(alignment: WrapAlignment.center, spacing: 2, runSpacing: 2, children: [
                              for (final o in list.take(4))
                                Container(width: 8, height: 8, decoration: BoxDecoration(color: worldPrimary(o['division'], c.dark), shape: BoxShape.circle)),
                            ]),
                          ]),
                        ),
                      ),
                    ),
                  ),
                );
              }),
          ]);
        }),
      ]),
    );
  }

  void _day(int d, List<Map> list) => showZDrawer(context, title: 'Due $d ${_months[_m.month - 1]}', body: (ctx) {
        final c = C.of(ctx);
        return Column(children: [
          for (final o in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Material(
                color: c.panel.withValues(alpha: .6),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    openHref(context, '/admin/orders/${o['id']}');
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${o['ref']}', style: T.base.copyWith(color: c.fg)),
                          Text('${o['name']} · ${o['divisionLabel']}', style: T.sm.copyWith(color: c.muted)),
                        ]),
                      ),
                      const SizedBox(width: 12),
                      StatusPill(widget.label(o['status']), tone: orderTone(o['status']), dot: false),
                    ]),
                  ),
                ),
              ),
            ),
        ]);
      });
}
