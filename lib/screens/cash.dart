import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/sound.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'page.dart';
import 'router.dart';
import 'take_payment.dart' show ErrorBox, moneyOf, moneyText;

/// Count the cash box (approved 27 Dec 2026): what the books say, what is in the box, and why they differ.
/// Data: GET /api/app/cash; saves POST /api/admin/cash-count.
class CashCountPage extends StatefulWidget {
  const CashCountPage({super.key});
  @override
  State<CashCountPage> createState() => _CashCountPageState();
}

class _CashCountPageState extends State<CashCountPage> {
  final _counted = TextEditingController(), _reason = TextEditingController();
  bool _busy = false;
  String _error = '';

  @override
  void dispose() {
    _counted.dispose();
    _reason.dispose();
    super.dispose();
  }

  static num _books(Map d) => (d['books'] as num?) ?? 0;
  num _diff(Map d) => ((moneyOf(_counted.text) - _books(d)) * 100).round() / 100;

  Future<void> _save(num diff, Future<void> Function() reload) async {
    setState(() => (_busy = true, _error = ''));
    try {
      final r = await ApiScope.read(context)
          .post('/api/admin/cash-count', {'counted': moneyOf(_counted.text), 'reason': diff == 0 ? '' : _reason.text.trim()}) as Map;
      Sound.play('success');
      if (!mounted) return;
      final says = '${r['says'] ?? ''}';
      toast(context, says.isEmpty ? 'Count saved. It matches.' : 'Count saved, $says. Finance has been told.');
      _counted.clear();
      _reason.clear();
      await reload();
    } catch (e) {
      Sound.play('error');
      if (mounted) setState(() => _error = '$e');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _sort(Map x, Future<void> Function() reload) async {
    final answer = await promptSheet(context,
        title: 'What was the difference?',
        label: 'What happened',
        message: 'Your answer stays with the count. Record any missing payment or spending in the usual place.',
        confirmLabel: 'Save');
    if ((answer ?? '').isEmpty || !mounted) return;
    try {
      await ApiScope.read(context).post('/api/admin/cash-count', {'action': 'sorted', 'id': x['id'], 'answer': answer});
      Sound.play('success');
      await reload();
    } catch (e) {
      Sound.play('error');
      if (mounted) toast(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/money/cash',
        gap: 0,
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/cash') as Map),
        foot: (context, d, reload) {
          final diff = _diff(d);
          return FootBar([
            ZButton('Save count',
                block: true,
                loading: _busy,
                onPressed: _busy || _counted.text.isEmpty || (diff != 0 && _reason.text.trim().length < 3) ? null : () => _save(diff, reload)),
          ]);
        },
        builder: (context, d, reload) {
          final c = C.of(context), books = _books(d), checks = d['checks'] == true;
          final typed = _counted.text.isNotEmpty, diff = _diff(d);
          final counts = List<Map>.from(d['counts'] ?? const []);
          final big = T.title.copyWith(fontSize: 28, height: 1.2, letterSpacing: -.56, color: c.fg, fontFeatures: T.tabular);
          return [
            const PageHeader(title: 'Count the cash box'),
            SoftFields(
              child: ZCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(child: Text('Our books say', style: T.base.copyWith(color: c.muted))),
                    const SizedBox(width: 16),
                    Text(naira(books), style: T.lg.copyWith(fontWeight: FontWeight.w600, color: c.fg, fontFeatures: T.tabular)),
                  ]),
                  const SizedBox(height: 16),
                  Field(
                    label: 'Cash you counted',
                    child: Semantics(
                      label: 'Cash you counted',
                      child: Builder(builder: (context) => TextField(
                        controller: _counted,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (v) {
                          final t = moneyText(v);
                          if (t != v) _counted.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
                          setState(() => _error = '');
                        },
                        style: big,
                        decoration: bigNairaDecoration(context, big),
                      )),
                    ),
                  ),
                  if (typed && diff != 0) ...[
                    const SizedBox(height: 16),
                    Field(label: 'Why is it different?', child: ZInput(controller: _reason, onChanged: (_) => setState(() => _error = ''))),
                  ],
                ]),
              ),
            ),
            if (typed)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Semantics(
                  liveRegion: true,
                  child: diff == 0
                      ? const Hint('It matches the books.', icon: 'check')
                      : Hint(
                          '${naira(diff.abs())} ${diff < 0 ? 'short' : 'over'}. This goes to Finance to look at. Your count is saved either way.',
                          icon: 'alert'),
                ),
              ),
            if (_error.isNotEmpty) ...[const SizedBox(height: 12), ErrorBox(_error)],
            if (counts.isNotEmpty) ...[
              Head(checks ? 'Last counts' : 'Your last counts'),
              Items(children: [
                for (final x in counts)
                  if (x['canSort'] == true)
                    Item(
                      icon: 'coins',
                      tone: 'warning',
                      title: '${naira(x['counted'] as num)}, ${x['status']}',
                      sub: '${x['sub'] ?? ''}',
                      trail: ZButton('Sort it', size: 'sm', variant: BtnVariant.soft, onPressed: () => _sort(x, reload)),
                    )
                  else
                    Item(
                      icon: 'coins',
                      tone: x['tone'] == 'warning' ? 'warning' : '',
                      title: naira(x['counted'] as num),
                      sub: '${x['sub'] ?? ''}',
                      status: '${x['status'] ?? ''}',
                      statusTone: '${x['tone'] ?? 'neutral'}',
                    ),
              ]),
            ],
            if (checks) ...[
              const SizedBox(height: 12),
              Items(children: [
                Item(
                  icon: 'bank',
                  title: 'Move or spend cash',
                  sub: 'Take cash to the bank, or pay for something small',
                  onTap: () async {
                    await openHref(context, '/admin/finance/records?tab=cash');
                    await reload();
                  },
                ),
              ]),
            ],
          ];
        },
      );
}
