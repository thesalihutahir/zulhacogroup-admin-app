import 'package:material_ui/material_ui.dart';

import '../ui/forms.dart';
import '../ui/kit.dart';
import 'records.dart';

// ───────────────────────────── Stock count ─────────────────────────────

class CountTab extends StatelessWidget {
  const CountTab({super.key, required this.stock, required this.counts, required this.x});
  final List<Map> stock, counts;
  final RecordsCtx x;

  Future<void> _start(BuildContext context) async {
    final f = RecordForm({'date': x.today, 'countedBy': '', 'checkedBy': '', 'notes': '', 'adjust': true});
    final counted = {for (final s in stock) '${s['id']}': TextEditingController(text: '${s['quantity']}')};
    await recordDrawer(context, x,
        title: 'Stock count',
        f: f,
        submit: 'Save the count',
        ready: () => f.s('countedBy').length >= 2,
        body: (ctx, set) {
          final c = C.of(ctx);
          return gapCol([
            Field(label: 'Date', child: ZDatePicker(value: '${f.v['date']}', onChanged: (v) => set(() => f.v['date'] = v))),
            Field(label: 'Counted by', required: true, child: ZInput(controller: f.t('countedBy'), onChanged: (_) => set(() {}))),
            Field(label: 'Checked by', child: ZInput(controller: f.t('checkedBy'))),
            gapCol([
              for (final s in stock)
                () {
                  final n = numOf(counted['${s['id']}']!.text), q = (s['quantity'] as num?) ?? 0;
                  final d = n - q;
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(12)),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${s['name']}', style: T.base.copyWith(fontWeight: FontWeight.w500, color: c.fg)),
                          Text('Books say $q ${s['unit'] ?? ''}${d != 0 ? ' · difference ${d > 0 ? '+' : ''}$d' : ''}', style: T.xs.copyWith(color: c.muted)),
                        ]),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 112,
                        child: ZInput(
                            controller: counted['${s['id']}'],
                            keyboard: const TextInputType.numberWithOptions(decimal: true),
                            onChanged: (_) => set(() {})),
                      ),
                    ]),
                  );
                }(),
            ], 8),
            ZCheckbox(value: f.v['adjust'] == true, label: 'Correct the stock levels to what was counted', onChanged: (v) => set(() => f.v['adjust'] = v)),
            Field(label: 'Notes', child: ZInput(controller: f.t('notes'), lines: 2)),
          ]);
        },
        run: (ctx) => recordsCall(ctx, 'stock.count', {
              'count': {
                'date': f.v['date'],
                'countedBy': f.s('countedBy'),
                'checkedBy': f.s('checkedBy'),
                'notes': f.s('notes'),
                'adjust': f.v['adjust'],
                'lines': [for (final s in stock) {'itemId': s['id'], 'counted': numOf(counted['${s['id']}']!.text)}],
              },
            }, done: 'Count saved.'));
    disposeLater(counted.values.toList());
  }

  Future<void> _view(BuildContext context, Map cnt) => showZDrawer<void>(context,
      title: 'Stock count, ${cnt['date']}',
      body: (ctx) {
        final c = C.of(ctx);
        return gapCol([
          Text(
              'Counted by ${cnt['countedBy']}${'${cnt['checkedBy'] ?? ''}'.isNotEmpty ? ', checked by ${cnt['checkedBy']}' : ''}. Value ${nn(cnt['value'])}.',
              style: T.sm.copyWith(color: c.fg)),
          DataCards<Map>(rows: List<Map>.from(cnt['lines'] ?? const []), columns: [
            (label: 'Item', cell: (l) => Text('${l['name'] ?? ''}')),
            (label: 'Books', cell: (l) => Text('${l['system'] ?? ''}')),
            (label: 'Counted', cell: (l) => Text('${l['counted'] ?? ''}')),
            (label: 'Value', cell: (l) => Text(nn(((l['counted'] ?? 0) as num) * ((l['unitCost'] ?? 0) as num)))),
          ]),
          if ('${cnt['notes'] ?? ''}'.isNotEmpty) Text('${cnt['notes']}', style: T.sm.copyWith(color: c.fg)),
        ]);
      });

  @override
  Widget build(BuildContext context) => gapCol([
        Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          mutedText(context,
              'Count everything in stock on 31 December (and any other time you want to check). The law asks for a signed year-end count where a company holds goods. Value is at the cost on each stock item.'),
          if (x.canEdit) ZButton('Start a count', icon: 'plus', size: 'sm', onPressed: stock.isEmpty ? null : () => _start(context)),
        ]),
        if (stock.isEmpty) mutedText(context, 'Add your stock items in Stock first.'),
        DataCards<Map>(
          rows: counts,
          empty: const EmptyState(icon: 'grid', title: 'No stock counts yet'),
          columns: [
            (label: 'Date', cell: (cnt) => LinkText('${cnt['date']}', onTap: () => _view(context, cnt))),
            (label: 'Counted by', cell: (cnt) => Text('${cnt['countedBy'] ?? ''}')),
            (label: 'Checked by', cell: (cnt) => Text('${cnt['checkedBy'] ?? ''}')),
            (label: 'Value', cell: (cnt) => Text(nn(cnt['value']))),
            (label: 'Differences', cell: (cnt) => Text('${List<Map>.from(cnt['lines'] ?? const []).where((l) => l['counted'] != l['system']).length}')),
          ],
        ),
      ]);
}
