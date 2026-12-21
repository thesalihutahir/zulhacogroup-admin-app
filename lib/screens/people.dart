import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'books.dart' show saveDownload;
import 'marketing.dart' show MonthCalendar;
import 'page.dart';
import 'records.dart' show gapCol, mutedText, RecordForm;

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

/// `field-label` text above a group.
Widget _label(BuildContext context, String t) => Text(
  t,
  style: T.sm.copyWith(fontWeight: FontWeight.w500, color: C.of(context).fg),
);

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

// ───────────────────────────── /admin/leave (LeaveView.jsx) ─────────────────────────────

const _leaveTone = {'pending': 'warning', 'approved': 'success', 'rejected': 'danger', 'cancelled': 'neutral'};
const _leaveLabel = {'pending': 'Awaiting decision', 'approved': 'Approved', 'rejected': 'Rejected', 'cancelled': 'Cancelled'};

/// Leave: my requests and balances, team requests for approvers, calendar. Data: GET /api/app/leave. Writes: POST /api/admin/leave.
class LeavePage extends StatefulWidget {
  const LeavePage({super.key, this.tab});
  final String? tab; // ?tab=team|calendar
  @override
  State<LeavePage> createState() => _LeavePageState();
}

class _LeavePageState extends State<LeavePage> {
  late String? _tab = widget.tab;

  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/leave',
    load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/leave') as Map),
    builder: (context, d, reload) {
      final c = C.of(context);
      final mine = List<Map>.from(d['mine'] ?? const []), team = List<Map>.from(d['team'] ?? const []);
      final canApprove = d['canApprove'] == true;
      final pending = team.where((l) => l['status'] == 'pending').length;
      final tab = _tab ?? (canApprove && pending > 0 ? 'team' : 'mine');
      final balances = List<Map>.from(d['balances'] ?? const []).where((b) => b['left'] != null).toList();
      return [
        const PageTitle('Leave', sub: 'Request time off and see who is away.'),
        // Web: the tabs take the free width (flex-1) and scroll inside their pill; the button stays on the same row.
        Row(
          children: [
            Expanded(
              child: Segmented(
                items: [('mine', 'My leave'), if (canApprove) ('team', 'Team requests'), ('calendar', 'Calendar')],
                badges: {'team': pending},
                current: tab,
                onChanged: (t) => setState(() => _tab = t),
              ),
            ),
            const SizedBox(width: 12),
            ZButton('Request leave', icon: 'plus', size: 'sm', onPressed: () => _request(context, d, reload)),
          ],
        ),
        if (tab == 'mine') ...[
          if (balances.isNotEmpty)
            gapCol([
              for (final b in balances)
                ZCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('${b['label']}', style: T.sm.copyWith(color: c.muted)),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '${b['left']}',
                              style: T.x3.copyWith(color: c.ink),
                            ),
                            TextSpan(
                              text: ' of ${b['total']} days left',
                              style: T.base.copyWith(color: c.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ], 12),
          _table(context, d, mine, false, reload),
        ],
        if (tab == 'team') _table(context, d, team, true, reload),
        if (tab == 'calendar') MonthCalendar(items: List<Map>.from(d['calendar'] ?? const []), legend: const [('Approved leave', 'leave')]),
      ];
    },
  );

