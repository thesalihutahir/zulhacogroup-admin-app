import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/sound.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/paper_buttons.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'books.dart' show saveDownload;
import 'page.dart';
import 'router.dart';
import 'take_payment.dart' show Choice, ErrorBox;

String _digits(Object? s) => '${s ?? ''}'.replaceAll(RegExp(r'\D'), '');

/// lib/core/customers.js phoneKey: the last ten digits, so 0803… and +234803… are the same number. Empty when it is
/// not a number.
String phoneKey(String phone) {
  final d = _digits(phone);
  return d.length < 7 ? '' : (d.length > 10 ? d.substring(d.length - 10) : d);
}

String _href(Object? id) => '/admin/customers/${Uri.encodeComponent('$id')}';

/// /admin/customers (CustomersView.jsx): everybody by name, with what they owe. Data: GET /api/app/customers?v=2.
class CustomersPage extends StatefulWidget {
  const CustomersPage({super.key});
  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> {
  String _q = '', _who = 'all';
  int _n = 60;

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    return DataPage(
      path: '/admin/customers',
      gap: 14,
      load: (_) async => Map<String, dynamic>.from(await api.get('/api/app/customers', {'v': '2'}) as Map),
      builder: (context, d, reload) {
        final money = d['seesMoney'] == true, rows = List<Map>.from(d['rows'] ?? const []);
        num owes(Map r) => (r['owes'] as num?) ?? 0;
        final owing = rows.where((r) => owes(r) > 0).toList()..sort((a, b) => owes(b).compareTo(owes(a)));
        final t = _q.trim().toLowerCase(), num0 = _digits(t);
        final shown = [
          for (final r in _who == 'owes' ? owing : rows)
            if (t.isEmpty ||
                '${r['name']} ${r['organisation'] ?? ''} ${r['email'] ?? ''}'.toLowerCase().contains(t) ||
                (num0.length >= 4 && _digits(r['phone']).contains(num0)))
              r
        ];
        Future<void> go(String href) async {
          await openHref(context, href);
          await reload();
        }

        return [
          PageHeader(
            title: 'Customers',
            action: d['canAdd'] == true ? ZButton('New customer', icon: 'plus', onPressed: () => go('/admin/customers/new')) : null,
          ),
          // Not sent by a website older than this page.
          if (d['feedbackWaiting'] case final num n)
            Items(children: [
              Item(
                icon: 'star',
                title: 'Feedback',
                sub: 'What customers say',
                status: n > 0 ? '$n waiting' : null,
                statusTone: 'warning',
                onTap: () => go('/admin/customers/feedback'),
              ),
            ]),
          ZSearchField(pill: true, hint: 'Name, phone or business', onChanged: (v) => setState(() => _q = v)),
          if (money)
            Segmented(
              items: const [('all', 'Everyone'), ('owes', 'Owes us')],
              badges: {'owes': owing.length},
              current: _who,
              onChanged: (v) => setState(() => _who = v),
            ),
          if (shown.isEmpty)
            EmptyState(
              icon: 'users',
              title: rows.isNotEmpty ? 'Nobody here' : 'No customers yet',
              body: t.isNotEmpty
                  ? 'Try part of the name or the phone number.'
                  : rows.isNotEmpty
                      ? 'No customer owes us money.'
                      : 'Customers show here after their first job.',
            )
          else
            Items(children: [
              for (final r in shown.take(_n))
                Item(
                  icon: 'user',
                  title: '${r['name']}',
                  sub: ['${r['organisation'] ?? ''}', r['jobs'] == 1 ? '1 job' : '${r['jobs'] ?? 0} jobs'].where((x) => x.isNotEmpty).join(', '),
                  value: money && ((r['ordered'] as num?) ?? 0) > 0 ? naira(owes(r)) : null,
                  status: ((r['ordered'] as num?) ?? 0) == 0 ? 'New' : (!money ? null : (owes(r) > 0 ? 'Owes' : 'Paid up')),
                  statusTone: ((r['ordered'] as num?) ?? 0) == 0 ? 'info' : (owes(r) > 0 ? 'warning' : 'success'),
                  onTap: () => go(_href(r['id'])),
                ),
            ]),
          if (shown.length > _n) ZButton('Show more', size: 'sm', variant: BtnVariant.ghost, onPressed: () => setState(() => _n += 60)),
        ];
      },
    );
  }
}

