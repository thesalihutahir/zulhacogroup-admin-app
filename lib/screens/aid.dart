import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/paper_buttons.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'page.dart';
import 'records.dart' show gapCol, mutedText;
import 'router.dart' show routeFor, shellNav;

// ───────────────────────────── /admin/aid and /admin/donations ─────────────────────────────

/// AidTabs.jsx: Funds and Donations are one subject; a small pill (bg-panel p-1) joins the two pages.
class _AidTabs extends StatelessWidget {
  const _AidTabs(this.current);
  final String current;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (href, label) in const [('/admin/aid', 'Funds'), ('/admin/donations', 'Donations')])
              GestureDetector(
                onTap: href == current ? null : () => (shellNav.currentState ?? Navigator.of(context)).pushReplacement(routeFor(href)),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  decoration: BoxDecoration(
                    color: href == current ? c.card : null,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: href == current ? c.shadowSm : null,
                  ),
                  child: Text(label, style: T.sm.copyWith(fontWeight: FontWeight.w500, color: href == current ? c.fg : c.muted)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Tabs, then the page title 16px below (`mt-4`).
Widget _head(String current, String title, Widget sub) => Builder(
  builder: (context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PageHeader(title: title),
      DefaultTextStyle.merge(style: T.base.copyWith(color: C.of(context).muted, height: 1.5), child: sub),
      const SizedBox(height: 16),
      _AidTabs(current),
    ],
  ),
);

/// Aid funds: raised, spent and balance per fund, and the top donors. Data: GET /api/app/aid (loadAid).
class AidPage extends StatelessWidget {
  const AidPage({super.key});
  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/aid',
    load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/aid') as Map),
    builder: (context, d, reload) {
      final c = C.of(context);
      final funds = List<Map>.from(d['funds'] ?? const []), donors = List<Map>.from(d['donors'] ?? const []);
      final raised = (d['raised'] as num?) ?? 0, spent = (d['spent'] as num?) ?? 0;
      final showDonors = d['showDonors'] == true;
      return [
        _head(
          '/admin/aid',
          'Aid funds',
          const Text(
            'What has been given, where it was directed, and what has been spent. Based on confirmed online donations and '
            'approved or paid Aid expenses.',
          ),
        ),
        Items(
          children: [
            Item(title: 'Raised', value: naira(raised), icon: 'heart'),
            Item(title: 'Spent', value: naira(spent), icon: 'wallet'),
            Item(title: 'Balance', value: naira(raised - spent), icon: 'chart', tone: raised - spent < 0 ? 'danger' : null),
            Item(title: 'Gifts', value: '${d['gifts'] ?? 0}', icon: 'users'),
          ],
        ),
        Panel(
          title: 'By fund',
          child: gapCol([
            DataCards<Map>(
              rows: funds,
              columns: [
                (label: 'Fund', cell: (x) => Text('${x['f']}')),
                (label: 'Raised', cell: (x) => Text(naira(x['raised'] as num?))),
                (label: 'Spent', cell: (x) => Text(naira(x['spent'] as num?))),
                (
                  label: 'Balance',
                  cell: (x) => Text(
                    naira(x['balance'] as num?),
                    style: ((x['balance'] as num?) ?? 0) < 0 ? TextStyle(color: toneColorsOf(context, 'danger').$2) : null,
                  ),
                ),
              ],
            ),
            Text('Online donations only. Gifts received by transfer or cash are not included until recorded elsewhere.', style: T.xs.copyWith(color: c.muted)),
          ], 12),
        ),
        Panel(
          title: 'Donors',
          child: donors.isEmpty
              ? mutedText(context, 'No confirmed donations yet.')
              : DataCards<Map>(
                  rows: donors,
                  columns: [
                    (label: 'Donor', cell: (x) => Text('${x['name']}')),
                    if (showDonors) (label: 'Email', cell: (x) => Text(x['anonymous'] == true ? 'Hidden' : '${x['email'] ?? ''}')),
                    (label: 'Gifts', cell: (x) => Text('${x['count']}')),
                    (label: 'Total', cell: (x) => Text(naira(x['total'] as num?))),
                    (label: 'Latest', cell: (x) => Text('${x['latest'] ?? ''}')),
                  ],
                ),
        ),
      ];
    },
  );
}

/// The latest 200 donations. Data: GET /api/app/donations (loadDonations).
class DonationsPage extends StatelessWidget {
  const DonationsPage({super.key});
  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/donations',
    load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/donations') as Map),
    builder: (context, d, reload) {
      final c = C.of(context);
      final rows = List<Map>.from(d['rows'] ?? const []);
      return [
        _head(
          '/admin/donations',
          'Donations',
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Confirmed total (latest 200): '),
                TextSpan(text: naira(d['total'] as num?), style: TextStyle(color: c.fg)),
                const TextSpan(text: '. Donations should be authorised, recorded and reported.'),
              ],
            ),
          ),
        ),
        DataCards<Map>(
          rows: rows,
          columns: [
            (label: 'Date', cell: (r) => Text('${r['when']}')),
            (label: 'Reference', cell: (r) => Text('${r['reference']}')),
            (label: 'Donor', cell: (r) => Text('${r['donor']}')),
            (label: 'Amount', cell: (r) => Text(naira(r['amount'] as num?))),
            (
              label: 'Status',
              cell: (r) => StatusPill(
                '${r['status']}',
                tone: r['status'] == 'success'
                    ? 'success'
                    : r['status'] == 'pending'
                    ? 'warning'
                    : 'danger',
              ),
            ),
            (
              label: 'Receipt',
              cell: (r) => r['status'] == 'success'
                  ? LinkText('Save or print',
                      onTap: () => paperSheet(context, title: 'Donation receipt', href: '/api/papers/donation/${Uri.encodeComponent('${r['id']}')}'))
                  : const Text('–'),
            ),
          ],
        ),
      ];
    },
  );
}

