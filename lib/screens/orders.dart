import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import 'order_detail.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});
  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  static const _filters = {'active': 'In progress', 'ready': 'Ready', 'overdue': 'Past due', 'all': 'All'};
  String _f = 'active';

  bool _match(Map o) {
    final active = !['completed', 'cancelled'].contains(o['status']);
    final today = lagos(DateTime.now().millisecondsSinceEpoch).toIso8601String().substring(0, 10);
    return switch (_f) {
      'active' => active,
      'ready' => o['status'] == 'ready',
      'overdue' => active && o['dueDate'] != null && (o['dueDate'] as String).compareTo(today) < 0,
      _ => true,
    };
  }

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.read(context);
    final labels = Map<String, dynamic>.from(api.me?['labels']?['order'] ?? {});
    return Scaffold(
      appBar: AppBar(title: const Text('Orders')),
      body: Column(children: [
        SizedBox(
          height: 52,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 8, 16, 4), children: [
            for (final e in _filters.entries)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(label: Text(e.value), selected: _f == e.key, onSelected: (_) => setState(() => _f = e.key)),
              ),
          ]),
        ),
        Expanded(
          child: Loader<List<Map>>(
            load: () async => List<Map>.from((await api.get('/api/app/orders'))['items'] ?? []),
            builder: (context, all, reload) {
              final rows = all.where(_match).toList();
              if (rows.isEmpty) return ListView(children: const [Empty('No orders here.', icon: Icons.work_outline)]);
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                itemCount: rows.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final o = rows[i];
                  final total = (o['total'] as num?) ?? 0, paid = (o['paid'] as num?) ?? 0;
                  return JobRow(
                    ref: o['ref'] ?? '',
                    title: o['name'] ?? '',
                    sub: [
                      o['divisionLabel'],
                      if (o['dueDate'] != null) 'Due ${fmtIsoDate(o['dueDate'])}',
                      if (total > paid) '${naira(total - paid)} to pay' else if (total > 0) 'Paid',
                    ].where((x) => (x ?? '') != '').join(' · '),
                    status: labels[o['status']]?.toString() ?? humanize(o['status']),
                    tone: orderTone(o['status']),
                    trailing: total > 0 ? naira(total) : null,
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => OrderDetailScreen(id: o['id'])));
                      reload();
                    },
                  );
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}
