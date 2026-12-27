import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'page.dart';
import 'records.dart' show gapCol, mutedText;
import 'router.dart' show openHref;

// The Admin hub: Accounts, Roles, Settings, Activity log and System health, as the website's phone admin shows them.

Color _dangerFg(BuildContext context) => toneColorsOf(context, 'danger').$2;

/// `text-sm text-link underline` (or danger) as a tappable line.
Widget _textLink(
  BuildContext context,
  String label,
  VoidCallback onTap, {
  bool danger = false,
}) => InkWell(
  onTap: onTap,
  child: Text(
    label,
    style: T.sm.copyWith(
      color: danger ? _dangerFg(context) : C.of(context).link,
      decoration: TextDecoration.underline,
      decorationColor: danger ? _dangerFg(context) : C.of(context).link,
    ),
  ),
);

/// `field-label`: the label line above a group of controls.
Widget _groupLabel(BuildContext context, String t) => Text(
  t,
  style: T.sm.copyWith(fontWeight: FontWeight.w500, color: C.of(context).fg),
);

/// The page's main button on the right (`flex justify-end`).
Widget _endButton(String label, VoidCallback onTap) => Align(
  alignment: Alignment.centerRight,
  child: ZButton(label, icon: 'plus', onPressed: onTap),
);

// ───────────────────────────── /admin/users (UserManager.jsx) ─────────────────────────────

/// Sign-in accounts and their roles. Data: GET /api/app/users (loadUsers); saves POST /api/admin/users.
class UsersPage extends StatelessWidget {
  const UsersPage({super.key});

  Future<void> _edit(
    BuildContext context,
    Map d,
    Map? u,
    Future<void> Function() reload,
  ) async {
    final api = ApiScope.read(context);
    final roles = List<Map>.from(d['roles'] ?? const []);
    final byId = {for (final r in roles) '${r['id']}': r};
    final assignable = List<String>.from(d['assignable'] ?? const []);
    final canSetDirector = d['canSetDirector'] == true;
    final roleOpts = [
      for (final r in roles)
        if (assignable.contains(r['id']))
          (value: '${r['id']}', label: '${r['name']}'),
    ];
    final roleHints = {
      for (final r in roles)
        '${r['id']}': r['scope'] == 'division' ? 'Per division' : 'Group-wide',
    };
    final divOpts = [
      for (final v in List<Map>.from(d['divisions'] ?? const []))
        (
          value: '${v['slug']}',
          label: '${v['name']}'.replaceAll('Zulhaco ', ''),
        ),
      (value: '*', label: 'All divisions'),
    ];
    final existing = u != null;
    final name = TextEditingController(text: '${u?['name'] ?? ''}');
    final email = TextEditingController(text: '${u?['email'] ?? ''}');
    final title = TextEditingController(text: '${u?['title'] ?? ''}');
    var assignments = [
      for (final a in List<Map>.from(u?['assignments'] ?? const []))
        (
          roleId: '${a['roleId']}',
          divisions: List<String>.from(a['divisions'] ?? const []),
        ),
    ];
    if (assignments.isEmpty) {
      assignments = [(roleId: '', divisions: <String>[])];
    }
    var active = u == null ? true : u['active'] != false;
    var director = u?['director'] == true;
    String? link;
    String? scopeOf(String id) => byId[id]?['scope'] as String?;

    final saved = await actionDrawer(
      context,
      title: existing ? 'Edit staff member' : 'Add staff member',
      submit: 'Save',
      body: (ctx, set) => gapCol([
        Field(
          label: 'Full name',
          required: true,
          child: ZInput(controller: name),
        ),
        Field(
          label: 'Official email',
          required: true,
          hint: existing
              ? 'The email cannot be changed.'
              : 'They will use this to sign in.',
          child: ZInput(
            controller: email,
            keyboard: TextInputType.emailAddress,
            enabled: !existing,
          ),
        ),
        Field(
          label: 'Job title',
          hint: 'Shown on their profile. It does not change what they can do.',
          child: ZInput(controller: title),
        ),
        gapCol([
          _groupLabel(ctx, 'Roles (one person can hold several)'),
          for (final (i, a) in assignments.indexed)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: C.of(ctx).panel.withValues(alpha: .6),
                borderRadius: BorderRadius.circular(16),
              ),
              child: gapCol([
                ZSelect(
                  value: a.roleId,
                  options: roleOpts,
                  hints: roleHints,
                  placeholder: 'Choose a role',
                  onChanged: (v) => set(
                    () => assignments[i] = (
                      roleId: v,
                      divisions: scopeOf(v) == 'division'
                          ? a.divisions
                          : <String>[],
                    ),
                  ),
                ),
                if (scopeOf(a.roleId) == 'division')
                  ZMultiSelect(
                    value: a.divisions,
                    options: divOpts,
                    placeholder: 'Choose divisions',
                    onChanged: (v) => set(
                      () => assignments[i] = (
                        roleId: assignments[i].roleId,
                        divisions: v,
                      ),
                    ),
                  ),
                if (assignments.length > 1)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: _textLink(
                      ctx,
                      'Remove this role',
                      () => set(() => assignments.removeAt(i)),
                      danger: true,
                    ),
                  ),
              ], 8),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: ZButton(
              'Add another role',
              icon: 'plus',
              size: 'sm',
              variant: BtnVariant.soft,
              onPressed: () => set(
                () => assignments.add((roleId: '', divisions: <String>[])),
              ),
            ),
          ),
        ], 12),
        ZSwitch(
          value: active,
          onChanged: (v) => set(() => active = v),
          label: active ? 'Active: can sign in' : 'Inactive: cannot sign in',
        ),
        if (canSetDirector)
          gapCol([
            ZSwitch(
              value: director,
              onChanged: (v) => set(() => director = v),
              label: 'Company director (sees the registers of members, directors and significant control)',
            ),
            mutedText(
              ctx,
              'Only the owner account and existing directors can change this.',
            ),
          ], 4),
      ], 20),
      run: (ctx) => act(ctx, () async {
        final r = await api.post('/api/admin/users', {
          'email': email.text.trim(),
          'name': name.text.trim(),
          'title': title.text.trim(),
          'active': active,
          if (canSetDirector) 'director': director,
          'assignments': [
            for (final a in assignments)
              if (a.roleId.isNotEmpty)
                {
                  'roleId': a.roleId,
                  'divisions': scopeOf(a.roleId) == 'division'
                      ? a.divisions
                      : <String>[],
                },
          ],
        });
        link = r['resetLink'] as String?;
      }, done: existing ? 'Staff member updated.' : 'Staff member added.'),
    );
    disposeLater([name, email, title]);
    if (!saved) return;
    await reload();
    if (link != null && context.mounted) await _shareLink(context, link!);
  }

  Future<void> _shareLink(BuildContext context, String link) =>
      showZSheet<void>(
        context,
        title: 'Share this setup link',
        body: (ctx) => gapCol([
          mutedText(
            ctx,
            'Send this one-time link to the new staff member so they can set a password. Treat it like a password.',
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: C.of(ctx).panel,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SelectableText(
              link,
              style: T.sm.copyWith(color: C.of(ctx).fg),
            ),
          ),
        ], 12),
        footer: (ctx) => [
          ZButton(
            'Copy link',
            size: 'sm',
            variant: BtnVariant.outline,
            onPressed: () {
              Clipboard.setData(ClipboardData(text: link));
              toast(ctx, 'Link copied.');
            },
          ),
          ZButton('Done', size: 'sm', onPressed: () => Navigator.of(ctx).pop()),
        ],
      );

  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/users',
    load: (ctx) async => Map<String, dynamic>.from(
      await ApiScope.read(ctx).get('/api/app/users') as Map,
    ),
    builder: (context, d, reload) {
      final c = C.of(context);
      final staff = List<Map>.from(d['staff'] ?? const []);
      final byId = {
        for (final r in List<Map>.from(d['roles'] ?? const [])) '${r['id']}': r,
      };
      final canManage = d['canManage'] == true;
      return [
        const PageTitle(
          'Accounts',
          sub:
              'Sign-in accounts and their roles. One person can hold several roles; job titles are just labels. Roles that '
              'handle money or approvals are given by the CEO.',
        ),
        if (canManage)
          _endButton('Add staff', () => _edit(context, d, null, reload)),
        if (staff.isEmpty)
          const EmptyState(
            icon: 'users',
            title: 'No staff yet',
            body: 'Add your first team member to get started.',
          )
        else
          gapCol([
            for (final u in staff)
              ZCard(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Avatar(
                      name:
                          '${'${u['name'] ?? ''}'.isEmpty ? u['email'] : u['name']}',
                      src: u['photo'] as String?,
                      size: 44,
                    ),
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
                                '${'${u['name'] ?? ''}'.isEmpty ? u['email'] : u['name']}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: T.base.copyWith(color: c.fg),
                              ),
                              if (u['protected'] == true)
                                const StatusPill(
                                  'Protected',
                                  tone: 'info',
                                  dot: false,
                                  icon: 'lock',
                                ),
                              if (u['active'] == false)
                                const StatusPill(
                                  'Inactive',
                                  tone: 'danger',
                                  dot: false,
                                ),
                              if (u['director'] == true)
                                const StatusPill('Director', dot: false),
                            ],
                          ),
                          Text(
                            '${'${u['title'] ?? ''}'.isEmpty ? '' : '${u['title']} · '}${u['email'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.sm.copyWith(color: c.muted),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final a in List<Map>.from(
                                u['assignments'] ?? const [],
                              ))
                                StatusPill(
                                  '${byId['${a['roleId']}']?['name'] ?? a['roleId']}'
                                  '${List.from(a['divisions'] ?? const []).isEmpty ? '' : ' · ${List.from(a['divisions']).map((x) => x == '*' ? 'All' : '$x').join(', ')}'}',
                                  dot: false,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (canManage && u['protected'] != true) ...[
                      const SizedBox(width: 16),
                      ZButton(
                        'Edit',
                        size: 'sm',
                        variant: BtnVariant.soft,
                        onPressed: () => _edit(context, d, u, reload),
                      ),
                    ],
                  ],
                ),
              ),
          ], 12),
      ];
    },
  );
}

