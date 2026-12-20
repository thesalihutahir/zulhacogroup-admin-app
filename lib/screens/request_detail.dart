import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import 'web.dart';

class RequestDetailScreen extends StatelessWidget {
  const RequestDetailScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Request'), actions: [
        IconButton(
          tooltip: 'Open on the website (quotes, files)',
          icon: const Icon(Icons.open_in_browser),
          onPressed: () => openWeb(context, '/admin/requests/$id'),
        ),
      ]),
      body: Loader<Map>(
        load: () async => Map.from(await api.get('/api/app/requests/$id') as Map),
        builder: (context, r, reload) {
          final muted = Theme.of(context).colorScheme.onSurfaceVariant;
          final options = List<Map>.from(r['statusOptions'] ?? []);
          final statusLabel = options.firstWhere((o) => o['value'] == r['status'], orElse: () => {})['label'] ?? humanize(r['status']);
          final edit = r['canEdit'] == true;
          final phone = (r['phone'] ?? '') as String;

          Future<void> setStatus() async {
            final pick = await showModalBottomSheet<String>(
              context: context,
              showDragHandle: true,
              builder: (ctx) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
                  for (final o in options)
                    ListTile(
                      title: Text(o['label']),
                      trailing: o['value'] == r['status'] ? const Icon(Icons.check) : null,
                      onTap: () => Navigator.pop(ctx, o['value'] as String),
                    ),
                ]),
              ),
            );
            if (pick == null || pick == r['status'] || !context.mounted) return;
            final note = await askNote(context, 'Note for the history');
            if (note == null || !context.mounted) return;
            if (await act(context, () => api.post('/api/admin/requests/$id', {'action': 'status', 'status': pick, 'note': note}),
                done: 'Status updated')) {
              reload();
            }
          }

          Future<void> write(bool toCustomer) async {
            final text = await askNote(context, toCustomer ? 'Message to the customer' : 'Internal note',
                hint: toCustomer ? 'They get it by email and in their account' : 'Only staff see this', required: true);
            if (text == null || text.isEmpty || !context.mounted) return;
            if (await act(context,
                () => api.post('/api/admin/requests/$id', {'action': toCustomer ? 'message' : 'note', 'body': text}),
                done: toCustomer ? 'Message sent' : 'Note saved')) {
              reload();
            }
          }

          return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
            Row(children: [
              Expanded(child: Text(r['ref'] ?? '', style: Theme.of(context).textTheme.titleLarge)),
              Pill(statusLabel, tone: requestTone(r['status'])),
            ]),
            const SizedBox(height: 4),
            Text([r['divisionLabel'], r['service'], fmtDateTime(r['createdMs'])].where((x) => (x ?? '') != '').join(' · '),
                style: TextStyle(color: muted)),
            const SizedBox(height: 16),
            CardTile(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r['name'] ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                if ((r['organisation'] ?? '') != '') Text(r['organisation'], style: TextStyle(color: muted)),
                const SizedBox(height: 6),
                if (phone.isNotEmpty) Text(phone),
                if ((r['email'] ?? '') != '') Text(r['email']),
                if (phone.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                        child: OutlinedButton.icon(
                            onPressed: () => callNumber(phone), icon: const Icon(Icons.call_outlined, size: 18), label: const Text('Call'))),
                    const SizedBox(width: 8),
                    Expanded(
                        child: OutlinedButton.icon(
                            onPressed: () => whatsapp(phone), icon: const Icon(Icons.chat_outlined, size: 18), label: const Text('WhatsApp'))),
                  ]),
                ],
              ]),
            ),
            if (edit) ...[
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: FilledButton(onPressed: setStatus, child: const Text('Change status'))),
                const SizedBox(width: 8),
                IconButton.outlined(tooltip: 'Message the customer', onPressed: () => write(true), icon: const Icon(Icons.send_outlined)),
                const SizedBox(width: 4),
                IconButton.outlined(tooltip: 'Internal note', onPressed: () => write(false), icon: const Icon(Icons.sticky_note_2_outlined)),
              ]),
            ],
            const SectionTitle('Details'),
            CardTile(
              child: Column(children: [
                for (final a in List<Map>.from(r['answers'] ?? [])) KV(a['label'] ?? '', a['value'] ?? ''),
                if ((r['deadline'] ?? '') != '') KV('Needed by', fmtIsoDate(r['deadline'])),
                if ((r['city'] ?? '') != '') KV('City', r['city']),
                KV('Came in', humanize(r['source'])),
                KV('Handled by', (r['assignedName'] ?? '') == '' ? 'Nobody yet' : r['assignedName']),
              ]),
            ),
            if ((r['messages'] as List?)?.isNotEmpty == true) ...[
              const SectionTitle('Messages'),
              for (final m in List<Map>.from(r['messages'])) ...[
                CardTile(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(
                          child: Text(m['from'] == 'staff' ? (m['by'] ?? 'Staff') : 'Customer',
                              style: const TextStyle(fontWeight: FontWeight.w600))),
                      if (m['internal'] == true) const Pill('Internal'),
                    ]),
                    const SizedBox(height: 4),
                    Text(m['text'] ?? ''),
                    const SizedBox(height: 4),
                    Text(fmtDateTime(m['at']), style: TextStyle(fontSize: 12.5, color: muted)),
                  ]),
                ),
                const SizedBox(height: 8),
              ],
            ],
            const SectionTitle('History'),
            for (final h in List<Map>.from(r['history'] ?? []))
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(options.firstWhere((o) => o['value'] == h['to'], orElse: () => {})['label'] ?? humanize(h['to'])),
                subtitle: Text([h['by'], fmtDateTime(h['at']), h['note']].where((x) => (x ?? '') != '').join(' · ')),
              ),
          ]);
        },
      ),
    );
  }
}
