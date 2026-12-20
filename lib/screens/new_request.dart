import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import 'request_detail.dart';

/// Record a request for a customer who walked in, phoned or messaged (or from a website call-back).
class NewRequestScreen extends StatefulWidget {
  const NewRequestScreen({super.key, this.lead});
  final Map? lead;
  @override
  State<NewRequestScreen> createState() => _NewRequestScreenState();
}

class _NewRequestScreenState extends State<NewRequestScreen> {
  static const _sources = {
    'walk-in': 'Walked in',
    'phone': 'Phone call',
    'whatsapp': 'WhatsApp',
    'website': 'Website',
    'referral': 'Referral',
    'other': 'Other',
  };
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _phone = TextEditingController(), _email = TextEditingController();
  final _org = TextEditingController(), _service = TextEditingController(), _city = TextEditingController();
  final _notes = TextEditingController();
  String? _division;
  String _source = 'walk-in';
  DateTime? _deadline;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final l = widget.lead;
    if (l != null) {
      _name.text = l['name'] ?? '';
      _phone.text = l['phone'] ?? '';
      _notes.text = l['need'] ?? '';
      _division = l['division'];
      _source = 'website';
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate() || _division == null) {
      if (_division == null) toast(context, 'Choose the division.', error: true);
      return;
    }
    setState(() => _busy = true);
    final api = ApiScope.read(context);
    Map<String, dynamic>? r;
    final ok = await act(context, () async {
      r = await api.post('/api/admin/requests/new', {
        'division': _division,
        'source': _source,
        'serviceTitle': _service.text.trim().isEmpty ? null : _service.text.trim(),
        'contact': {
          'name': _name.text.trim(),
          'phone': _phone.text.trim(),
          'email': _email.text.trim(),
          'organisation': _org.text.trim().isEmpty ? null : _org.text.trim(),
        },
        'city': _city.text.trim().isEmpty ? null : _city.text.trim(),
        'deadline': _deadline?.toIso8601String().substring(0, 10),
        'notes': _notes.text.trim(),
        if (widget.lead != null) 'leadId': widget.lead!['id'],
      });
    }, done: 'Request recorded');
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    final id = r?['id'] as String?;
    if (widget.lead != null || id == null) {
      Navigator.of(context).pop(true);
    } else {
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => RequestDetailScreen(id: id)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final divisions = List<Map>.from(ApiScope.read(context).me?['divisions'] ?? []);
    String? need(String? v, [int min = 2]) => (v ?? '').trim().length < min ? 'Required' : null;
    return Scaffold(
      appBar: AppBar(title: Text(widget.lead != null ? 'Record call-back' : 'New request')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
            DropdownButtonFormField<String>(
              initialValue: _division,
              decoration: const InputDecoration(labelText: 'Division'),
              items: [for (final d in divisions) DropdownMenuItem(value: d['slug'] as String, child: Text(d['name']))],
              onChanged: (v) => setState(() => _division = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _source,
              decoration: const InputDecoration(labelText: 'How they reached us'),
              items: [for (final e in _sources.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() => _source = v ?? 'walk-in'),
            ),
            const SectionTitle('Customer'),
            TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Full name'), validator: need,
                textCapitalization: TextCapitalization.words),
            const SizedBox(height: 12),
            TextFormField(controller: _phone, decoration: const InputDecoration(labelText: 'Phone'),
                keyboardType: TextInputType.phone, validator: (v) => need(v, 7)),
            const SizedBox(height: 12),
            TextFormField(
              controller: _email,
              decoration: const InputDecoration(labelText: 'Email (optional)', helperText: 'They get updates and can follow the job in their account'),
              keyboardType: TextInputType.emailAddress,
              validator: (v) => (v ?? '').trim().isEmpty || RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v!.trim()) ? null : 'Check the email',
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _org, decoration: const InputDecoration(labelText: 'Organisation (optional)')),
            const SectionTitle('What they need'),
            TextFormField(controller: _service, decoration: const InputDecoration(labelText: 'Service (optional)')),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Details', alignLabelWithHint: true),
              minLines: 4,
              maxLines: 8,
              validator: need,
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _city, decoration: const InputDecoration(labelText: 'City (optional)')),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.event_outlined, size: 18),
              label: Text(_deadline == null ? 'Needed by (optional)' : 'Needed by ${_deadline!.toIso8601String().substring(0, 10)}'),
              onPressed: () async {
                final now = DateTime.now();
                final d = await showDatePicker(
                    context: context, firstDate: now, lastDate: now.add(const Duration(days: 365)), initialDate: _deadline ?? now);
                if (d != null) setState(() => _deadline = d);
              },
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Record request')),
          ]),
        ),
      ),
    );
  }
}
