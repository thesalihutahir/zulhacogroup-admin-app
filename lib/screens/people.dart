import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'page.dart';
import 'records.dart' show gapCol, RecordForm;

/// POST to an admin endpoint with a toast of the server's message (or [done]); true when it went through.
Future<bool> _post(BuildContext context, String path, Map<String, dynamic> body, String done) async {
  try {
    final r = await ApiScope.read(context).post(path, body);
    if (context.mounted) toast(context, '${Map.from(r)['message'] ?? done}');
    return true;
  } catch (e) {
    if (context.mounted) toast(context, e.toString(), error: true);
    return false;
  }
}

// ───────────────────────────── /admin/people (PeopleView.jsx) ─────────────────────────────

const _types = <Opt>[
  (value: 'full-time', label: 'Full-time'),
  (value: 'part-time', label: 'Part-time'),
  (value: 'contract', label: 'Contract'),
  (value: 'intern', label: 'Intern'),
  (value: 'volunteer', label: 'Volunteer'),
];

/// The team directory. Data: GET /api/app/people (loadPeople). Writes: POST /api/admin/people.
class PeoplePage extends StatefulWidget {
  const PeoplePage({super.key});
  @override
  State<PeoplePage> createState() => _PeoplePageState();
}

class _PeoplePageState extends State<PeoplePage> {
  String _q = '', _div = '';

  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/people',
    load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/people') as Map),
    builder: (context, d, reload) {
      final c = C.of(context);
      final people = List<Map>.from(d['people'] ?? const []);
      final q = _q.toLowerCase();
      final shown = people.where((p) {
        final divs = List.from(p['divisions'] ?? const []);
        return (_div.isEmpty || divs.contains(_div) || divs.contains('*')) &&
            (q.isEmpty || '${p['name']} ${p['email']} ${p['title']}'.toLowerCase().contains(q));
      }).toList();
      return [
        const PageTitle('People', sub: 'Your team directory.'),
        gapCol([
          ZSearchField(hint: 'Search by name, email or title…', onChanged: (v) => setState(() => _q = v.trim())),
          ZSelect(
            value: _div,
            title: 'Division',
            placeholder: 'All divisions',
            options: [
              (value: '', label: 'All divisions'),
              for (final v in List<Map>.from(d['divisions'] ?? const [])) (value: '${v['slug']}', label: '${v['name']}'),
            ],
            onChanged: (v) => setState(() => _div = v),
          ),
        ], 12),
        if (shown.isEmpty)
          const EmptyState(icon: 'users', title: 'No one found')
        else
          gapCol([
            for (final p in shown)
              ZCard(
                padding: const EdgeInsets.all(16),
                onTap: () => _open(context, d, p, reload),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Avatar(name: '${'${p['name'] ?? ''}'.isEmpty ? p['email'] : p['name']}', src: p['photo'] as String?, size: 46),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '${'${p['name'] ?? ''}'.isEmpty ? p['email'] : p['name']}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: T.base.copyWith(color: c.fg),
                              ),
                              if (p['active'] == false) const StatusPill('Inactive', tone: 'danger', dot: false),
                              if (p['protected'] == true) const StatusPill('Protected', tone: 'info', dot: false, icon: 'lock'),
                            ],
                          ),
                          Text(
                            '${'${p['title'] ?? ''}'.isNotEmpty ? p['title'] : List.from(p['roles'] ?? const []).join(', ')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.sm.copyWith(color: c.muted),
                          ),
                          Text(
                            '${p['email'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.sm.copyWith(color: c.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ], 12),
      ];
    },
  );

