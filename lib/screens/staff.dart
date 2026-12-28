import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/sound.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'page.dart';
import 'router.dart';
import 'settings.dart' show settingsGroup, settingsRow;
import 'take_payment.dart' show ErrorBox;

// Staff and positions, and one person (approved 27 Dec 2026). Data: GET /api/app/users; saves POST /api/admin/users.

Future<Map<String, dynamic>> _load(BuildContext context) async =>
    Map<String, dynamic>.from(await ApiScope.read(context).get('/api/app/users') as Map);

List<String> _ids(Object? v) => List<String>.from(v as List? ?? const []);

/// Everyone who can sign in, with their position.
class StaffPage extends StatelessWidget {
  const StaffPage({super.key});
  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/users',
        load: _load,
        builder: (context, d, reload) {
          Future<void> open(String id) async {
            await openHref(context, '/admin/users/$id');
            await reload();
          }

          final staff = List<Map>.from(d['staff'] ?? const []);
          return [
            PageHeader(
              title: 'Staff and positions',
              action: d['canManage'] == true ? ZButton('Add a person', icon: 'plus', onPressed: () => open('new')) : null,
            ),
            Items(children: [
              for (final u in staff)
                Item(
                  icon: 'user',
                  title: '${u['name'] ?? ''}'.isEmpty ? '${u['email']}' : '${u['name']}',
                  sub: '${u['positions'] ?? ''}${u['active'] == false ? ', cannot sign in' : ''}',
                  onTap: () => open('${u['uid']}'),
                ),
              if (staff.isEmpty) const Item(icon: 'users', title: 'Nobody yet', sub: 'Add the first person'),
            ]),
            for (final i in settingsGroup(context, 'Staff')) Items(children: [settingsRow(context, i)]),
          ];
        },
      );
}

const _mailDomain = '@zulhacogroup.com';

/// "Halima Yusuf" -> "halima", or "halima.yusuf" when that is taken. The website checks the name when it is saved.
String suggestMailName(String full, List<String> taken) {
  final words = full.toLowerCase().replaceAll(RegExp(r'[^a-z\s]'), '').trim().split(RegExp(r'\s+'));
  final names = [words.first, if (words.length > 1) '${words.first}.${words.last}'];
  return names.where((n) => n.length > 1 && n.length <= 30 && !taken.contains(n)).firstOrNull ?? '';
}

/// Position first, then what the person can do. Choosing a position sets every switch; one can be changed after.
/// [uid] "new": add someone.
class PersonPage extends StatefulWidget {
  const PersonPage({super.key, required this.uid});
  final String uid;
  @override
  State<PersonPage> createState() => _PersonPageState();
}

class _PersonPageState extends State<PersonPage> {
  final _name = TextEditingController(), _email = TextEditingController(), _mail = TextEditingController();
  Map? _u; // the person, as saved
  List<String> _positions = [], _on = [];
  bool _active = true, _director = false, _filled = false, _busy = false, _mailTyped = false;
  String _error = '';

  bool get _new => widget.uid == 'new';

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _mail.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _fill(BuildContext context) async {
    final d = await _load(context);
    if (_filled) return d; // a refresh keeps what was changed here
    if (!_new) {
      final u = List<Map>.from(d['staff'] ?? const []).where((x) => x['uid'] == widget.uid).firstOrNull;
      if (u == null) throw 'This person is not on the staff list.';
      _u = u;
      _name.text = '${u['name'] ?? ''}';
      _email.text = '${u['email'] ?? ''}';
      _mail.text = '${u['mailName'] ?? ''}';
      _positions = [for (final a in List<Map>.from(u['assignments'] ?? const [])) '${a['roleId']}'];
      _on = _ids(u['on']);
      _active = u['active'] != false;
      _director = u['director'] == true;
    }
    _filled = true;
    return d;
  }