// ───────────────────────────── /admin/roles (RoleBuilder.jsx) ─────────────────────────────

/// Built-in and custom roles. Data: GET /api/app/roles (loadRoles); saves and deletes POST /api/admin/roles.
class RolesPage extends StatelessWidget {
  const RolesPage({super.key});

  Future<void> _open(
    BuildContext context,
    Map d,
    Map? role,
    Future<void> Function() reload,
  ) async {
    final api = ApiScope.read(context);
    final modules = List<Map>.from(d['modules'] ?? const []);
    final myCaps = List<String>.from(d['myCaps'] ?? const []);
    final isSuper = d['isSuper'] == true;
    final canManage = d['canManage'] == true;
    final id = role?['id'] as String?;
    final builtin = role?['builtin'] == true;
    final locked = builtin || !canManage;
    final name = TextEditingController(text: '${role?['name'] ?? ''}');
    final desc = TextEditingController(text: '${role?['description'] ?? ''}');
    var scope = '${role?['scope'] ?? 'division'}';
    final caps = <String>{
      ...List<String>.from(role?['capabilities'] ?? const []),
    };
    final busy = ValueNotifier(false);
    bool may(Map cap) =>
        isSuper || (cap['restricted'] != true && myCaps.contains(cap['key']));

    Future<void> save(BuildContext ctx) async {
      busy.value = true;
      final ok = await act(
        ctx,
        () => api.post('/api/admin/roles', {
          'id': ?id,
          'name': name.text.trim(),
          'description': desc.text.trim(),
          'scope': scope,
          'capabilities': caps.toList(),
        }),
        done: 'Role saved.',
      );
      busy.value = false;
      if (ok && ctx.mounted) Navigator.of(ctx).pop(true);
    }

    Future<void> del(BuildContext ctx) async {
      final sure = await confirmSheet(
        ctx,
        title: 'Delete “${name.text}”?',
        message: 'This cannot be undone. A role that is still assigned to someone cannot be deleted.',
        confirmLabel: 'Delete role',
        danger: true,
      );
      if (!sure || !ctx.mounted) return;
      final ok = await act(
        ctx,
        () => api.post('/api/admin/roles', {'action': 'delete', 'id': id}),
        done: 'Role deleted.',
      );
      if (ok && ctx.mounted) Navigator.of(ctx).pop(true);
    }

    final changed = await showZDrawer<bool>(
      context,
      title: id == null
          ? 'New role'
          : (builtin ? '${role!['name']} (built-in)' : 'Edit ${role!['name']}'),
      body: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final c = C.of(ctx);
          return gapCol([
            if (builtin)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.panel,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Built-in roles are locked. To change what a role can do, create a custom role.',
                  style: T.sm.copyWith(color: c.muted),
                ),
              ),
            Field(
              label: 'Role name',
              required: true,
              child: ZInput(controller: name, enabled: !locked && id == null),
            ),
            Field(
              label: 'Description',
              child: ZInput(controller: desc, lines: 2, enabled: !locked),
            ),
            Field(
              label: 'Where does it apply?',
              child: ZRadioGroup(
                value: scope,
                options: const [
                  (value: 'division', label: 'Per division'),
                  (value: 'group', label: 'Group-wide'),
                ],
                hints: const {
                  'division': 'Applies only to the divisions you choose when assigning it.',
                  'group': 'Applies across every division.',
                },
                onChanged: (v) {
                  if (!locked && id == null) set(() => scope = v);
                },
              ),
            ),
            gapCol([
              _groupLabel(ctx, 'Permissions'),
              for (final m in modules)
                Builder(
                  builder: (ctx) {
                    final mc = List<Map>.from(m['caps'] ?? const []);
                    final ks = [
                      for (final x in mc)
                        if (may(x) || locked) '${x['key']}',
                    ];
                    final all = ks.isNotEmpty && ks.every(caps.contains);
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: c.panel.withValues(alpha: .5),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${m['label']}',
                                    style: T.base.copyWith(color: c.fg),
                                  ),
                                ),
                                if (!locked && ks.isNotEmpty)
                                  _textLink(
                                    ctx,
                                    all ? 'Clear' : 'Select all',
                                    () => set(
                                      () => all
                                          ? caps.removeAll(ks)
                                          : caps.addAll(ks),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          gapCol([
                            for (final x in mc)
                              ZCheckbox(
                                value: caps.contains(x['key']),
                                enabled: !locked && may(x),
                                label: '${x['label']}',
                                note: x['restricted'] == true
                                    ? 'Super Admin only'
                                    : (!locked && !may(x)
                                          ? 'You do not hold this'
                                          : null),
                                onChanged: (_) => set(
                                  () => caps.contains(x['key'])
                                      ? caps.remove(x['key'])
                                      : caps.add('${x['key']}'),
                                ),
                              ),
                          ], 8),
                        ],
                      ),
                    );
                  },
                ),
            ], 16),
          ], 20);
        },
      ),
      footer: (ctx) => locked
          ? [
              ZButton(
                'Close',
                size: 'sm',
                variant: BtnVariant.outline,
                onPressed: () => Navigator.of(ctx).pop(false),
              ),
            ]
          : [
              if (id != null)
                ZButton(
                  'Delete',
                  size: 'sm',
                  variant: BtnVariant.danger,
                  onPressed: () => del(ctx),
                ),
              ZButton(
                'Cancel',
                size: 'sm',
                variant: BtnVariant.outline,
                onPressed: () => Navigator.of(ctx).pop(false),
              ),
              ValueListenableBuilder(
                valueListenable: busy,
                builder: (_, b, _) => ZButton(
                  'Save role',
                  size: 'sm',
                  loading: b,
                  onPressed: () => save(ctx),
                ),
              ),
            ],
    );
    disposeLater([name, desc, busy]);
    if (changed == true) await reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/roles',
    load: (ctx) async => Map<String, dynamic>.from(
      await ApiScope.read(ctx).get('/api/app/roles') as Map,
    ),
    builder: (context, d, reload) {
      final c = C.of(context);
      final roles = List<Map>.from(d['roles'] ?? const []);
      final inUse = Map<String, dynamic>.from(d['inUse'] ?? const {});
      return [
        const PageTitle(
          'Roles and permissions',
          sub:
              'Built-in roles are locked. Create custom roles for anything else. You can only grant permissions you hold '
              'yourself.',
        ),
        if (d['canManage'] == true)
          _endButton('New role', () => _open(context, d, null, reload)),
        gapCol([
          for (final r in roles)
            ZCard(
              padding: const EdgeInsets.all(16),
              onTap: () => _open(context, d, r, reload),
              child: gapCol([
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${r['name']}',
                        style: T.lg.copyWith(color: c.fg),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (r['builtin'] == true)
                      ZIcon('lock', size: 16, color: c.muted)
                    else
                      const StatusPill('Custom', tone: 'info', dot: false),
                  ],
                ),
                Text(
                  '${'${r['description'] ?? ''}'.isEmpty ? 'No description.' : r['description']}',
                  style: T.sm.copyWith(color: c.muted),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      StatusPill(
                        r['scope'] == 'group' ? 'Group-wide' : 'Per division',
                        dot: false,
                      ),
                      StatusPill(
                        '${List.from(r['capabilities'] ?? const []).length} permissions',
                        dot: false,
                      ),
                      if (((inUse['${r['id']}'] as num?) ?? 0) > 0)
                        StatusPill(
                          '${inUse['${r['id']}']} assigned',
                          tone: 'success',
                          dot: false,
                        ),
                    ],
                  ),
                ),
              ], 8),
            ),
        ], 12),
      ];
    },
  );
}