  Future<void> _open(BuildContext context, Map d, Map p, Future<void> Function() reload) async {
    final canEdit = d['canEdit'] == true;
    final people = List<Map>.from(d['people'] ?? const []);
    final pr = Map.from(p['profile'] ?? const {});
    final f = RecordForm({
      'phone': pr['phone'] ?? '',
      'employmentDate': pr['employmentDate'] ?? '',
      'employmentType': '${pr['employmentType'] ?? ''}'.isEmpty ? 'full-time' : pr['employmentType'],
      'managerUid': pr['managerUid'] ?? '',
      'emergencyName': pr['emergencyName'] ?? '',
      'emergencyPhone': pr['emergencyPhone'] ?? '',
      'notes': pr['notes'] ?? '',
    });
    final name = '${p['name'] ?? ''}';
    Widget head(BuildContext ctx) {
      final c = C.of(ctx);
      return gapCol([
        Row(
          children: [
            Avatar(name: name.isEmpty ? '${p['email']}' : name, src: p['photo'] as String?, size: 56),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: T.lg.copyWith(color: c.fg)),
                  Text('${'${p['title'] ?? ''}'.isEmpty ? 'No title set' : p['title']}', style: T.sm.copyWith(color: c.muted)),
                  Text('${p['email'] ?? ''}', style: T.sm.copyWith(color: c.muted)),
                ],
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final r in List.from(p['roles'] ?? const [])) StatusPill('$r', dot: false),
            for (final x in List.from(p['divisions'] ?? const [])) StatusPill(x == '*' ? 'All divisions' : '$x', tone: 'info', dot: false),
          ],
        ),
      ], 20);
    }

    if (!canEdit) {
      final mgr = {for (final x in people) '${x['uid']}': '${x['name']}'};
      final rows = [
        ('Phone', '${pr['phone'] ?? ''}'),
        ('Employed since', '${pr['employedSince'] ?? ''}'),
        ('Type', '${pr['employmentType'] ?? ''}'),
        ('Reports to', mgr['${pr['managerUid']}'] ?? ''),
      ].where((r) => r.$2.isNotEmpty).toList();
      await showZDrawer<void>(
        context,
        title: name.isEmpty ? 'Staff member' : name,
        footer: (ctx) => [ZButton('Close', size: 'sm', variant: BtnVariant.outline, onPressed: () => Navigator.of(ctx).pop())],
        body: (ctx) {
          final c = C.of(ctx);
          return gapCol([
            head(ctx),
            if (rows.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(color: c.panel.withValues(alpha: .5), borderRadius: BorderRadius.circular(16)),
                child: Column(
                  children: [
                    for (final (i, (k, v)) in rows.indexed)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          border: i == 0 ? null : Border(top: BorderSide(color: c.line)),
                        ),
                        child: Row(
                          children: [
                            Text(k, style: T.sm.copyWith(color: c.muted)),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Text(
                                v,
                                textAlign: TextAlign.right,
                                style: T.sm.copyWith(color: c.fg),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
          ], 20);
        },
      );
      f.dispose();
      return;
    }
    final managers = <Opt>[
      (value: '', label: 'No one'),
      for (final x in people)
        if (x['uid'] != p['uid']) (value: '${x['uid']}', label: '${'${x['name'] ?? ''}'.isEmpty ? x['email'] : x['name']}'),
    ];
    final ok = await actionDrawer(
      context,
      title: name.isEmpty ? 'Staff member' : name,
      submit: 'Save',
      run: (ctx) => _post(ctx, '/api/admin/people', {
        'uid': p['uid'],
        'profile': {
          ...f.values,
          'employmentDate': '${f.v['employmentDate']}'.isEmpty ? null : f.v['employmentDate'],
          'managerUid': '${f.v['managerUid']}'.isEmpty ? null : f.v['managerUid'],
        },
      }, 'Saved.'),
      body: (ctx, set) => gapCol([
        head(ctx),
        Field(
          label: 'Phone',
          child: ZInput(controller: f.t('phone'), keyboard: TextInputType.phone),
        ),
        Field(
          label: 'Employment date',
          child: ZDatePicker(value: '${f.v['employmentDate']}', onChanged: (v) => set(() => f.v['employmentDate'] = v)),
        ),
        Field(
          label: 'Type',
          child: ZSelect(
            value: '${f.v['employmentType']}',
            title: 'Employment type',
            options: _types,
            onChanged: (v) => set(() => f.v['employmentType'] = v),
          ),
        ),
        Field(
          label: 'Reports to',
          child: ZSelect(
            value: '${f.v['managerUid']}',
            title: 'Manager',
            placeholder: 'No one',
            options: managers,
            onChanged: (v) => set(() => f.v['managerUid'] = v),
          ),
        ),
        Field(
          label: 'Emergency contact',
          child: ZInput(controller: f.t('emergencyName')),
        ),
        Field(
          label: 'Emergency phone',
          child: ZInput(controller: f.t('emergencyPhone'), keyboard: TextInputType.phone),
        ),
        Field(
          label: 'HR notes (private)',
          child: ZInput(controller: f.t('notes'), lines: 3),
        ),
      ], 20),
    );
    f.dispose();
    if (ok) await reload();
  }
}
