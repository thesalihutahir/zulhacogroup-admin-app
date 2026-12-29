import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/live.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/motion.dart';
import 'mail_parts.dart';
import 'page.dart';
import 'router.dart';

const mailTitles = {'mine': 'My Inbox', 'company': 'Company Inbox', 'all': 'All email'};
const _icons = {'drafts': 'draft', 'later': 'later', 'starred': 'star', 'snoozed': 'snooze', 'open': 'hand', 'helping': 'person', 'spam': 'spam', 'bin': 'trash', 'sent': 'send', 'done': 'done'};
const _empty = {
  'inbox': ('No email waiting', 'New email shows here as it arrives.'),
  'open': ('Everything is being answered', 'Emails nobody has taken yet show here.'),
  'helping': ('Nothing for you to answer', 'Emails you take, or are given, show here.'),
  'starred': ('No stars yet', 'Star an email to find it here again.'),
  'snoozed': ('Nothing hidden', 'Emails you hide until later wait here.'),
  'drafts': ('No drafts', 'Emails you have not finished are kept here.'),
  'later': ('Nothing waiting to go', 'Emails you send later wait here.'),
  'sent': ('Nothing sent yet', 'Emails sent from here are kept in this list.'),
  'done': ('Nothing here yet', 'Emails you have finished with move here.'),
  'spam': ('No spam', 'Emails stay here for 30 days, then they are deleted.'),
  'bin': ('The bin is empty', 'Emails stay in the bin for 30 days, then they are deleted.'),
};
const _did = {
  'done': 'moved to Done',
  'bin': 'moved to the bin',
  'unread': 'marked as not read',
  'read': 'marked as read',
  'star': 'starred',
  'inbox': 'moved to the inbox',
  'spam': 'moved to spam',
  'snooze': 'hidden until then',
};
int _n(Object? v) => (v as num?)?.toInt() ?? 0;

/// /admin/mail (MailHome.jsx): My Inbox, and Company Inbox for those who may use a shared address.
/// Data: GET /api/app/mail?home=1.
class MailPage extends StatefulWidget {
  const MailPage({super.key});
  @override
  State<MailPage> createState() => _MailPageState();
}

class _MailPageState extends State<MailPage> {
  final _page = GlobalKey<DataPageState>();
  Future<void> _open(String href) async {
    await openHref(context, href);
    if (mounted) unawaited(_page.currentState?.reload());
  }

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/mail',
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/mail', {'home': '1'}) as Map),
        builder: (context, d, reload) {
          final mine = d['mine'] as Map?, company = d['company'] as Map?, claims = List<Map>.from(d['claims'] ?? const []);
          final any = mine != null || company != null;
          return [
            PageHeader(title: 'Email', actions: [
              if (any) ...[
                RoundButton('find', label: 'Search all email', filled: true, onTap: () => _open('/admin/mail/all')),
                RoundButton('edit', label: 'New email', primary: true, onTap: () => _open('/admin/mail/new')),
              ],
            ]),
            if (claims.isNotEmpty) _ConnectOwn(claims, done: (_) => reload()),
            if (!any && claims.isEmpty)
              const EmptyState(icon: 'mail', title: 'No address yet', body: 'You have no company email yet. The CEO can add one on your page under Settings, Staff.'),
            if (any && d['noOwn'] == true)
              Text('You have no address of your own yet. The CEO can add one on your page under Settings, Staff.', style: T.sm.copyWith(color: C.of(context).muted)),
            if (mine != null) _MineCard(mine, onTap: () => _open('/admin/mail/mine')),
            if (company != null) _CompanyCard(company, onTap: () => _open('/admin/mail/company')),
          ];
        },
      );
}