// ───────────────────────────── /admin/activity (ActivityList.jsx) ─────────────────────────────

/// The latest 200 actions as slim cards; tap one for the details. Data: GET /api/app/activity.
class ActivityPage extends StatelessWidget {
  const ActivityPage({super.key});

  static Future<void> open(BuildContext context, Map r) => showZSheet<void>(
    context,
    title: 'Activity',
    body: (ctx) {
      final c = C.of(ctx);
      Widget line(String k, Widget v) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 96,
              child: Text(k, style: T.sm.copyWith(color: c.muted)),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: DefaultTextStyle.merge(
                style: T.sm.copyWith(color: c.fg),
                child: v,
              ),
            ),
          ],
        ),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${r['text'] ?? ''}', style: T.base.copyWith(color: c.fg)),
          const SizedBox(height: 16),
          line('Who', Text('${r['actor'] ?? ''}')),
          line('When', Text('${r['whenFull'] ?? ''}')),
          line('Action', Text('${r['actionText'] ?? ''}')),
          if (r['record'] != null)
            line(
              'Record',
              r['href'] != null
                  ? InkWell(
                      onTap: () {
                        Navigator.of(ctx).pop();
                        openHref(context, '${r['href']}');
                      },
                      child: Text(
                        '${r['record']}',
                        style: TextStyle(color: c.link),
                      ),
                    )
                  : Text('${r['record']}'),
            ),
          for (final l in List<List>.from(r['lines'] ?? const []))
            line('${l[0]}', Text('${l[1]}')),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/activity',
    load: (ctx) async => Map<String, dynamic>.from(
      await ApiScope.read(ctx).get('/api/app/activity') as Map,
    ),
    builder: (context, d, reload) {
      final rows = List<Map>.from(d['rows'] ?? const []);
      return [
        const PageTitle(
          'Activity log',
          sub: 'The latest 200 actions. Tap one for the details. Entries cannot be edited or deleted from the website.',
        ),
        ActivityRows(rows),
      ];
    },
  );
}

