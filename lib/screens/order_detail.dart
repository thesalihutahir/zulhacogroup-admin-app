import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import 'web.dart';

class OrderDetailScreen extends StatelessWidget {
  const OrderDetailScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.read(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Order'), actions: [
        IconButton(
          tooltip: 'Open on the website (invoices, payments)',
          icon: const Icon(Icons.open_in_browser),
          onPressed: () => openWeb(context, '/admin/orders/$id'),
        ),
      ]),
      body: Loader<Map>(
        load: () async => Map.from(await api.get('/api/app/orders/$id') as Map),
        builder: (context, o, reload) {
          final muted = Theme.of(context).colorScheme.onSurfaceVariant;
          final options = List<Map>.from(o['statusOptions'] ?? []);
          String label(String? s) => options.firstWhere((x) => x['value'] == s, orElse: () => {})['label'] ?? humanize(s);
          final total = (o['total'] as num?) ?? 0, paid = (o['paid'] as num?) ?? 0;
          final phone = (o['phone'] ?? '') as String;
          final edit = o['canEdit'] == true;

          Future<void> setStatus() async {
            var notify = true;
            final pick = await showModalBottomSheet<String>(
              context: context,
              showDragHandle: true,
              isScrollControlled: true,
              builder: (ctx) => StatefulBuilder(
                builder: (ctx, set) => SafeArea(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .75),
                    child: ListView(shrinkWrap: true, children: [
                      SwitchListTile(
                        title: const Text('Tell the customer'),
                        subtitle: const Text('Email and a notice in their account'),
                        value: notify,
                        onChanged: (v) => set(() => notify = v),
                      ),
                      const Divider(),
                      for (final s in options)
                        ListTile(
                          title: Text(s['label']),
                          trailing: s['value'] == o['status'] ? const Icon(Icons.check) : null,
                          onTap: () => Navigator.pop(ctx, s['value'] as String),
                        ),
                    ]),
                  ),
                ),
              ),
            );
            if (pick == null || pick == o['status'] || !context.mounted) return;
            final note = await askNote(context, 'Move to "${label(pick)}"', hint: notify ? 'Note (the customer sees it)' : 'Note (optional)');
            if (note == null || !context.mounted) return;
            if (await act(context,
                () => api.post('/api/admin/orders/$id', {'action': 'status', 'status': pick, 'note': note, 'notify': notify}),
                done: 'Status updated')) {
              reload();
            }
          }

          return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
            Row(children: [
              Expanded(child: Text(o['ref'] ?? '', style: Theme.of(context).textTheme.titleLarge)),
              Pill(label(o['status']), tone: orderTone(o['status'])),
            ]),
            const SizedBox(height: 4),
            Text([o['divisionLabel'], o['title'], fmtDate(o['createdMs'])].where((x) => (x ?? '') != '').join(' · '),
                style: TextStyle(color: muted)),
            const SizedBox(height: 16),
            CardTile(
              child: Row(children: [
                Expanded(child: _Money('Total', naira(total))),
                Expanded(child: _Money('Paid', naira(paid))),
                Expanded(child: _Money('To pay', naira((total - paid).clamp(0, double.infinity)), strong: total > paid)),
              ]),
            ),
            const SizedBox(height: 12),
            CardTile(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(o['name'] ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                if (phone.isNotEmpty) Text(phone),
                if ((o['email'] ?? '') != '') Text(o['email']),
                if (o['dueDate'] != null) ...[const SizedBox(height: 4), Text('Due ${fmtIsoDate(o['dueDate'])}')],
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
              FilledButton(onPressed: setStatus, child: const Text('Change status')),
            ],
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => openWeb(context, '/admin/orders/$id'),
              icon: const Icon(Icons.receipt_long_outlined, size: 18),
              label: const Text('Invoices and payments'),
            ),
            const SectionTitle('History'),
            for (final h in List<Map>.from(o['history'] ?? []))
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(label(h['to'])),
                subtitle: Text([h['by'], fmtDateTime(h['at']), h['note']].where((x) => (x ?? '') != '').join(' · ')),
              ),
          ]);
        },
      ),
    );
  }
}

class _Money extends StatelessWidget {
  const _Money(this.k, this.v, {this.strong = false});
  final String k, v;
  final bool strong;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(k, style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 2),
        Text(v, style: TextStyle(fontSize: 15, fontWeight: strong ? FontWeight.w600 : FontWeight.w500)),
      ]);
}
