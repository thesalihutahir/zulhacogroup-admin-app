import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'page.dart';

/// /admin/targets: each division's monthly goals against what was achieved.
class TargetsPage extends StatefulWidget {
  const TargetsPage({super.key, this.month});
  final String? month;
  @override
  State<TargetsPage> createState() => _TargetsPageState();
}

class _TargetsPageState extends State<TargetsPage> {
  final _page = GlobalKey<DataPageState>();
  late String? _month = widget.month;

  Future<void> _edit(Map d, Map card) async {
    final metrics = List<Map>.from(d['metrics'] ?? const []);
    final targets = Map.from(card['targets'] ?? const {});
    final f = {
      for (final m in metrics) '${m['key']}': TextEditingController(text: targets[m['key']] == null ? '' : '${targets[m['key']]}'),
    };
    final busy = ValueNotifier(false);
    Future<void> save(BuildContext ctx) async {
      busy.value = true;
      final ok = await act(
        ctx,
        () => ApiScope.read(ctx).post('/api/admin/targets', {
          'division': card['slug'],
          'month': d['month'],
          'metrics': {
            for (final e in f.entries) e.key: e.value.text.trim().isEmpty ? null : num.tryParse(e.value.text.replaceAll(',', '')),
          },
        }),
        done: 'Targets saved.',
      );
      busy.value = false;
      if (ok && ctx.mounted) Navigator.of(ctx).pop(true);
    }

    final saved = await showZDrawer<bool>(
      context,
      title: '${card['name']}: targets',
      body: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Leave a field empty for no target. For response time, the target is the maximum average in minutes.',
            style: T.sm.copyWith(color: C.of(ctx).muted),
          ),
          for (final m in metrics) ...[
            const SizedBox(height: 16),
            Field(
              label: '${m['label']}',
              child: ZInput(controller: f['${m['key']}'], keyboard: const TextInputType.numberWithOptions(decimal: true)),
            ),
          ],
        ],
      ),
      footer: (ctx) => [
        ZButton('Cancel', size: 'sm', variant: BtnVariant.outline, onPressed: () => Navigator.of(ctx).pop()),
        ListenableBuilder(
          listenable: busy,
          builder: (_, _) => ZButton('Save targets', size: 'sm', loading: busy.value, onPressed: () => save(ctx)),
        ),
      ],
    );
    for (final x in f.values) {
      x.dispose();
    }
    busy.dispose();
    if (saved == true) _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
    key: _page,
    path: '/admin/targets',
    load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/targets', {'month': ?_month}) as Map),
    builder: (context, d, reload) {
      final cards = List<Map>.from(d['cards'] ?? const []);
      return [
        const PageTitle('Targets', sub: 'Monthly goals for each division, against what was actually achieved.'),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: ZSelect(
                  value: '${d['month']}',
                  title: 'Month',
                  options: optsFrom(d['months']),
                  onChanged: (m) {
                    setState(() => _month = m);
                    reload();
                  },
                ),
              ),
            ),
            for (final card in cards) ...[
              const SizedBox(height: 20),
              World(
                division: '${card['slug']}',
                child: Builder(builder: (context) => _card(context, C.of(context), d, card)),
              ),
            ],
          ],
        ),
      ];
    },
  );

  Widget _card(BuildContext context, C c, Map d, Map card) {
    final primary = c.primary;
    return ZCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 32,
                      height: 4,
                      decoration: BoxDecoration(color: primary, borderRadius: BorderRadius.circular(99)),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${card['name']}',
                      style: T.lg.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.48, height: 1.1, color: c.ink),
                    ),
                  ],
                ),
              ),
              if (d['canManage'] == true) ZButton('Set targets', size: 'sm', variant: BtnVariant.soft, onPressed: () => _edit(d, card)),
            ],
          ),
          const SizedBox(height: 16),
          for (final (i, r) in List<Map>.from(card['rows'] ?? const []).indexed) ...[
            if (i > 0) const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text('${r['label']}', style: T.sm.copyWith(color: c.ink)),
                ),
                const SizedBox(width: 12),
                Text('${r['value']}', style: T.sm.copyWith(color: c.muted)),
              ],
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: Container(
                height: 8,
                color: c.panel,
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: (((r['progress'] as num?) ?? 0) / 100).clamp(0, 1).toDouble(),
                  child: Container(
                    decoration: BoxDecoration(
                      color: r['progress'] == null ? null : (r['done'] == true ? c.successSolid : primary),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
