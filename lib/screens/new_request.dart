import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'page.dart';
import 'router.dart';

/// /admin/requests/new, as on the website (NewRequestForm): record a customer who walked in, phoned or messaged,
/// or a website call-back (`?lead=`). Data: GET /api/app/requests/new. Saves with POST /api/admin/requests/new,
/// then opens the new request.
class NewRequestScreen extends StatelessWidget {
  const NewRequestScreen({super.key, this.leadId});
  final String? leadId;
  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    return DataPage(
      path: '/admin/requests/new',
      load: (_) async => Map<String, dynamic>.from(await api.get('/api/app/requests/new', {if ((leadId ?? '').isNotEmpty) 'lead': leadId!}) as Map),
      builder: (context, d, _) => [
        const PageTitle('New request',
            sub: 'Record a customer who walked in, phoned or messaged. They can be sent a quote like any other request.'),
        _NewRequestForm(d: d),
      ],
    );
  }
}

class _NewRequestForm extends StatefulWidget {
  const _NewRequestForm({required this.d});
  final Map<String, dynamic> d;
  @override
  State<_NewRequestForm> createState() => _NewRequestFormState();
}

class _NewRequestFormState extends State<_NewRequestForm> {
  late final Map? lead = widget.d['lead'] as Map?;
  late final List<Map> divisions = List<Map>.from(widget.d['divisions'] ?? const []);
  late String division =
      '${lead != null && divisions.any((x) => x['slug'] == lead!['division']) ? lead!['division'] : (divisions.isEmpty ? '' : divisions.first['slug'])}';
  String serviceSlug = '', deadline = '';
  late String source = lead != null ? 'website' : 'walk-in';
  late final name = TextEditingController(text: '${lead?['name'] ?? ''}');
  late final phone = TextEditingController(text: '${lead?['phone'] ?? ''}');
  late final notes = TextEditingController(text: '${lead?['need'] ?? ''}');
  final email = TextEditingController(), organisation = TextEditingController(), city = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    for (final c in [name, phone, notes, email, organisation, city]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _ready =>
      name.text.trim().length >= 2 && phone.text.replaceAll(RegExp(r'\D'), '').length >= 7 && notes.text.trim().length >= 2;

  Future<void> _save() async {
    final services = List<Map>.from(widget.d['services'] ?? const []);
    final svc = services.where((x) => x['slug'] == serviceSlug).firstOrNull;
    setState(() => busy = true);
    Map? r;
    final ok = await act(context, () async {
      r = await ApiScope.read(context).post('/api/admin/requests/new', {
        'division': division,
        'serviceSlug': serviceSlug.isEmpty ? null : serviceSlug,
        'serviceTitle': svc?['title'],
        'source': source,
        'contact': {
          'name': name.text,
          'phone': phone.text,
          'email': email.text,
          'organisation': organisation.text.isEmpty ? null : organisation.text,
        },
        'city': city.text.isEmpty ? null : city.text,
        'deadline': deadline.isEmpty ? null : deadline,
        'notes': notes.text,
        'leadId': lead?['id'],
      }) as Map?;
    }, done: 'Request created.');
    if (!mounted) return;
    setState(() => busy = false);
    final id = r?['id'];
    if (ok && id != null) (shellNav.currentState ?? Navigator.of(context)).pushReplacement(routeFor('/admin/requests/$id'));
  }

  @override
  Widget build(BuildContext context) {
    final services = List<Map>.from(widget.d['services'] ?? const []);
    const gap = SizedBox(height: 16);
    return ZCard(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Field(
          label: 'Division',
          required: true,
          child: ZSelect(
            title: 'Division',
            value: division,
            options: [for (final x in divisions) (value: '${x['slug']}', label: '${x['name']}')],
            onChanged: (v) => setState(() {
              division = v;
              serviceSlug = '';
            }),
          ),
        ),
        gap,
        Field(
          label: 'Service (optional)',
          child: ZSelect(
            title: 'Service',
            value: serviceSlug,
            placeholder: 'Not sure / other',
            options: [
              (value: '', label: 'Not sure / other'),
              for (final x in services)
                if (x['division'] == division) (value: '${x['slug']}', label: '${x['title']}'),
            ],
            onChanged: (v) => setState(() => serviceSlug = v),
          ),
        ),
        const SizedBox(height: 20),
        Field(
          label: 'How did they reach us?',
          child: ZSelect(title: 'Source', value: source, options: optsFrom(widget.d['sources']), onChanged: (v) => setState(() => source = v)),
        ),
        const SizedBox(height: 20),
        Field(label: 'Customer name', required: true, child: ZInput(controller: name, onChanged: (_) => setState(() {}))),
        gap,
        Field(
            label: 'Phone / WhatsApp',
            required: true,
            child: ZInput(controller: phone, keyboard: TextInputType.phone, onChanged: (_) => setState(() {}))),
        gap,
        Field(
            label: 'Email',
            hint: 'Optional. With an email they get a tracking link.',
            child: ZInput(controller: email, keyboard: TextInputType.emailAddress)),
        gap,
        Field(label: 'Organisation', child: ZInput(controller: organisation)),
        gap,
        Field(label: 'City / delivery location', child: ZInput(controller: city)),
        gap,
        Field(label: 'Needed by', child: ZDatePicker(value: deadline, onChanged: (v) => setState(() => deadline = v))),
        const SizedBox(height: 20),
        Field(
          label: 'What do they need?',
          required: true,
          child: ZInput(
            controller: notes,
            lines: 5,
            hint: 'Quantity, size, material, deadline, anything agreed so far…',
            onChanged: (_) => setState(() {}),
          ),
        ),
        const SizedBox(height: 20),
        ZButton('Create request', loading: busy, onPressed: _ready ? _save : null),
      ]),
    );
  }
}