  Widget _table(BuildContext context, Map d, List<Map> rows, bool withName, Future<void> Function() reload) {
    final today = '${d['today'] ?? ''}';
    Future<void> decide(Map l, String action) async {
      final note = await promptSheet(
        context,
        title: action == 'approve' ? 'Approve this leave?' : 'Decline this leave?',
        label: 'Note to the staff member (optional)',
        confirmLabel: action == 'approve' ? 'Approve' : 'Decline',
        multiline: true,
      );
      if (note != null && context.mounted) {
        if (await _post(context, '/api/admin/leave', {
          'action': action,
          'id': l['id'],
          'note': note,
        }, action == 'approve' ? 'Leave approved.' : 'Leave declined.')) {
          await reload();
        }
      }
    }

    return DataCards<Map>(
      rows: rows,
      empty: EmptyState(icon: 'calendar', title: withName ? 'No requests from your team' : 'No leave requests yet'),
      columns: [
        if (withName) (label: 'Staff', cell: (l) => Text('${l['name'] ?? ''}')),
        (label: 'Type', cell: (l) => Text('${l['typeLabel'] ?? ''}')),
        (label: 'Dates', cell: (l) => Text('${l['start']} to ${l['end']}')),
        (label: 'Working days', cell: (l) => Text('${l['days'] ?? ''}')),
        (
          label: 'Status',
          cell: (l) => StatusPill(_leaveLabel['${l['status']}'] ?? '${l['status']}', tone: _leaveTone['${l['status']}'] ?? 'neutral'),
        ),
        (
          label: '',
          cell: (l) {
            final b = <Widget>[
              if (withName && l['status'] == 'pending') ...[
                ZButton('Approve', size: 'sm', onPressed: () => decide(l, 'approve')),
                ZButton('Decline', size: 'sm', variant: BtnVariant.outline, onPressed: () => decide(l, 'reject')),
              ],
              if (!withName && (l['status'] == 'pending' || l['status'] == 'approved') && '${l['end']}'.compareTo(today) >= 0)
                ZButton(
                  'Cancel',
                  size: 'sm',
                  variant: BtnVariant.ghost,
                  onPressed: () async {
                    if (await _post(context, '/api/admin/leave', {'action': 'cancel', 'id': l['id']}, 'Leave cancelled.')) await reload();
                  },
                ),
            ];
            return b.isEmpty ? const SizedBox.shrink() : Wrap(spacing: 8, runSpacing: 8, children: b);
          },
        ),
      ],
    );
  }

  Future<void> _request(BuildContext context, Map d, Future<void> Function() reload) async {
    final types = [for (final t in List<Map>.from(d['types'] ?? const [])) (value: '${t['id']}', label: '${t['label']}')];
    final today = '${d['today'] ?? ''}';
    final f = RecordForm({'type': types.firstOrNull?.value ?? '', 'start': '', 'end': '', 'reason': ''});
    final ok = await actionDrawer(
      context,
      title: 'Request leave',
      submit: 'Submit',
      ready: () => '${f.v['start']}'.isNotEmpty && '${f.v['end']}'.isNotEmpty,
      run: (ctx) => _post(ctx, '/api/admin/leave', {
        'action': 'request',
        'type': f.v['type'],
        'start': f.v['start'],
        'end': f.v['end'],
        'reason': f.s('reason'),
      }, 'Leave requested.'),
      body: (ctx, set) => gapCol([
        Field(
          label: 'Type of leave',
          child: ZSelect(value: '${f.v['type']}', title: 'Leave type', options: types, onChanged: (v) => set(() => f.v['type'] = v)),
        ),
        Field(
          label: 'From',
          child: ZDatePicker(
            value: '${f.v['start']}',
            min: today,
            onChanged: (v) => set(() {
              f.v['start'] = v;
              final e = '${f.v['end']}';
              if (e.isNotEmpty && e.compareTo(v) < 0) f.v['end'] = v;
            }),
          ),
        ),
        Field(
          label: 'To',
          child: ZDatePicker(
            value: '${f.v['end']}',
            min: '${f.v['start']}'.isEmpty ? today : '${f.v['start']}',
            onChanged: (v) => set(() => f.v['end'] = v),
          ),
        ),
        Field(
          label: 'Reason (optional)',
          child: ZInput(controller: f.t('reason'), lines: 3),
        ),
        mutedText(ctx, 'Only working days count. Your manager is notified.'),
      ]),
    );
    f.dispose();
    if (ok) await reload();
  }
}

// ───────────────────────────── /admin/recruitment (RecruitmentView.jsx) ─────────────────────────────

/// Jobs and applications. Data: GET /api/app/recruitment (loadRecruitment). Writes: POST /api/admin/recruitment.
class RecruitmentPage extends StatefulWidget {
  const RecruitmentPage({super.key, this.tab});
  final String? tab; // ?tab=jobs
  @override
  State<RecruitmentPage> createState() => _RecruitmentPageState();
}