  Future<void> _save(Map d) async {
    setState(() => (_busy = true, _error = ''));
    final nav = Navigator.of(context);
    try {
      final before = {for (final a in List<Map>.from(_u?['assignments'] ?? const [])) '${a['roleId']}': _ids(a['divisions'])};
      final scope = {for (final r in List<Map>.from(d['roles'] ?? const [])) '${r['id']}': r['scope']};
      final r = await ApiScope.read(context).post('/api/admin/users', {
        'name': _name.text.trim(),
        'email': _email.text.trim(),
        'title': '${_u?['title'] ?? ''}',
        'active': _active,
        if (d['canSetDirector'] == true) 'director': _director,
        // A website that does not have company emails for staff yet sends no list of names.
        if (d['mailTaken'] is List && _mailFixed.isEmpty) 'mailName': _mail.text.trim().toLowerCase(),
        'assignments': [
          for (final id in _positions)
            {'roleId': id, 'divisions': scope[id] == 'division' ? before[id] ?? const ['*'] : const <String>[]},
        ],
        'switches': {for (final x in List<Map>.from(d['switches'] ?? const [])) '${x['id']}': _on.contains(x['id'])},
      });
      Sound.play('success');
      if (!mounted) return;
      final link = '${(r as Map)['resetLink'] ?? ''}';
      if (link.isEmpty) {
        toast(context, 'Saved.');
      } else {
        setState(() => _busy = false);
        await _share(link, emailed: r['emailed'] == true);
      }
      if (mounted) nav.pop();
    } catch (e) {
      Sound.play('error');
      if (mounted) setState(() => (_error = '$e', _busy = false));
    }
  }