class _InboxCard extends StatelessWidget {
  const _InboxCard({required this.icon, required this.title, required this.sub, required this.n, required this.say, required this.rows, required this.onTap, this.dark = false});
  final String icon, title, sub, say;
  final int n;
  final bool dark; // the charcoal card
  final List<Widget> rows;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context), fg = dark ? Colors.white : c.fg, soft = dark ? Colors.white.withValues(alpha: .7) : c.muted;
    final line = dark ? Colors.white.withValues(alpha: .12) : c.line.withValues(alpha: .7);
    return ZCard(
      radius: 28,
      color: dark ? (c.dark ? const Color(0xFF262626) : const Color(0xFF1C1C1C)) : null,
      padding: const EdgeInsets.all(22),
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: dark ? Colors.white.withValues(alpha: .1) : c.tint, borderRadius: BorderRadius.circular(16)),
            child: ZIcon(icon, size: 28, color: dark ? const Color(0xFF7BA6C2) : c.link),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: T.x3.copyWith(height: 1.15, fontWeight: FontWeight.w700, letterSpacing: -.7, color: fg)),
              const SizedBox(height: 2),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.sm.copyWith(fontSize: 13, color: soft)),
            ]),
          ),
        ]),
        const SizedBox(height: 22),
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text(n > 98 ? '99+' : '$n', style: T.figure.copyWith(fontSize: 44, height: 1, color: fg)),
          const SizedBox(width: 10),
          Expanded(child: Text(say, style: T.base.copyWith(fontSize: 15, color: soft))),
        ]),
        const SizedBox(height: 18),
        for (final (i, r) in rows.indexed)
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: line))),
            padding: EdgeInsets.only(top: 11, bottom: i == rows.length - 1 ? 0 : 11),
            child: r,
          ),
      ]),
    );
  }
}

class _MineCard extends StatelessWidget {
  const _MineCard(this.d, {required this.onTap});
  final Map d;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final soft = T.sm.copyWith(fontSize: 13, color: Colors.white.withValues(alpha: .7)), items = List<Map>.from(d['items'] ?? const []);
    return _InboxCard(icon: 'person', title: 'My Inbox', sub: '${d['address']}', n: _n(d['unread']), say: 'not read', dark: true, onTap: onTap, rows: [
      for (final m in items)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${m['who']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white)),
              Text('${m['subject']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: soft),
            ]),
          ),
          const SizedBox(width: 12),
          Text(shortWhen(_n(m['at'])), style: soft),
        ]),
      if (items.isEmpty) Text('New email shows here.', style: soft),
    ]);
  }
}

class _CompanyCard extends StatelessWidget {
  const _CompanyCard(this.d, {required this.onTap});
  final Map d;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context), boxes = List<Map>.from(d['boxes'] ?? const []), rest = boxes.length - 4, open = _n(d['open']);
    final soft = T.sm.copyWith(fontSize: 13, color: c.muted);
    return _InboxCard(
      icon: 'buildings',
      title: 'Company Inbox',
      sub: boxes.length == 1 ? '${boxes.first['address']}' : '${boxes.length} addresses you can open',
      n: _n(d['unread']),
      say: 'not read${open > 0 ? ', $open with nobody answering yet' : ''}',
      onTap: onTap,
      rows: [
        for (final b in boxes.take(rest == 1 ? 5 : 4))
          Row(children: [
            Expanded(
              child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '${b['label']}', style: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: c.fg)),
                    TextSpan(text: '  ${b['about'] ?? ''}', style: soft),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ),
            const SizedBox(width: 10),
            _n(b['unread']) > 0 ? _Num(_n(b['unread'])) : Text('All read', style: soft),
          ]),
        if (rest > 1) Text('and $rest more', style: soft.copyWith(fontWeight: FontWeight.w500, color: c.link)),
      ],
    );
  }
}

class _Num extends StatelessWidget {
  const _Num(this.n);
  final int n;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.link, borderRadius: BorderRadius.circular(99)),
      child: Text(n > 98 ? '99+' : '$n', textAlign: TextAlign.center, style: T.xs.copyWith(fontSize: 12, height: 1.1, fontWeight: FontWeight.w600, color: c.card)),
    );
  }
}

/// /admin/mail/mine, /company and /all (MailApp.jsx): one inbox with its folders. Tapping a picture, or holding a row,
/// chooses several. Data: GET /api/app/mail?scope=…
class MailListPage extends StatefulWidget {
  const MailListPage({super.key, required this.scope, this.box = 'all', this.view = 'inbox', this.q = ''});
  final String scope, box, view, q;
  @override
  State<MailListPage> createState() => _MailListPageState();
}