/// /admin/customers/[id]: what they owe, taking a payment or starting a job, and their jobs, payments and files.
/// Data: GET /api/app/customers/[id].
class CustomerPage extends StatefulWidget {
  const CustomerPage({super.key, required this.id});
  final String id;
  @override
  State<CustomerPage> createState() => _CustomerPageState();
}

class _CustomerPageState extends State<CustomerPage> {
  String _tab = 'jobs';

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    return DataPage(
      path: _href(widget.id),
      load: (_) async => Map<String, dynamic>.from(await api.get('/api/app/customers/${Uri.encodeComponent(widget.id)}') as Map),
      builder: (context, d, reload) {
        final who = d['customer'] as Map, name = '${who['name']}', phone = '${who['phone'] ?? ''}', email = '${who['email'] ?? ''}';
        final money = d['seesMoney'] == true, owes = (d['owes'] as num?) ?? 0;
        final jobs = List<Map>.from(d['jobs'] ?? const []);
        final payments = List<Map>.from(d['payments'] ?? const []), files = List<Map>.from(d['files'] ?? const []);
        // With one job to pay for it opens at once; with several, the list to choose from does.
        final due = [for (final j in jobs) if (((j['owed'] as num?) ?? 0) > 0 && j['step'] != 'stopped') j];
        Future<void> go(String href) async {
          await openHref(context, href);
          await reload();
        }

        final buttons = [
          if (d['canPay'] == true && due.isNotEmpty)
            HeroButton('Take payment',
                icon: 'wallet',
                main: true,
                onTap: () => go(due.length == 1
                    ? '/admin/jobs/${due.first['id']}?pay=1'
                    : '/admin/jobs?owes=1&q=${Uri.encodeQueryComponent(phone.isNotEmpty ? phone : name)}')),
          if (d['canAdd'] == true) HeroButton('New job', icon: 'plus', onTap: () => go('/admin/jobs/new?customer=${Uri.encodeQueryComponent(widget.id)}')),
        ];
        return [
          PageHeader(
            title: name,
            sub: ['${who['organisation'] ?? ''}', phone, email == '–' ? '' : email].where((x) => x.isNotEmpty).join(', '),
            actions: [
              if (d['paper'] is String) paperRound(context, title: 'Statement for $name', href: '${d['paper']}', icon: 'file', label: 'Statement'),
              if (phone.isNotEmpty) ...[
                RoundButton('phone', label: 'Call', filled: true, onTap: () => callNumber(phone)),
                RoundButton('whatsapp', label: 'WhatsApp', filled: true, onTap: () => whatsapp(phone, 'Hello ${name.split(' ').first}, this is Zulhaco.')),
              ],
            ],
          ),
          if (money || buttons.isNotEmpty)
            HeroCard(label: money ? (owes > 0 ? 'Owes us' : 'Owes nothing') : null, amount: owes, buttons: buttons),
          Choice(
            onCard: true,
            label: 'Show',
            value: _tab,
            onChanged: (v) => setState(() => _tab = v),
            options: [
              (value: 'jobs', label: 'Jobs'),
              if (money) (value: 'payments', label: 'Payments'),
              (value: 'files', label: 'Files'),
            ],
          ),
          Items(
            children: switch (_tab) {
              'payments' => payments.isEmpty
                  ? const [Item(icon: 'wallet', title: 'No payments yet')]
                  : [
                      for (final p in payments)
                        Item(icon: 'arrow-in', title: '${p['title']}', sub: '${p['sub'] ?? ''}', value: '+${naira(p['amount'] as num?)}'),
                    ],
              'files' => files.isEmpty
                  ? const [Item(icon: 'file', title: 'No files yet')]
                  : [
                      for (final f in files)
                        Item(
                          icon: f['kind'] == 'proof' ? 'image' : 'file',
                          title: '${f['name']}',
                          sub: f['clean'] == true ? 'Checked, safe to open' : (f['status'] == 'pending' ? 'Still being checked' : 'Blocked'),
                          onTap: f['clean'] == true ? () => saveDownload(context, '/api/files/${f['id']}') : null,
                        ),
                    ],
              _ => jobs.isEmpty
                  ? const [Item(icon: 'briefcase', title: 'No jobs yet')]
                  : [for (final j in jobs) JobItem(j, who: false, onTap: () => go('/admin/jobs/${j['id']}'))],
            },
          ),
        ];
      },
    );
  }
}