/// ActivityList.jsx: slim cards (text, time on the right, 6px apart); tap one for the full entry.
class ActivityRows extends StatelessWidget {
  const ActivityRows(this.rows, {super.key, this.empty = 'No activity yet.'});
  final List<Map> rows;
  final String empty;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    if (rows.isEmpty) return mutedText(context, empty);
    return gapCol([
      for (final r in rows)
        ZCard(
          radius: 16,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          onTap: () => ActivityPage.open(context, r),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  '${r['text'] ?? ''}',
                  style: T.sm.copyWith(color: c.fg, height: 1.375),
                ),
              ),
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '${r['when'] ?? ''}',
                  style: TextStyle(
                    fontSize: 11,
                    color: c.muted,
                    fontFeatures: T.tabular,
                  ),
                ),
              ),
            ],
          ),
        ),
    ], 6);
  }
}

// ───────────────────────────── /admin/system (system page + TestDataPanel.jsx) ─────────────────────────────

/// One block of system rows (lib/core/home-blocks.js): a name, a few words and a figure or a status.
class _SystemPanel extends StatelessWidget {
  const _SystemPanel(this.p);
  final Map p;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context), body = p['body'] as Map? ?? const {};
    final rows = List<Map>.from(body['rows'] ?? const []), note = '${p['note'] ?? ''}';
    return Panel(
      title: '${p['title']}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (rows.isEmpty) Text('${body['empty'] ?? 'Nothing yet.'}', style: T.sm.copyWith(color: c.muted)),
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) Divider(height: 1, color: c.line),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(children: [
              Expanded(
                child: Text(['${r['ref'] ?? r['label'] ?? ''}', '${r['text'] ?? ''}'].where((x) => x.isNotEmpty).toSet().join(', '),
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: T.base.copyWith(color: c.fg)),
              ),
              const SizedBox(width: 12),
              if ((r['right'] as Map?)?['badge'] case final Map b)
                StatusPill('${b['label'] ?? ''}', tone: '${b['tone'] ?? 'neutral'}')
              else
                Text('${(r['right'] as Map?)?['value'] ?? (r['right'] as Map?)?['text'] ?? r['value'] ?? ''}',
                    style: T.base.copyWith(fontWeight: FontWeight.w500, color: c.fg, fontFeatures: T.tabular)),
            ]),
          ),
        ],
        if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(note, style: T.sm.copyWith(color: c.muted))),
      ]),
    );
  }
}

/// Background jobs, email, uploads, configuration and (owner only) test data. Data: GET /api/app/system.
class SystemPage extends StatelessWidget {
  const SystemPage({super.key});
  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/system',
    gap: 24,
    load: (ctx) async => Map<String, dynamic>.from(
      await ApiScope.read(ctx).get('/api/app/system') as Map,
    ),
    builder: (context, d, reload) {
      final c = C.of(context);
      final figures = List<Map>.from(d['figures'] ?? const []);
      final config = List<Map>.from(d['config'] ?? const []);
      return [
        const PageTitle(
          'System health',
          sub: 'Background jobs, email delivery, uploads and which services are configured. Values of keys are never shown.',
        ),
        for (final rows in [
          [
            for (final x in List<Map>.from(d['attention'] ?? const []))
              if (((x['n'] as num?) ?? 0) > 0)
                Item(
                  icon: 'alert',
                  tone: 'warning',
                  title: '${x['label']}',
                  value: '${x['n']}',
                  onTap: x['href'] == null ? null : () => openHref(context, '${x['href']}'),
                ),
          ],
          [
            for (final f in figures)
              Item(
                icon: '${f['icon'] ?? 'chart'}',
                tone: {'danger', 'warning'}.contains(f['tone']) ? '${f['tone']}' : null,
                title: '${f['label']}',
                sub: f['hint'] as String?,
                value: '${f['text'] ?? f['value']}',
                onTap: f['href'] == null ? null : () => openHref(context, '${f['href']}'),
              ),
          ],
        ])
          if (rows.isNotEmpty) Items(children: rows),
        for (final p in List<Map>.from(d['panels'] ?? const [])) _SystemPanel(p),
        Panel(
          title: 'Configuration',
          child: Column(
            children: [
              for (final (i, x) in config.indexed) ...[
                if (i > 0) Divider(height: 1, color: c.line),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      ZIcon(
                        x['ok'] == true
                            ? 'success'
                            : (x['need'] == true ? 'error' : 'info'),
                        size: 20,
                        color: x['ok'] == true
                            ? toneColorsOf(context, 'success').$2
                            : (x['need'] == true
                                  ? _dangerFg(context)
                                  : c.muted),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: '${x['label']}'),
                              if ('${x['note'] ?? ''}'.isNotEmpty)
                                TextSpan(
                                  text: '  ${x['note']}',
                                  style: T.sm.copyWith(color: c.muted),
                                ),
                            ],
                          ),
                          style: T.base.copyWith(color: c.fg),
                        ),
                      ),
                      const SizedBox(width: 12),
                      StatusPill(
                        x['ok'] == true
                            ? 'Set'
                            : (x['need'] == true ? 'Missing' : 'Not set'),
                        tone: x['ok'] == true
                            ? 'success'
                            : (x['need'] == true ? 'danger' : 'neutral'),
                        dot: false,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (d['owner'] == true && d['testdata'] != null)
          _TestData(Map<String, dynamic>.from(d['testdata'] as Map), reload),
      ];
    },
  );
}