class _MailListPageState extends State<MailListPage> {
  final _page = GlobalKey<DataPageState>();
  late String _box = widget.box, _view = widget.view, _q = widget.q, _filter = '';
  late final _words = TextEditingController(text: widget.q);
  late bool _finding = widget.scope == 'all' || widget.q.isNotEmpty;
  Set<String>? _picked; // null: not choosing
  var _older = <Map>[]; // older pages, loaded while scrolling
  int? _next;
  bool _more = false, _loading = false, _busy = false;

  String get _asked => '$_box|$_view|$_q|$_filter';
  String _key(Map m) => '${m['box']}/${m['id']}';

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  Map<String, String> _query([int? before]) => {
        'scope': widget.scope,
        'box': _box,
        'view': _view,
        if (_q.isNotEmpty) 'q': _q,
        if (_filter.isNotEmpty) 'filter': _filter,
        if (before != null) 'before': '$before',
      };

  Future<Map<String, dynamic>> _load(BuildContext ctx) async {
    final api = ApiScope.read(ctx);
    while (true) {
      final asked = _asked;
      final r = Map<String, dynamic>.from(await api.get('/api/app/mail', _query()) as Map);
      // Another list was chosen while this one loaded.
      if (asked != _asked && mounted) continue;
      if (_older.isEmpty) _next = (r['next'] as num?)?.toInt();
      return {...r, 'asked': asked};
    }
  }

  void _go({String? box, String? view, String? q, String? filter}) {
    setState(() {
      _box = box ?? _box;
      _view = view ?? _view;
      _q = q ?? _q;
      _filter = filter ?? _filter;
      _older = [];
      _next = null;
      _picked = null;
    });
    if (_words.text != _q) _words.text = _q;
    _page.currentState?.reload();
  }

  Future<void> _seenEnd() async {
    final before = _next, asked = _asked;
    if (before == null || _loading) return;
    _loading = true;
    try {
      final r = await ApiScope.read(context).get('/api/app/mail', _query(before)) as Map;
      if (mounted && asked == _asked) {
        setState(() {
          _older = [..._older, ...List<Map>.from(r['items'] ?? const [])];
          _next = (r['next'] as num?)?.toInt();
          _more = !_more; // a new end of the list, to be seen again
        });
      }
    } catch (_) {/* tried again when the end is seen again */}
    _loading = false;
  }

  Future<void> _open(String href) async {
    await openHref(context, href);
    if (!mounted) return;
    setState(() => _older = []); // what was done to one of them shows at once
    unawaited(_page.currentState?.reload());
  }

  void _pick(Map m) => setState(() {
        final s = {...?_picked};
        if (!s.remove(_key(m))) s.add(_key(m));
        _picked = s.isEmpty && _picked == null ? null : s;
      });