// ───────────────────────────── /admin/privacy (PrivacyView.jsx) ─────────────────────────────

/// Customers' requests to see or erase their data. Data: GET /api/app/privacy; actions POST /api/admin/privacy.
class PrivacyPage extends StatefulWidget {
  const PrivacyPage({super.key});
  @override
  State<PrivacyPage> createState() => _PrivacyPageState();
}

class _PrivacyPageState extends State<PrivacyPage> {
  final _email = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _export(String email) async {
    final api = ApiScope.read(context);
    await act(context, () async {
      final r = Map.from(await api.post('/api/admin/privacy', {'action': 'export', 'email': email}) as Map);
      final name = 'customer-data-${email.replaceAll(RegExp(r'[^a-z0-9]', caseSensitive: false), '_')}.json';
      await FilePicker.saveFile(fileName: name, bytes: utf8.encode(const JsonEncoder.withIndent('  ').convert(r['data'])), mimeType: 'application/json');
    }, done: 'Export downloaded.');
  }

  Future<void> _erase(String email, String? requestId, Future<void> Function() reload) async {
    final typed = await promptSheet(
      context,
      title: 'Erase data for $email?',
      message:
          'Requests, orders, messages, donations and job applications are erased or anonymised. Invoices and payments are kept '
          'for accounting. This cannot be undone. Type the email to confirm.',
      label: 'Customer email',
      confirmLabel: 'Erase data',
      danger: true,
    );
    if (typed == null || !mounted) return;
    setState(() => _busy = true);
    final api = ApiScope.read(context);
    final ok = await act(context, () => api.post('/api/admin/privacy', {'action': 'erase', 'email': email, 'confirm': typed, 'requestId': ?requestId}));
    if (mounted) setState(() => _busy = false);
    if (ok) await reload();
  }

  Future<void> _dismiss(String id, Future<void> Function() reload) async {
    setState(() => _busy = true);
    final api = ApiScope.read(context);
    final ok = await act(context, () => api.post('/api/admin/privacy', {'action': 'dismiss', 'requestId': id}), done: 'Dismissed.');
    if (mounted) setState(() => _busy = false);
    if (ok) await reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/privacy',
    load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/privacy') as Map),
    builder: (context, d, reload) {
      final c = C.of(context);
      final requests = List<Map>.from(d['requests'] ?? const []);
      final h2 = T.section.copyWith(color: c.fg);
      return [
        const PageTitle('Privacy and data', sub: 'Handle customers’ requests to see or erase their personal data.'),
        ZCard(
          padding: const EdgeInsets.all(20),
          child: gapCol([
            Text('Look up a customer', style: h2),
            Field(
              label: 'Customer email',
              child: ZInput(controller: _email, keyboard: TextInputType.emailAddress, onChanged: (_) => setState(() {})),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ZButton(
                  'Export their data',
                  icon: 'download',
                  variant: BtnVariant.outline,
                  onPressed: _email.text.trim().isEmpty ? null : () => _export(_email.text.trim()),
                ),
                ZButton(
                  'Erase their data…',
                  variant: BtnVariant.danger,
                  onPressed: _email.text.trim().isEmpty || _busy ? null : () => _erase(_email.text.trim(), null, reload),
                ),
              ],
            ),
          ]),
        ),
        gapCol([
          Text('Requests from customers', style: h2),
          if (requests.isEmpty)
            const EmptyState(icon: 'shield', title: 'No requests', body: 'Customers can ask for their data to be erased from their account page.')
          else
            gapCol([
              for (final r in requests)
                ZCard(
                  padding: const EdgeInsets.all(20),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('${r['email']}', style: T.base.copyWith(color: c.fg)),
                          Text('Asked ${r['asked'] ?? ''}', style: T.sm.copyWith(color: c.muted)),
                        ],
                      ),
                      if (r['status'] != 'open')
                        StatusPill(r['status'] == 'done' ? 'Done' : 'Dismissed', tone: r['status'] == 'done' ? 'success' : 'neutral')
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            ZButton('Export', size: 'sm', variant: BtnVariant.outline, onPressed: () => _export('${r['email']}')),
                            ZButton(
                              'Erase',
                              size: 'sm',
                              variant: BtnVariant.danger,
                              onPressed: _busy ? null : () => _erase('${r['email']}', '${r['id']}', reload),
                            ),
                            ZButton('Dismiss', size: 'sm', variant: BtnVariant.ghost, onPressed: _busy ? null : () => _dismiss('${r['id']}', reload)),
                          ],
                        ),
                    ],
                  ),
                ),
            ], 12),
        ], 12),
        mutedText(
          context,
          'Exports include everything held about the email, including staff messages. Erasure keeps invoices, payments and '
          'the accounts, which must be retained. Uploaded files are not deleted automatically.',
        ),
      ];
    },
  );
}