  Future<void> _share(String link, {bool emailed = false}) => showZSheet<void>(
        context,
        title: emailed ? 'We emailed them' : 'Send them this link',
        body: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
              emailed
                  ? '${_name.text.trim()} has an email with a link to choose a password. If it does not arrive, send this one to them only.'
                  : 'They open it once to choose a password. Send it to ${_name.text.trim()} only, because anyone with the link can use it.',
              style: T.base.copyWith(color: C.of(ctx).muted)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: C.of(ctx).panel, borderRadius: BorderRadius.circular(12)),
            child: SelectableText(link, style: T.sm.copyWith(color: C.of(ctx).fg)),
          ),
        ]),
        footer: (ctx) => [
          ZButton('Copy link', size: 'sm', variant: BtnVariant.outline, onPressed: () {
            Clipboard.setData(ClipboardData(text: link));
            toast(ctx, 'Link copied.');
          }),
          ZButton('Done', size: 'sm', onPressed: () => Navigator.of(ctx).pop()),
        ],
      );

  /// An address they have already, which is not changed here (the directors').
  String get _mailFixed => '${_u?['mailFixed'] ?? ''}';

  bool get _owner => _u?['protected'] == true;
  bool get _locked => !_new && (_owner || _u?['canEdit'] != true);

  @override
  Widget build(BuildContext context) {
    void change([VoidCallback? fn]) => setState(() {
          _error = '';
          fn?.call();
        });
    return DataPage(
      path: '/admin/users/${widget.uid}',
      load: _fill,
      gap: 0,
      foot: (context, d, _) => _locked
          ? null
          : FootBar([
              ZButton('Save',
                  block: true,
                  loading: _busy,
                  onPressed: _busy || _positions.isEmpty || _name.text.trim().length < 2 || !_email.text.contains('@') ? null : () => _save(d)),
            ]),
      builder: (context, d, _) {
        final roles = List<Map>.from(d['roles'] ?? const []), assignable = _ids(d['assignable']);
        final onOf = {for (final r in roles) '${r['id']}': _ids(r['on'])};
        final header = PageHeader(
          title: _new ? 'Add a person' : (_name.text.isEmpty ? _email.text : _name.text),
          sub: _new ? null : '${_u?['positions'] ?? ''}',
        );
        if (_owner) {
          return [
            header,
            const Hint('This account looks after the system itself. It cannot see money, jobs or customers, and nobody can change it.'),
          ];
        }
        return [
          header,
          if (_locked) ...[
            Hint(
                _u?['uid'] == ApiScope.of(context).me?['uid']
                    ? 'You cannot change your own access. Someone else does it for you.'
                    : 'You cannot change this person.',
                icon: 'lock'),
            const SizedBox(height: 16),
          ],
          SoftFields(
            child: ZCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (_new) ...[
                  Field(label: 'Full name', child: ZInput(
                          controller: _name,
                          onChanged: (_) => change(() {
                                // The suggested address follows the name until someone types another.
                                if (!_mailTyped) _mail.text = suggestMailName(_name.text, _ids(d['mailTaken']));
                              }))),
                  const SizedBox(height: 16),
                  Field(
                      label: 'Email',
                      hint: 'They sign in with this',
                      child: ZInput(controller: _email, keyboard: TextInputType.emailAddress, onChanged: (_) => change())),
                  const SizedBox(height: 16),
                ],
                Field(
                  label: 'Position',
                  hint: 'Choosing a position sets everything below',
                  child: ZMultiSelect(
                    plain: true,
                    enabled: !_locked,
                    title: 'Position',
                    placeholder: 'Choose a position',
                    value: _positions,
                    options: [
                      for (final r in roles)
                        if (assignable.contains(r['id']) || _positions.contains(r['id'])) (value: '${r['id']}', label: '${r['name']}'),
                    ],
                    hints: {for (final r in roles) '${r['id']}': '${r['description'] ?? ''}'},
                    onChanged: (v) => change(() {
                      _positions = v;
                      _on = {for (final id in v) ...?onOf[id]}.toList();
                    }),
                  ),
                ),
              ]),
            ),
          ),
          if (d['mailTaken'] is List) ..._companyEmail(d, change),
          const Head('Can do'),
          Items(children: [
            for (final x in List<Map>.from(d['switches'] ?? const [])) _switch(x, change),
          ]),
          const SizedBox(height: 12),
          const Hint('Whatever is on: nobody deletes a finished money record, and only the CEO and the CFO can send a transfer or refund alone.'),
          if (!_new) ...[
            const Head('Sign-in'),
            Items(children: [
              Item(
                  title: 'Can sign in',
                  sub: _email.text,
                  trail: ZSwitch(value: _active, onChanged: _locked ? null : (v) => change(() => _active = v))),
              if (d['canSetDirector'] == true)
                Item(
                    title: 'Company director',
                    sub: 'Approves price cuts and large spending',
                    trail: ZSwitch(value: _director, onChanged: _locked ? null : (v) => change(() => _director = v))),
            ]),
          ],
          if (_error.isNotEmpty) ...[const SizedBox(height: 12), ErrorBox(_error)],
        ];
      },
    );
  }

  /// Their own address at the company, read on the Email page.
  List<Widget> _companyEmail(Map d, void Function([VoidCallback?]) change) {
    if (_mailFixed.isNotEmpty) {
      return [
        const Head('Company email'),
        Items(children: [Item(title: _mailFixed, sub: 'Only this person reads it')]),
      ];
    }
    final name = _mail.text.trim().toLowerCase(), suggested = suggestMailName(_name.text, _ids(d['mailTaken']));
    if (_locked && name.isEmpty) return const [];
    return [
      const Head('Company email'),
      SoftFields(
        child: ZCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Field(
              label: 'Name before $_mailDomain',
              hint: name.isEmpty
                  ? 'Leave it empty if they do not need one.'
                  : '$name$_mailDomain. Only this person reads it. If they leave, it goes to the CEO.',
              child: ZInput(
                  controller: _mail,
                  enabled: !_locked,
                  keyboard: TextInputType.emailAddress,
                  onChanged: (_) => change(() => _mailTyped = true)),
            ),
            if (name.isEmpty && !_locked && suggested.isNotEmpty) ...[
              const SizedBox(height: 12),
              ZButton('Use $suggested$_mailDomain',
                  size: 'sm', variant: BtnVariant.soft, onPressed: () => change(() => _mail.text = suggested)),
            ],
          ]),
        ),
      ),
    ];
  }

  Widget _switch(Map x, void Function([VoidCallback?]) change) {
    final id = '${x['id']}', on = _on.contains(id);
    final can = !_locked && _positions.isNotEmpty && (on ? x['mayOff'] : x['mayOn']) == true;
    return MergeSemantics(
      child: Item(
        compact: true,
        title: '${x['label']}',
        trail: ZSwitch(
          value: on,
          onChanged: !can
              ? null
              : (v) {
                  Sound.play('tap');
                  change(() => _on = v ? [..._on, id] : _on.where((i) => i != id).toList());
                },
        ),
      ),
    );
  }
}