const _divShort = {
  '*': 'All',
  'prints': 'Prints',
  'multimedia': 'Multimedia',
  'apparel': 'Apparel',
  'aid': 'Aid',
};

/// Super Admin only: add test logins and fake records, clear them, and the one-way go-live clear-out.
class _TestData extends StatefulWidget {
  const _TestData(this.s, this.reload);
  final Map<String, dynamic> s;
  final Future<void> Function() reload;
  @override
  State<_TestData> createState() => _TestDataState();
}

class _TestDataState extends State<_TestData> {
  final _confirm = TextEditingController();
  String? _mode; // 'clear' | 'golive'
  bool _busy = false;

  @override
  void dispose() {
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _run(Map<String, dynamic> body, String done) async {
    setState(() => _busy = true);
    final api = ApiScope.read(context);
    final ok = await act(
      context,
      () => api.post('/api/admin/testdata', body),
      done: done,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        _mode = null;
        _confirm.clear();
      }
    });
    if (ok) await widget.reload();
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final s = widget.s;
    final logins = List<Map>.from(s['logins'] ?? const []);
    final problems = List<String>.from(s['problems'] ?? const []);
    final preview = Map<String, dynamic>.from(s['preview'] ?? const {});
    if (s['locked'] == true) {
      return Panel(
        title: 'Test data',
        child: Row(
          children: [
            ZIcon('lock', size: 18, color: c.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'The site is live. Test data was cleared and is switched off for good.',
                style: T.base.copyWith(color: c.fg),
              ),
            ),
          ],
        ),
      );
    }
    final word = _mode == 'golive' ? 'GO LIVE' : 'CLEAR';
    final (dbg, dfg) = toneColorsOf(context, 'danger');
    final (wbg, wfg) = toneColorsOf(context, 'warning');
    return Panel(
      title: 'Test data',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (s['seededAt'] == null)
            gapCol([
              mutedText(
                context,
                'Adds a sign-in for every role (Staff for each division) and two test clients, then fake requests, quotes, '
                'orders, invoices, payments and tasks. No email is sent and no money moves. Takes about a minute.',
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: ZButton(
                  'Add test logins and data',
                  icon: 'plus',
                  loading: _busy && _mode == null,
                  onPressed: _busy
                      ? null
                      : () => _run({
                          'action': 'seed',
                        }, 'Test logins and data added.'),
                ),
              ),
            ], 12)
          else
            gapCol([
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'Password for every test sign-in: '),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: c.tint,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: SelectableText(
                          '${s['password'] ?? ''}',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            color: c.fg,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                style: T.base.copyWith(color: c.fg),
              ),
              Text(
                'Staff sign in at /admin/login, clients at /account/login.',
                style: T.sm.copyWith(color: c.muted),
              ),
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: c.line),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    for (final (i, l) in logins.indexed) ...[
                      if (i > 0) Divider(height: 1, color: c.line),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: _LoginRow(l),
                      ),
                    ],
                  ],
                ),
              ),
              if (problems.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: wbg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Theme(
                    data: Theme.of(context)
                        .copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        '${problems.length} test records could not be made',
                        style: T.sm.copyWith(color: wfg),
                      ),
                      children: [
                        for (final p in problems)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '•  $p',
                              style: T.sm.copyWith(color: wfg),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ], 12),
          const SizedBox(height: 24),
          Divider(height: 1, color: c.line),
          const SizedBox(height: 20),
          Text(
            'Clear',
            style: T.base.copyWith(fontWeight: FontWeight.w600, color: c.fg),
          ),
          const SizedBox(height: 4),
          Text(
            'Now: ${preview['records'] ?? 0} records and ${preview['accounts'] ?? 0} sign-in accounts would go (every client and '
            'every test login). Your account, other staff you added yourself, settings, roles and website content stay.',
            style: T.sm.copyWith(color: c.muted),
          ),
          const SizedBox(height: 12),
          if (_mode == null)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ZButton(
                  'Clear test data',
                  icon: 'refresh',
                  variant: BtnVariant.outline,
                  onPressed: _busy
                      ? null
                      : () => setState(() => _mode = 'clear'),
                ),
                ZButton(
                  'Clear and go live',
                  icon: 'flag',
                  variant: BtnVariant.danger,
                  onPressed: _busy
                      ? null
                      : () => setState(() => _mode = 'golive'),
                ),
              ],
            )
          else
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: dbg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: gapCol([
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: _mode == 'golive'
                            ? 'This deletes the records and accounts above and then switches test data off on this site for good. It cannot be undone. '
                            : 'This deletes the records and accounts above. It cannot be undone; you can add fresh test data afterwards. ',
                      ),
                      const TextSpan(text: 'Type '),
                      TextSpan(
                        text: word,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const TextSpan(text: ' to confirm.'),
                    ],
                  ),
                  style: T.sm.copyWith(color: dfg),
                ),
                ZInput(controller: _confirm, onChanged: (_) => setState(() {})),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ZButton(
                      _mode == 'golive'
                          ? 'Clear and go live'
                          : 'Clear test data',
                      variant: BtnVariant.danger,
                      loading: _busy,
                      onPressed:
                          _busy || _confirm.text.trim().toUpperCase() != word
                          ? null
                          : () => _run(
                              {'action': _mode, 'confirm': _confirm.text},
                              _mode == 'golive'
                                  ? 'Cleared. The site is live.'
                                  : 'Test data cleared.',
                            ),
                    ),
                    ZButton(
                      'Cancel',
                      variant: BtnVariant.ghost,
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _mode = null;
                              _confirm.clear();
                            }),
                    ),
                  ],
                ),
              ], 12),
            ),
        ],
      ),
    );
  }
}