  Future<void> _several(List<Map> items, String action, {int? until}) async {
    final chosen = [for (final m in items) if (_picked!.contains(_key(m))) m];
    if (chosen.isEmpty || _busy) return;
    setState(() => _busy = true);
    final api = ApiScope.read(context);
    int? moved;
    await act(context, () async {
      final r = await api.post('/api/admin/mail', {
        'action': action,
        'until': ?until,
        'items': [for (final m in chosen) {'box': m['box'], 'id': m['id']}],
      });
      moved = _n(r['moved']);
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (moved == null) return;
    toast(context, '$moved ${moved == 1 ? 'email' : 'emails'} ${_did[action]}.');
    setState(() {
      _picked = null;
      _older = [];
    });
    liveChanges.add((what: const {'inbox'}, mine: true)); // the number in the menu
    await _page.currentState?.reload();
  }

  Widget _choosing(List<Map> items) {
    final c = C.of(context), n = _picked!.length, on = n > 0 && !_busy;
    Widget b(String icon, String label, VoidCallback f) => Padding(padding: const EdgeInsets.only(left: 8), child: RoundButton(icon, label: label, filled: true, onTap: on ? f : null));
    return Row(children: [
      RoundButton('cross', label: 'Stop choosing', filled: true, onTap: () => setState(() => _picked = null)),
      const SizedBox(width: 10),
      Expanded(child: Semantics(label: '$n chosen', excludeSemantics: true, child: Text('$n chosen', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.section.copyWith(color: c.fg)))),
      b('done', 'Done', () => _several(items, 'done')),
      b('trash', 'Delete', () => _several(items, 'bin')),
      Padding(
        padding: const EdgeInsets.only(left: 8),
        child: RoundButton('dots', label: 'More', filled: true, onTap: () => showMenuSheet(context, title: '$n chosen', items: [
              (label: 'Choose all in this list', icon: 'check', danger: false, onTap: () => setState(() => _picked = {for (final m in items) _key(m)})),
              if (on) ...[
                (label: 'Hide until later', icon: 'snooze', danger: false, onTap: () async {
                  final at = await pickLater(context, title: 'Hide until', confirm: 'Hide them');
                  if (at != null && mounted) await _several(items, 'snooze', until: at);
                }),
                (label: 'Mark as not read', icon: 'mail', danger: false, onTap: () => _several(items, 'unread')),
                (label: 'Mark as read', icon: 'opened', danger: false, onTap: () => _several(items, 'read')),
                (label: 'Star', icon: 'star', danger: false, onTap: () => _several(items, 'star')),
                (label: 'Move to inbox', icon: 'tray', danger: false, onTap: () => _several(items, 'inbox')),
                (label: 'This is spam', icon: 'spam', danger: false, onTap: () => _several(items, 'spam')),
              ],
            ])),
      ),
    ]);
  }

  void _show() => showMenuSheet(context, title: 'Show', items: [
        for (final (id, label, icon) in const [('', 'All', 'mail'), ('unread', 'Not read', 'opened'), ('files', 'With files', 'paperclip')])
          (label: label, icon: id == _filter ? 'tick' : icon, danger: false, onTap: () => _go(filter: id)),
        null,
        (label: 'Choose several', icon: 'done', danger: false, onTap: () => setState(() => _picked = {})),
      ]);

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: _picked == null,
        onPopInvokedWithResult: (gone, _) => gone ? null : setState(() => _picked = null),
        child: Stack(children: [
          Positioned.fill(child: _list()),
          if (_picked == null)
            Positioned(
              right: 20,
              bottom: 0,
              child: SafeArea(
                minimum: const EdgeInsets.only(bottom: 24),
                child: DecoratedBox(
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), boxShadow: C.of(context).shadowMd),
                  child: ZButton('New email',
                      icon: 'edit', size: 'lg', onPressed: () => _open('/admin/mail/new?${Uri(queryParameters: {'scope': widget.scope, if (_box != 'all') 'box': _box}).query}')),
                ),
              ),
            ),
        ]),
      );

  Widget _list() => DataPage(
        key: _page,
        path: '/admin/mail/${widget.scope}',
        load: _load,
        builder: (context, d, reload) {
          final boxes = List<Map>.from(d['boxes'] ?? const []), counts = d['counts'] as Map? ?? const {};
          final first = List<Map>.from(d['items'] ?? const []), have = {for (final m in first) _key(m)};
          final items = [...first, for (final m in _older) if (!have.contains(_key(m))) m];
          final written = _view == 'drafts' || _view == 'later', all = widget.scope == 'all';
          final say = _q.isNotEmpty
              ? ('Nothing found', 'Try another name or word.')
              : _filter.isNotEmpty
                  ? ('Nothing here', 'No email in this list fits.')
                  : _empty[_view] ?? _empty['inbox']!;
          return [
            if (_picked != null)
              _choosing(items)
            else
              PageHeader(
                title: mailTitles[widget.scope]!,
                sub: widget.scope == 'mine' ? '${boxes.firstOrNull?['address'] ?? ''}' : widget.scope == 'company' ? 'The addresses you can open' : 'Both inboxes',
                actions: [
                  RoundButton('find', label: 'Search', filled: true, onTap: () => setState(() => _finding = !_finding)),
                  RoundButton('filter', label: 'Show', filled: true, onTap: _show),
                ],
              ),
            if (_finding && _picked == null)
              ZSearchField(
                pill: true,
                autofocus: _q.isEmpty,
                controller: _words,
                hint: 'Search ${all ? 'all email' : mailTitles[widget.scope]}',
                onChanged: (v) => v.isEmpty && _q.isNotEmpty ? _go(q: '') : null,
                onSubmitted: (v) => _go(q: v.trim(), view: 'inbox'),
              ),
            if (widget.scope != 'mine' && boxes.length > 1)
              Segmented(
                items: [('all', 'All'), for (final b in boxes) ('${b['id']}', b['own'] == true ? 'My Inbox' : '${b['label']}')],
                current: _box,
                badges: {'all': _n(counts['inbox']), for (final b in boxes) '${b['id']}': _n(b['unread'])},
                onChanged: (b) => _go(box: b),
              ),
            if (!all)
              Segmented(
                items: [for (final v in List<Map>.from(d['views'] ?? const [])) ('${v['id']}', '${v['label']}')],
                current: _q.isEmpty ? _view : '',
                badges: {for (final v in counts.entries) '${v.key}': _n(v.value)},
                onChanged: (v) => _go(view: v, q: '', filter: ''),
              ),
            if (d['asked'] != _asked)
              const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
            else if (items.isEmpty)
              EmptyState(icon: _icons[_view] ?? 'mail', title: say.$1, body: say.$2)
            else
              ZCard(padding: const EdgeInsets.all(6), child: _rows(items, written, widget.scope != 'mine' && (_box == 'all' || all))),
            if (d['asked'] == _asked && _next != null && _q.isEmpty) _End(key: ValueKey('$_asked $_more'), onSeen: _seenEnd),
            const SizedBox(height: 64), // clear of the button
          ];
        },
      );

  Widget _rows(List<Map> items, bool written, bool boxed) {
    var day = '';
    final out = <Widget>[];
    for (final m in items) {
      final at = _n(m['at']), label = written || _q.isNotEmpty || _view == 'snoozed' ? '' : dayLabel(at);
      if (label.isNotEmpty && label != day) {
        day = label;
        out.add(Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
          child: Text(label, style: T.sm.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: C.of(context).muted)),
        ));
      }
      out.add(_Row(
        m,
        key: ValueKey(_key(m)),
        when: written || _view == 'snoozed' ? '${m['when']}' : shortWhen(at),
        boxed: boxed,
        picked: _picked?.contains(_key(m)) ?? false,
        onPick: m['draft'] == true ? null : () => _pick(m),
        onTap: () => _picked != null && m['draft'] != true ? _pick(m) : _open('${m['href']}'),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out);
  }
}