/// /admin/customers/new (NewCustomer.jsx): a name and a phone number; the number is checked against everybody we know.
class NewCustomerPage extends StatefulWidget {
  const NewCustomerPage({super.key});
  @override
  State<NewCustomerPage> createState() => _NewCustomerPageState();
}

class _NewCustomerPageState extends State<NewCustomerPage> {
  final _name = TextEditingController(), _phone = TextEditingController(), _email = TextEditingController(), _focus = FocusNode();
  bool _checked = false;
  Map? _twin; // the customer who already has this number
  String _busy = '', _error = '';

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _check();
    });
  }

  @override
  void dispose() {
    for (final x in [_name, _phone, _email]) {
      x.dispose();
    }
    _focus.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final key = phoneKey(_phone.text);
    if (key.isEmpty || !mounted) return;
    try {
      final r = await ApiScope.read(context).get('/api/admin/customers/find', {'q': key});
      if (!mounted || phoneKey(_phone.text) != key) return;
      setState(() {
        _twin = List<Map>.from(r['results'] ?? const []).where((x) => phoneKey('${x['phone'] ?? ''}') == key).firstOrNull;
        _checked = true;
      });
    } catch (_) {/* saving checks it again */}
  }

  Future<void> _save(String next) async {
    setState(() => (_busy = next, _error = ''));
    try {
      final r = await ApiScope.read(context)
          .post('/api/admin/customers', {'name': _name.text.trim(), 'phone': _phone.text.trim(), 'email': _email.text.trim()});
      Sound.play('success');
      if (!mounted) return;
      (shellNav.currentState ?? Navigator.of(context))
          .pushReplacement(routeFor(next == 'job' ? '/admin/jobs/new?customer=${Uri.encodeQueryComponent('${r['id']}')}' : _href(r['id'])));
    } catch (e) {
      Sound.play('error');
      if (mounted) setState(() => (_error = '$e', _busy = ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final danger = toneColorsOf(context, 'danger').$2;
    final ready = _name.text.trim().length > 1 && phoneKey(_phone.text).isNotEmpty && _twin == null && _busy.isEmpty;
    void change([bool phone = false]) => setState(() {
          _error = '';
          if (phone) {
            _checked = false;
            _twin = null;
          }
        });
    return PageList(
      path: '/admin/customers/new',
      foot: FootBar([
        ZButton('Save', block: true, variant: BtnVariant.outline, loading: _busy == 'save', onPressed: ready ? () => _save('save') : null),
        ZButton('Save and start a job', block: true, loading: _busy == 'job', onPressed: ready ? () => _save('job') : null),
      ]),
      children: [
        const PageHeader(title: 'New customer'),
        SoftFields(
          child: ZCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Field(label: 'Name or business', child: ZInput(controller: _name, onChanged: (_) => change())),
              const SizedBox(height: 16),
              Field(
                label: 'Phone',
                hint: _checked && _twin == null ? 'No one else has this number' : null,
                good: true,
                child: Builder(
                  builder: (context) => TextField(
                    controller: _phone,
                    focusNode: _focus,
                    keyboardType: TextInputType.phone,
                    onChanged: (_) => change(true),
                    style: T.lg.copyWith(color: C.of(context).fg),
                    decoration: zInputDecoration(context),
                  ),
                ),
              ),
              if (_twin != null) ...[
                const SizedBox(height: 6),
                Text('${_twin!['name']} already has this number.', style: T.sm.copyWith(color: danger)),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ZButton('Open ${_twin!['name']}', size: 'sm', variant: BtnVariant.soft, onPressed: () => openHref(context, _href(_twin!['id']))),
                ),
              ],
              const SizedBox(height: 16),
              Field(
                  label: 'Email, if they have one', child: ZInput(controller: _email, hint: 'Not needed', keyboard: TextInputType.emailAddress)),
            ]),
          ),
        ),
        if (_error.isNotEmpty) ErrorBox(_error),
      ],
    );
  }
}