// ───────────────────────────── /admin/settings (SettingsForm.jsx) ─────────────────────────────

/// Settings, in the website's sections. Data: GET /api/app/settings (loadSettings); saves POST /api/admin/settings.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/settings',
    gap: 16,
    load: (ctx) async => Map<String, dynamic>.from(
      await ApiScope.read(ctx).get('/api/app/settings') as Map,
    ),
    builder: (context, d, reload) => [
      const PageTitle('Settings'),
      _SettingsForm(key: ValueKey(d.hashCode), d: d),
    ],
  );
}

const _days = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];
const _biz = 'Business setting: changed by the CEO or CFO.';
const _tech =
    'Technical setting: changed by the Super Admin or Technical Lead.';
const _moduleNames = [
  ('tasks', 'Tasks and checklists'),
  ('targets', 'Targets and KPIs'),
  ('reports', 'Monthly division reports'),
  ('marketing', 'Marketing hub'),
  ('expenses', 'Expenses and budgets'),
  ('inventory', 'Stock and suppliers'),
  ('people', 'Staff directory and leave'),
  ('recruitment', 'Recruitment and careers page'),
  ('finance', 'Invoices, ledger and reports'),
  ('payroll', 'Payroll and payslips'),
];

String _toT(num m) =>
    '${'${m ~/ 60}'.padLeft(2, '0')}:${'${m % 60}'.padLeft(2, '0')}';
int _fromT(String t) {
  final p = t.split(':').map(int.parse).toList();
  return p[0] * 60 + p[1];
}

List<String> _lines(String t) =>
    t.split('\n').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
num? _numOrNull(String t) =>
    t.trim().isEmpty ? null : num.tryParse(t.trim().replaceAll(',', ''));
String _s(dynamic v) => v == null ? '' : '$v';

class _SettingsForm extends StatefulWidget {
  const _SettingsForm({super.key, required this.d});
  final Map<String, dynamic> d;
  @override
  State<_SettingsForm> createState() => _SettingsFormState();
}

class _SettingsFormState extends State<_SettingsForm> {
  late final Map<String, dynamic> s = Map<String, dynamic>.from(
    widget.d['settings'] as Map,
  );
  late final bool tech = (widget.d['allow'] as Map?)?['tech'] == true,
      biz = (widget.d['allow'] as Map?)?['biz'] == true;
  late final List<Map> divisions = List<Map>.from(
    widget.d['divisions'] ?? const [],
  );
  final _ctl = <String, TextEditingController>{};
  late Map<String, dynamic> schedule = {
    for (var i = 0; i < 7; i++)
      '$i': (s['schedule'] as Map?)?['$i'] == null
          ? null
          : List<num>.from((s['schedule'] as Map)['$i']),
  };
  late Map<String, dynamic> methods = {
    'transfer': true,
    'ussd': true,
    'card': true,
    ...?((s['payments'] as Map?)?['methods'] as Map?),
  };
  late bool useSub = (s['payments'] as Map?)?['useSubaccounts'] == true;
  late String feeBearer =
      '${(s['payments'] as Map?)?['feeBearer'] ?? 'account'}';
  late bool selfApproval = s['allowSelfApproval'] == true,
      donations = s['donationsEnabled'] == true;
  late String require2fa = '${s['require2fa'] ?? 'off'}';
  late Map<String, dynamic> modules = Map<String, dynamic>.from(
    s['modules'] ?? const {},
  );
  late List<
    ({
      TextEditingController bank,
      TextEditingController name,
      TextEditingController number,
    })
  >
  banks = [
    for (final b in List<Map>.from(s['bankDetails'] ?? const []))
      (
        bank: TextEditingController(text: _s(b['bank'])),
        name: TextEditingController(text: _s(b['accountName'])),
        number: TextEditingController(text: _s(b['accountNumber'])),
      ),
  ];
  late List<
    ({String id, TextEditingController label, TextEditingController days})
  >
  leave = [
    for (final t in List<Map>.from(s['leaveTypes'] ?? const []))
      (
        id: '${t['id']}',
        label: TextEditingController(text: _s(t['label'])),
        days: TextEditingController(text: _s(t['daysPerYear'])),
      ),
  ];
  bool _busy = false;

  /// One text box per setting key, filled from the settings the first time it is asked for.
  TextEditingController t(String k, [dynamic init]) =>
      _ctl.putIfAbsent(k, () => TextEditingController(text: _s(init)));

