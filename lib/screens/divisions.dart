import 'package:material_ui/material_ui.dart';

import '../core/sound.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'page.dart';

const _icon = {'prints': 'printer', 'multimedia': 'film', 'apparel': 'shirt', 'aid': 'heart'};

/// /admin/settings/divisions: one switch per division on the customers' request form. Each saves at once.
class RequestFormPage extends StatefulWidget {
  const RequestFormPage({super.key});
  @override
  State<RequestFormPage> createState() => _RequestFormPageState();
}

class _RequestFormPageState extends State<RequestFormPage> {
  final _set = <String, bool>{}; // what this person just switched, before the page loads again
  bool _busy = false;

  Future<void> _flip(String id, bool on, Future<void> Function() reload) async {
    setState(() => (_busy = true, _set[id] = on));
    try {
      await ApiScope.read(context).post('/api/admin/settings/divisions', {'division': id, 'on': on});
      Sound.play('tap');
      await reload();
    } catch (e) {
      Sound.play('error');
      if (mounted) toast(context, '$e', error: true);
    }
    if (mounted) setState(() => (_busy = false, _set.remove(id)));
  }

  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/settings/divisions',
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/admin/settings/divisions') as Map),
        builder: (context, d, reload) {
          final list = List<Map>.from(d['divisions'] ?? const []);
          bool on(Map x) => _set['${x['id']}'] ?? x['on'] == true;
          final none = !list.any(on);
          return [
            const PageHeader(title: 'Request form', sub: 'Choose the divisions customers can send a request to.'),
            Items(children: [
              for (final x in list)
                Item(
                  icon: _icon['${x['id']}'] ?? 'briefcase',
                  title: '${x['name']}',
                  sub: on(x) ? 'Customers can send requests' : 'Off. Its buttons lead to the contact page',
                  trail: Semantics(
                    label: '${x['name']} on the request form',
                    child: ZSwitch(value: on(x), onChanged: _busy ? null : (v) => _flip('${x['id']}', v, reload)),
                  ),
                ),
            ]),
            Hint(
                none
                    ? 'Every division is off, so customers cannot send a request at all. The form asks them to contact us.'
                    : 'With one division on, customers are not asked to choose. The front desk can still record a job for any division.',
                icon: none ? 'alert' : 'info'),
          ];
        },
      );
}