class _RecruitmentPageState extends State<RecruitmentPage> {
  late String _tab = widget.tab ?? 'apps';
  String _job = 'all';

  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/recruitment',
    load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/recruitment') as Map),
    builder: (context, d, reload) {
      final jobs = List<Map>.from(d['jobs'] ?? const []), apps = List<Map>.from(d['apps'] ?? const []);
      final stages = [for (final e in Map.from(d['stages'] ?? const {}).entries) (value: '${e.key}', label: '${e.value}')];
      final divisions = [for (final v in List<Map>.from(d['divisions'] ?? const [])) (value: '${v['slug']}', label: '${v['name']}')];
      String dn(dynamic s) => divisions.where((x) => x.value == '$s').firstOrNull?.label ?? 'Group';
      final shown = apps.where((a) => _job == 'all' || a['jobId'] == _job).toList();
      final jobOpts = <Opt>[
        (value: 'all', label: 'All positions'),
        (value: 'general', label: 'General applications'),
        for (final j in jobs) (value: '${j['id']}', label: '${j['title']}'),
      ];
      Future<void> call(BuildContext ctx, Map<String, dynamic> b, String done) async {
        if (await _post(ctx, '/api/admin/recruitment', b, done)) await reload();
      }

      return [
        const PageTitle('Recruitment', sub: 'Publish positions, then move applicants through your hiring stages.'),
        Segmented(
          items: const [('apps', 'Applications'), ('jobs', 'Jobs')],
          badges: {'apps': apps.where((a) => a['stage'] == 'new').length},
          current: _tab,
          onChanged: (t) => setState(() => _tab = t),
        ),
        if (_tab == 'apps') ...[
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320), // max-w-xs
              child: ZSelect(value: _job, title: 'Position', options: jobOpts, onChanged: (v) => setState(() => _job = v)),
            ),
          ),
          if (shown.isEmpty)
            const EmptyState(icon: 'users', title: 'No applications yet')
          else
            ZBoard(
              columns: stages,
              items: [
                for (final a in shown)
                  (
                    id: '${a['id']}',
                    col: '${a['stage']}',
                    title: '${a['name']}',
                    subtitle: '${a['jobTitle'] ?? ''}',
                    badge: a['stage'] == 'new' ? (tone: 'info', text: 'New') : null,
                  ),
              ],
              onMove: (it, to) => call(context, {'action': 'app.stage', 'id': it.id, 'stage': to}, 'Stage updated.'),
              onOpen: (it) => _app(context, apps.firstWhere((a) => '${a['id']}' == it.id), stages, call),
            ),
        ],
        if (_tab == 'jobs') ...[
          Align(
            alignment: Alignment.centerRight,
            child: ZButton('New job', icon: 'plus', size: 'sm', onPressed: () => _jobDrawer(context, d, null, reload)),
          ),
          DataCards<Map>(
            rows: jobs,
            empty: const EmptyState(icon: 'briefcase', title: 'No jobs yet', body: 'Create a position to show it on the careers page.'),
            columns: [
              (label: 'Position', cell: (j) => LinkText('${j['title']}', onTap: () => _jobDrawer(context, d, j, reload))),
              (label: 'Division', cell: (j) => Text(dn(j['division']))),
              (label: 'Type', cell: (j) => Text('${j['type'] ?? ''}')),
              (label: 'Closes', cell: (j) => Text('${j['closingDate'] ?? ''}'.isEmpty ? 'Open' : '${j['closingDate']}')),
              (label: 'Applicants', cell: (j) => Text('${apps.where((a) => a['jobId'] == j['id']).length}')),
              (
                label: 'Status',
                cell: (j) => StatusPill(j['published'] == true ? 'Published' : 'Draft', tone: j['published'] == true ? 'success' : 'warning'),
              ),
            ],
          ),
        ],
      ];
    },
  );

  Future<void> _jobDrawer(BuildContext context, Map d, Map? j, Future<void> Function() reload) async {
    final divisions = <Opt>[
      for (final v in List<Map>.from(d['divisions'] ?? const [])) (value: '${v['slug']}', label: '${v['name']}'),
      (value: 'group', label: 'Group'),
    ];
    final types = [for (final t in List.from(d['jobTypes'] ?? const [])) (value: '$t', label: '$t')];
    final f = RecordForm({
      'title': j?['title'] ?? '',
      'division': j?['division'] ?? divisions.first.value,
      'type': j?['type'] ?? 'Full-time',
      'location': j?['location'] ?? 'Kaduna',
      'closingDate': j?['closingDate'] ?? '',
      'summary': j?['summary'] ?? '',
      'description': j?['description'] ?? '',
      'requirements': j?['requirements'] ?? '',
      'published': j?['published'] == true,
    });
    final ok = await actionDrawer(
      context,
      title: j?['id'] != null ? 'Edit job' : 'New job',
      submit: 'Save',
      ready: () => f.s('title').isNotEmpty,
      lead: j?['id'] == null
          ? null
          : (ctx) => ZButton(
              'Delete',
              size: 'sm',
              variant: BtnVariant.danger,
              onPressed: () async {
                if (await confirmSheet(
                      ctx,
                      title: 'Delete this job?',
                      message: 'Applications already received are kept.',
                      confirmLabel: 'Delete',
                      danger: true,
                    ) &&
                    ctx.mounted) {
                  if (await _post(ctx, '/api/admin/recruitment', {'action': 'job.delete', 'id': j!['id']}, 'Job deleted.') && ctx.mounted) {
                    Navigator.of(ctx).pop(true);
                  }
                }
              },
            ),
      run: (ctx) => _post(ctx, '/api/admin/recruitment', {
        'action': 'job.save',
        'id': ?j?['id'],
        'job': {
          'title': f.s('title'),
          'division': f.v['division'],
          'type': f.v['type'],
          'location': f.s('location'),
          'summary': f.s('summary'),
          'description': f.s('description'),
          'requirements': f.s('requirements'),
          'closingDate': '${f.v['closingDate']}'.isEmpty ? null : f.v['closingDate'],
          'published': f.v['published'] == true,
        },
      }, 'Job saved.'),
      body: (ctx, set) => gapCol([
        Field(
          label: 'Title',
          required: true,
          child: ZInput(controller: f.t('title'), onChanged: (_) => set(() {})),
        ),
        Field(
          label: 'Division',
          child: ZSelect(value: '${f.v['division']}', title: 'Division', options: divisions, onChanged: (v) => set(() => f.v['division'] = v)),
        ),
        Field(
          label: 'Type',
          child: ZSelect(value: '${f.v['type']}', title: 'Type', options: types, onChanged: (v) => set(() => f.v['type'] = v)),
        ),
        Field(
          label: 'Location',
          child: ZInput(controller: f.t('location')),
        ),
        Field(
          label: 'Closing date',
          child: ZDatePicker(value: '${f.v['closingDate']}', onChanged: (v) => set(() => f.v['closingDate'] = v)),
        ),
        Field(
          label: 'One-line summary',
          child: ZInput(controller: f.t('summary')),
        ),
        Field(
          label: 'About the role',
          child: ZInput(controller: f.t('description'), lines: 6),
        ),
        Field(
          label: 'What we are looking for',
          child: ZInput(controller: f.t('requirements'), lines: 5),
        ),
        ZSwitch(
          value: f.v['published'] == true,
          label: f.v['published'] == true ? 'Published on the careers page' : 'Draft (not visible)',
          onChanged: (v) => set(() => f.v['published'] = v),
        ),
      ]),
    );
    f.dispose();
    if (ok) await reload(); // a delete also closes the drawer with true
  }

  Future<void> _app(BuildContext context, Map first, List<Opt> stages, Future<void> Function(BuildContext, Map<String, dynamic>, String) call) async {
    final note = TextEditingController();
    var a = first;
    var stage = '${a['stage']}';
    await showZDrawer<void>(
      context,
      title: '${a['name']}',
      body: (ctx) {
        final c = C.of(ctx);
        Widget panel(Widget child) => Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: c.panel.withValues(alpha: .6), borderRadius: BorderRadius.circular(16)),
          child: child,
        );
        Widget contact(String icon, String text, String url) => InkWell(
          onTap: () => openExternal(url),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ZIcon(icon, size: 16, color: c.link),
              const SizedBox(width: 6),
              Flexible(
                child: Text(text, style: T.sm.copyWith(color: c.link)),
              ),
            ],
          ),
        );
        return StatefulBuilder(
          builder: (ctx, set) => gapCol([
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${a['jobTitle'] ?? ''}', style: T.base.copyWith(color: c.muted)),
                Text('Applied ${a['applied'] ?? ''}', style: T.sm.copyWith(color: c.muted)),
              ],
            ),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                contact('mail', '${a['email'] ?? ''}', 'mailto:${a['email']}'),
                contact('phone', '${a['phone'] ?? ''}', 'tel:${a['phone']}'),
              ],
            ),
            Field(
              label: 'Stage',
              child: ZSelect(
                value: stage,
                title: 'Stage',
                options: stages,
                onChanged: (v) async {
                  set(() => stage = v);
                  await call(ctx, {'action': 'app.stage', 'id': a['id'], 'stage': v}, 'Stage updated.');
                },
              ),
            ),
            if ('${a['cover'] ?? ''}'.isNotEmpty)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _label(ctx, 'Cover note'),
                  const SizedBox(height: 6),
                  panel(Text('${a['cover']}', style: T.base.copyWith(color: c.fg))),
                ],
              ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label(ctx, 'CV'),
                const SizedBox(height: 6),
                if (List.from(a['files'] ?? const []).isEmpty)
                  Text('No CV attached.', style: T.sm.copyWith(color: c.muted))
                else
                  for (final f in List<Map>.from(a['files']))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: f['status'] == 'clean'
                          ? InkWell(
                              onTap: () => saveDownload(ctx, '/api/files/${f['id']}'),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ZIcon('download', size: 16, color: c.link),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      '${f['name']}',
                                      style: T.base.copyWith(color: c.link, decoration: TextDecoration.underline, decorationColor: c.link),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : Text(
                              '${f['name']} · ${f['status'] == 'pending' ? 'being scanned' : f['status']}',
                              style: T.base.copyWith(color: c.muted),
                            ),
                    ),
              ],
            ),
            gapCol([
              _label(ctx, 'Notes'),
              for (final n in List<Map>.from(a['notes'] ?? const []))
                panel(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${n['text'] ?? ''}', style: T.sm.copyWith(color: c.fg)),
                      const SizedBox(height: 4),
                      Text('${n['by'] ?? ''} · ${n['when'] ?? ''}', style: T.xs.copyWith(color: c.muted)),
                    ],
                  ),
                ),
              ZInput(controller: note, hint: 'Add a private note…', lines: 2, onChanged: (_) => set(() {})),
              Align(
                alignment: Alignment.centerLeft,
                child: ZButton(
                  'Add note',
                  size: 'sm',
                  variant: BtnVariant.soft,
                  onPressed: note.text.trim().isEmpty
                      ? null
                      : () async {
                          await call(ctx, {'action': 'app.note', 'id': a['id'], 'note': note.text}, 'Note added.');
                          if (!ctx.mounted) return;
                          // The website refreshes the open drawer: read the applicant again and show the new note.
                          final fresh = await ApiScope.read(ctx).get('/api/app/recruitment');
                          final again = List<Map>.from((fresh as Map)['apps'] ?? const []).where((x) => x['id'] == a['id']).firstOrNull;
                          set(() {
                            if (again != null) a = again;
                            note.clear();
                          });
                        },
                ),
              ),
            ], 12),
            Align(
              alignment: Alignment.centerLeft,
              child: ZButton(
                'Delete application',
                size: 'sm',
                variant: BtnVariant.ghost,
                onPressed: () async {
                  if (await confirmSheet(
                        ctx,
                        title: 'Delete this application?',
                        message: 'This removes the applicant’s details. This cannot be undone.',
                        confirmLabel: 'Delete',
                        danger: true,
                      ) &&
                      ctx.mounted) {
                    await call(ctx, {'action': 'app.delete', 'id': a['id']}, 'Application deleted.');
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  }
                },
              ),
            ),
          ], 20),
        );
      },
    );
    disposeLater([note]);
  }
}