  @override
  void dispose() {
    for (final x in _ctl.values) {
      x.dispose();
    }
    for (final b in banks) {
      b.bank.dispose();
      b.name.dispose();
      b.number.dispose();
    }
    for (final l in leave) {
      l.label.dispose();
      l.days.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final api = ApiScope.read(context);
    final spend = Map.from(s['spendLimits'] ?? const {});
    await act(context, () async {
      await api.post('/api/admin/settings', {
        'phones': _lines(t('phonesT').text),
        'email': t('email').text.trim(),
        'address': t('address').text.trim(),
        'whatsapp': t('whatsapp').text.trim(),
        'hoursText': _lines(t('hoursT').text),
        'schedule': schedule,
        'notifyEmails': _lines(t('notifyT').text),
        'divisionEmails': {
          for (final dv in divisions)
            if (t('div:${dv['slug']}').text.trim().isNotEmpty)
              '${dv['slug']}': t('div:${dv['slug']}').text.trim(),
        },
        'quoteTier1Limit': _numOrNull(t('quoteTier1Limit').text) ?? 0,
        'spendLimits': {
          'eitherDirectorUpTo':
              _numOrNull(
                t('either', spend['eitherDirectorUpTo'] ?? 50000).text,
              ) ??
              0,
          'cfoUpTo': _numOrNull(t('cfo', spend['cfoUpTo'] ?? 250000).text) ?? 0,
        },
        'allowSelfApproval': selfApproval,
        'donationsEnabled': donations,
        'responseTargetMinutes':
            _numOrNull(t('responseTargetMinutes').text) ?? 0,
        'warnAfterMinutes': _numOrNull(t('warnAfterMinutes').text) ?? 0,
        'social': s['social'] ?? {},
        'payments': {
          'methods': methods,
          'useSubaccounts': useSub,
          'feeBearer': feeBearer,
          'subaccounts': {
            for (final dv in divisions)
              if (t('sub:${dv['slug']}').text.trim().isNotEmpty)
                '${dv['slug']}': t('sub:${dv['slug']}').text.trim(),
          },
        },
        'require2fa': require2fa,
        'modules': modules,
        'vatRate': _numOrNull(t('vatRate').text) ?? 0,
        'vatNumber': t('vatNumber').text.trim(),
        'depositPercent': _numOrNull(t('depositPercent').text),
        'bankDetails': [
          for (final b in banks)
            if (b.number.text.trim().isNotEmpty)
              {
                'bank': b.bank.text.trim(),
                'accountName': b.name.text.trim(),
                'accountNumber': b.number.text.trim(),
              },
        ],
        'leaveTypes': [
          for (final l in leave)
            {
              'id': l.id,
              'label': l.label.text.trim(),
              'daysPerYear': _numOrNull(l.days.text),
            },
        ],
      });
    }, done: 'Settings saved.');
    if (mounted) setState(() => _busy = false);
  }

  /// A settings card: title, the lock note when the person may not change it, then the fields (dimmed and inert).
  Widget _section(
    String title,
    List<Widget> children, {
    bool locked = false,
    String? note,
  }) {
    final c = C.of(context);
    final body = gapCol([
      Text(title, style: T.section.copyWith(color: c.fg)),
      if (locked && note != null)
        Text(note, style: T.sm.copyWith(color: c.muted)),
      ...children,
    ], 16);
    return ZCard(
      child: locked
          ? IgnorePointer(child: Opacity(opacity: .6, child: body))
          : body,
    );
  }

  Widget _input(
    String label,
    String key,
    dynamic init, {
    String? hint,
    bool number = false,
    int lines = 1,
    bool email = false,
  }) => Field(
    label: label,
    hint: hint,
    child: ZInput(
      controller: t(key, init),
      lines: lines,
      keyboard: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : (email
                ? TextInputType.emailAddress
                : (lines > 1 ? TextInputType.multiline : null)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    Widget ghostRemove(VoidCallback f) =>
        ZButton('Remove', size: 'sm', variant: BtnVariant.ghost, onPressed: f);
    return gapCol([
      _section('Contact details', [
        _input(
          'Phone numbers (one per line)',
          'phonesT',
          List.from(s['phones'] ?? const []).join('\n'),
          lines: 2,
        ),
        _input('WhatsApp number', 'whatsapp', s['whatsapp']),
        _input('Public email', 'email', s['email'], email: true),
        _input('Address', 'address', s['address']),
        _input(
          'Working hours text shown on the site (one per line)',
          'hoursT',
          List.from(s['hoursText'] ?? const []).join('\n'),
          lines: 2,
        ),
      ]),
      _section('Working schedule (West Africa Time)', [
        Text(
          'The response-time clock only runs during these hours.',
          style: T.sm.copyWith(color: c.muted),
        ),
        gapCol([
          for (var i = 0; i < 7; i++)
            gapCol([
              Text(_days[i], style: T.base.copyWith(color: c.fg)),
              ZSwitch(
                value: schedule['$i'] != null,
                onChanged: (on) => setState(
                  () => schedule['$i'] = on ? <num>[540, 1020] : null,
                ),
                label: schedule['$i'] != null ? 'Open' : 'Closed',
              ),
              if (schedule['$i'] != null) ...[
                ZTimePicker(
                  value: _toT((schedule['$i'] as List)[0] as num),
                  onChanged: (v) => setState(
                    () => schedule['$i'] = [
                      _fromT(v),
                      (schedule['$i'] as List)[1],
                    ],
                  ),
                ),
                ZTimePicker(
                  value: _toT((schedule['$i'] as List)[1] as num),
                  onChanged: (v) => setState(
                    () => schedule['$i'] = [
                      (schedule['$i'] as List)[0],
                      _fromT(v),
                    ],
                  ),
                ),
              ],
              // The website's grid keeps two empty cells for a closed day, so its row gaps stay.
              if (schedule['$i'] == null) ...[
                const SizedBox.shrink(),
                const SizedBox.shrink(),
              ],
            ], 12),
        ], 12),
      ]),
      _section('Notifications and response targets', [
        _input(
          'Staff notification emails (one per line)',
          'notifyT',
          List.from(s['notifyEmails'] ?? const []).join('\n'),
          lines: 2,
        ),
        for (final dv in divisions)
          _input(
            '${dv['name']} inbox (optional)',
            'div:${dv['slug']}',
            (s['divisionEmails'] as Map?)?[dv['slug']],
            email: true,
          ),
        _input(
          'Reminder after (working minutes)',
          'warnAfterMinutes',
          s['warnAfterMinutes'],
          number: true,
        ),
        _input(
          'Response target (working minutes)',
          'responseTargetMinutes',
          s['responseTargetMinutes'],
          number: true,
        ),
      ]),
      _section('Approvals and switches', locked: !biz, note: _biz, [
        _input(
          'One-approval limit for quotes (₦)',
          'quoteTier1Limit',
          s['quoteTier1Limit'],
          number: true,
          hint: 'Quotes above this need two executive approvals.',
        ),
        _input(
          'Spending either director may approve, up to (₦)',
          'either',
          (s['spendLimits'] as Map?)?['eitherDirectorUpTo'] ?? 50000,
          number: true,
          hint: 'Once directors are marked on Users.',
        ),
        _input(
          'Spending the CFO approves, up to (₦)',
          'cfo',
          (s['spendLimits'] as Map?)?['cfoUpTo'] ?? 250000,
          number: true,
          hint: 'The CEO is told. Above this, both directors approve.',
        ),
        ZSwitch(
          value: selfApproval,
          onChanged: (v) => setState(() => selfApproval = v),
          label: 'Allow executives to approve quotes they created (above the limit)',
        ),
        ZSwitch(
          value: donations,
          onChanged: (v) => setState(() => donations = v),
          label: 'Online donations are open (turn on only after Paystack confirms)',
        ),
      ]),
      _section('Security', locked: !tech, note: _tech, [
        Field(
          label: 'Two-factor sign-in for staff',
          hint: 'People who must use it are asked to set it up the next time they sign in. Recovery codes protect against a lost phone.',
          child: ZSelect(
            value: require2fa,
            title: 'Two-factor policy',
            options: const [
              (value: 'off', label: 'Optional (people choose)'),
              (
                value: 'executives',
                label: 'Required for the CEO, CFO and Super Admin',
              ),
              (value: 'all', label: 'Required for all staff'),
            ],
            onChanged: (v) => setState(() => require2fa = v),
          ),
        ),
      ]),
      _section('Invoicing', locked: !biz, note: _biz, [
        Text(
          'Your accountant should confirm VAT before you rely on it. Leave VAT at 0 if you do not charge it.',
          style: T.sm.copyWith(color: c.muted),
        ),
        _input('VAT rate (%)', 'vatRate', s['vatRate'] ?? 0, number: true),
        _input('VAT number', 'vatNumber', s['vatNumber']),
        _input(
          'Default deposit (%)',
          'depositPercent',
          s['depositPercent'],
          number: true,
          hint: 'Optional',
        ),
        _groupLabel(context, 'Bank accounts shown on invoices'),
        for (final (i, b) in banks.indexed)
          gapCol([
            ZInput(controller: b.bank, hint: 'Bank'),
            ZInput(controller: b.name, hint: 'Account name'),
            ZInput(
              controller: b.number,
              hint: 'Account number',
              keyboard: TextInputType.number,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: ghostRemove(
                () => setState(() {
                  final x = banks.removeAt(i);
                  disposeLater([x.bank, x.name, x.number]);
                }),
              ),
            ),
          ], 12),
        if (banks.length < 5)
          Align(
            alignment: Alignment.centerLeft,
            child: ZButton(
              'Add a bank account',
              size: 'sm',
              variant: BtnVariant.soft,
              onPressed: () => setState(
                () => banks.add((
                  bank: TextEditingController(),
                  name: TextEditingController(),
                  number: TextEditingController(),
                )),
              ),
            ),
          ),
      ]),
      _section('Online payments', locked: !biz, note: _biz, [
        Text(
          'Payments settle straight to the bank account set in your Paystack dashboard. Turn off any option your customers '
          'should not see.',
          style: T.sm.copyWith(color: c.muted),
        ),
        for (final (k, l) in const [
          (
            'transfer',
            'Bank transfer (one-time account number; ask Paystack support to enable Pay with Transfer)',
          ),
          ('ussd', 'USSD (GTBank *737#)'),
          ('card', 'Debit card (Paystack\'s secure window)'),
        ])
          ZSwitch(
            value: methods[k] == true,
            onChanged: (v) => setState(() => methods[k] = v),
            label: l,
          ),
        ZSwitch(
          value: useSub,
          onChanged: (v) => setState(() => useSub = v),
          label: 'Send each division\'s payments to its own bank account (Paystack subaccounts)',
        ),
        if (useSub) ...[
          for (final dv in divisions)
            _input(
              '${dv['name']} subaccount code',
              'sub:${dv['slug']}',
              ((s['payments'] as Map?)?['subaccounts'] as Map?)?[dv['slug']],
              hint: 'From Paystack: Subaccounts. Looks like ACCT_xxxxxxxx. Leave empty to use the main account.',
            ),
          Field(
            label: 'Who pays the Paystack fee',
            child: ZSelect(
              value: feeBearer,
              options: const [
                (value: 'account', label: 'Main account (Zulhaco Horizon Ltd)'),
                (value: 'subaccount', label: 'The division\'s subaccount'),
              ],
              onChanged: (v) => setState(() => feeBearer = v),
            ),
          ),
        ],
      ]),
      _section('Leave types', locked: !biz, note: _biz, [
        Text(
          'Days per year is optional. Leave it empty to record leave without a balance.',
          style: T.sm.copyWith(color: c.muted),
        ),
        for (final (i, l) in leave.indexed)
          gapCol([
            ZInput(controller: l.label, hint: 'Leave type'),
            ZInput(
              controller: l.days,
              hint: 'Days per year',
              keyboard: TextInputType.number,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: ghostRemove(
                () => setState(() {
                  final x = leave.removeAt(i);
                  disposeLater([x.label, x.days]);
                }),
              ),
            ),
          ], 12),
        Align(
          alignment: Alignment.centerLeft,
          child: ZButton(
            'Add a leave type',
            size: 'sm',
            variant: BtnVariant.soft,
            onPressed: () => setState(
              () => leave.add((
                id: 'type-${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}',
                label: TextEditingController(),
                days: TextEditingController(),
              )),
            ),
          ),
        ),
      ]),
      _section('Modules', locked: !tech, note: _tech, [
        Text(
          'Turn a module off to hide it from everyone without losing its data.',
          style: T.sm.copyWith(color: c.muted),
        ),
        for (final (k, l) in _moduleNames)
          ZSwitch(
            value: modules[k] != false,
            onChanged: (v) => setState(() => modules[k] = v),
            label: l,
          ),
      ]),
      Align(
        alignment: Alignment.centerLeft,
        child: ZButton(
          'Save settings',
          size: 'lg',
          loading: _busy,
          onPressed: _busy ? null : _save,
        ),
      ),
    ], 20);
  }
}

/// One test login: role and email; the divisions badge on the right, or under them when it does not fit
/// (`flex-wrap` with `basis-52` on the website).
class _LoginRow extends StatelessWidget {
  const _LoginRow(this.l);
  final Map l;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final divs = List.from(l['divisions'] ?? const []);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${l['role']}',
          style: T.base.copyWith(fontWeight: FontWeight.w500, color: c.fg),
        ),
        Text('${l['email']}', style: T.sm.copyWith(color: c.muted)),
      ],
    );
    if (divs.isEmpty) return SizedBox(width: double.infinity, child: info);
    final pill = StatusPill(
      divs.map((x) => _divShort[x] ?? '$x').join(', '),
      dot: false,
    );
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 208),
            child: info,
          ),
          pill,
        ],
      ),
    );
  }
}