/// The end of the list. It is only made when it comes near the screen: time for the older emails.
class _End extends StatefulWidget {
  const _End({super.key, required this.onSeen});
  final VoidCallback onSeen;
  @override
  State<_End> createState() => _EndState();
}

class _EndState extends State<_End> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? widget.onSeen() : null);
  }

  @override
  Widget build(BuildContext context) => const SizedBox(height: 52, child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))));
}

class _Row extends StatelessWidget {
  const _Row(this.m, {super.key, required this.when, required this.boxed, required this.picked, required this.onPick, required this.onTap});
  final Map m;
  final String when;
  final bool boxed, picked;
  final VoidCallback? onPick;
  final VoidCallback onTap;
  static String _first(Object? name) => '$name'.split(' ').first;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context), fresh = m['unread'] == true, small = T.sm.copyWith(fontSize: 13, height: 1.375, color: c.muted);
    final helper = m['helper'] as Map?, answered = '${m['answered'] ?? ''}', open = m['open'] == true, name = '${m['who']}'.replaceFirst(RegExp('^To '), '');
    Widget line(String s, TextStyle st) => Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: st);
    Widget said(Widget mark, String s, Color col) =>
        Row(mainAxisSize: MainAxisSize.min, children: [mark, const SizedBox(width: 6), Flexible(child: line(s, small.copyWith(fontSize: 12.5, fontWeight: FontWeight.w500, color: col)))]);
    final good = toneColorsOf(context, 'success').$2, wait = toneColorsOf(context, 'warning').$2;
    return AnimatedContainer(
      duration: Motion.of(context, 160),
      decoration: BoxDecoration(color: picked ? toneColorsOf(context, 'info').$1 : c.card.withValues(alpha: 0), borderRadius: BorderRadius.circular(16)),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          onLongPress: onPick,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(
                button: onPick != null,
                selected: picked,
                label: onPick == null ? null : 'Choose the email from $name',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onPick,
                  child: picked
                      ? Pop(
                          key: const ValueKey('picked'),
                          child: Container(
                            width: 42,
                            height: 42,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: c.link),
                            child: ZIcon('tick', size: 18, color: c.card),
                          ))
                      : Avatar(name: name, size: 42),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: line('${m['who']}', T.base.copyWith(fontSize: 15, height: 1.3, fontWeight: fresh ? FontWeight.w700 : FontWeight.w500, color: c.fg))),
                    const SizedBox(width: 8),
                    Flexible(flex: 0, child: line(when, small)),
                  ]),
                  Row(children: [
                    Expanded(child: line('${m['subject']}', T.sm.copyWith(fontSize: 14, height: 1.35, fontWeight: fresh ? FontWeight.w600 : FontWeight.w400, color: c.fg))),
                    if (m['files'] == true) ...[const SizedBox(width: 6), Semantics(label: 'Has files', child: ZIcon('paperclip', size: 15, color: c.muted))],
                    if (m['star'] == true) ...[const SizedBox(width: 6), Semantics(label: 'Starred', child: ZIcon('star', size: 15, color: c.warningSolid))],
                    if (fresh) ...[
                      const SizedBox(width: 6),
                      Semantics(label: 'Not read', child: Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: c.link))),
                    ],
                  ]),
                  line('${m['replied'] == true ? '${answered.isEmpty ? 'You' : _first(answered)}: ' : ''}${m['preview']}',
                      m['problem'] == true ? small.copyWith(color: toneColorsOf(context, 'danger').$2) : small),
                  if (boxed || open || helper != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        if (boxed)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                            decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(99)),
                            child: Text('${m['boxLabel']}', style: small.copyWith(fontSize: 12.5, fontWeight: FontWeight.w500, color: c.fg)),
                          ),
                        if (answered.isNotEmpty)
                          said(ZIcon('tick', size: 13, color: good), 'Answered by ${_first(answered)}', good)
                        else if (helper != null)
                          said(ZIcon('person', size: 15, color: c.link), helper['me'] == true ? 'You are on it' : '${_first(helper['name'])} is on it', c.link)
                        else if (open)
                          said(Container(width: 7, height: 7, decoration: BoxDecoration(shape: BoxShape.circle, color: wait)), 'Unanswered', wait),
                      ]),
                    ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// For a director whose own company address is not on this page yet (ConnectOwn.jsx): a code sent to the private email the
/// address is listed with shows it is theirs.
class _ConnectOwn extends StatefulWidget {
  const _ConnectOwn(this.claims, {required this.done});
  final List<Map> claims;
  final ValueChanged<String> done;
  @override
  State<_ConnectOwn> createState() => _ConnectOwnState();
}

class _ConnectOwnState extends State<_ConnectOwn> {
  String? _busy;
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _start(Map b) async {
    final api = ApiScope.read(context), done = widget.done;
    setState(() => _busy = '${b['id']}');
    final sent = await act(context, () => api.post('/api/admin/mail', {'action': 'claim', 'box': b['id']}));
    if (!mounted) return;
    setState(() => _busy = null);
    if (!sent) return;
    _code.clear();
    final ok = await actionDrawer(context,
        title: 'Type the code',
        sheet: true,
        submit: 'Connect',
        ready: () => _code.text.trim().length >= 6,
        run: (ctx) => act(ctx, () => api.post('/api/admin/mail', {'action': 'claimed', 'code': _code.text}), done: 'Your own inbox is ready.'),
        body: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('We sent a code to the private email listed for ${b['address']}. Look in Spam too.', style: T.base),
              const SizedBox(height: 14),
              Field(label: 'Code', child: ZInput(controller: _code, keyboard: TextInputType.number, autofocus: true, autofill: const [AutofillHints.oneTimeCode], onChanged: (_) => set(() {}))),
            ]));
    if (ok) done('${b['id']}');
  }

  @override
  Widget build(BuildContext context) => ZCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Connect your own inbox', style: T.base.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text('Choose your address. We send a code to the private email it is listed with, to be sure it is you.', style: T.sm.copyWith(color: C.of(context).muted)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final b in widget.claims)
              ZButton('${'${b['address']}'.split('@').first}@',
                  size: 'sm', variant: BtnVariant.soft, loading: _busy == b['id'], onPressed: _busy != null ? null : () => _start(b)),
          ]),
        ]),
      );
}

