import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/live.dart';
import '../core/push.dart';
import '../core/sound.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/kit.dart';
import '../ui/motion.dart';
import 'lock_screen.dart';
import 'router.dart';
import 'search.dart';

/// How far the page moves aside for the menu, and how small it gets (the approved design, 27 Dec 2026).
const _slide = 272.0, _scale = .86, _curve = Cubic(.2, .8, .2, 1);

/// Which section of the menu a page belongs to (lib/nav.js sectionOf): its own menu entry, or the closest one.
String sectionOf(List<Map> menu, String path) {
  if (path == '/admin') return 'home';
  Map? best;
  for (final i in menu) {
    final h = '${i['href']}';
    if (h != '/admin' && (path == h || path.startsWith('$h/')) && h.length > '${best?['href'] ?? ''}'.length) best = i;
  }
  if (best != null) return '${best['section']}';
  bool on(String h) => path == h || path.startsWith('$h/');
  if (on('/admin/jobs') || on('/admin/orders') || on('/admin/requests') || on('/admin/scan') || path.startsWith('/v/')) return 'jobs';
  if (on('/admin/money') || on('/admin/donations') || on('/admin/aid') || on('/admin/finance')) return 'money';
  if (on('/admin/customers')) return 'customers';
  if (on('/admin/mail')) return 'mail';
  if (on('/admin/pricing')) return 'prices';
  if (on('/admin/me') || on('/admin/security') || on('/admin/pay')) return 'me';
  return 'settings';
}

/// The app frame: pages open inside it. The menu is a charcoal panel behind the page with the six sections; the page
/// slides aside for it. It opens and closes with the menu button or a swipe to the right and left.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with SingleTickerProviderStateMixin {
  late final _side = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  String _path = '/admin';
  int _unread = 0;
  Map _counts = const {};
  Timer? _poll, _soon;
  LiveLine? _live;
  late final _observer = _PathObserver((p) {
    if (mounted && p != _path) setState(() => _path = p);
  });

  void _to(bool open) {
    final was = _side.value;
    if (open ? was < .5 : was > .5) Sound.play(open ? 'open' : 'close');
    if (open) {
      FocusManager.instance.primaryFocus?.unfocus();
      _count();
    }
    _side.animateTo(open ? 1 : 0, curve: _curve);
  }

  void _drag(DragUpdateDetails d) => _side.value += d.primaryDelta! / _slide;
  void _drop(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    final open = v.abs() > 300 ? v > 0 : _side.value > .5;
    if (open) _count();
    _side.animateTo(open ? 1 : 0, curve: _curve);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _count();
      _live = LiveLine(ApiScope.read(context), const {'side': 'staff'}, onEvent: _changed, onCheck: () => _tell({'inbox', 'all'}, true));
      final h = PhonePush.takePending(); // the app was opened by tapping a notification
      if (h != null) {
        shellNav.currentState?.push(routeFor(h));
      } else {
        offerLock(context);
      }
    });
    _poll = Timer.periodic(const Duration(minutes: 1), (_) => _count());
    PhonePush.received.addListener(_received);
  }

  @override
  void dispose() {
    PhonePush.received.removeListener(_received);
    _live?.close();
    _soon?.cancel();
    _poll?.cancel();
    _side.dispose();
    super.dispose();
  }

  /// The website says something changed: open pages load again (DataPage), and the bell and menu numbers follow.
  void _changed(Map e) {
    if (e['t'] != 'change') return;
    final what = {for (final w in e['what'] as List? ?? const []) '$w'}, uids = e['uids'] as List? ?? const [];
    _tell(what, uids.isEmpty || uids.contains(_live?.uid));
  }

  void _tell(Set<String> what, bool mine) {
    if (!mounted) return;
    liveChanges.add((what: what, mine: mine));
    if (_soon?.isActive != true) _soon = Timer(Duration(milliseconds: mine && what.contains('inbox') ? 300 : 4000), _count);
  }

  void _received() {
    Sound.play('notify');
    _count();
  }

  Future<void> _count() async {
    try {
      final r = await ApiScope.read(context).get('/api/admin/inbox', {'count': '1'});
      if (mounted) setState(() => (_unread = (r['unread'] as num?)?.toInt() ?? 0, _counts = r['counts'] as Map? ?? const {}));
    } catch (_) {/* the bell and the menu simply show no number */}
  }

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    final menu = List<Map>.from(api.me?['menu'] ?? const []);
    final page = Scaffold(
      backgroundColor: C.of(context).canvas,
      body: ShellBar(
          unread: _unread,
          onMenu: () => _to(true),
          onSearch: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SearchScreen())),
          onScan: () => openHref(context, '/admin/scan'),
          onBell: () async {
            await openHref(context, '/admin/notifications');
            _count();
          },
          child: NavigatorPopHandler(
            onPopWithResult: (_) => _side.value > 0 ? _to(false) : shellNav.currentState?.maybePop(),
            child: Navigator(
              key: shellNav,
              observers: [_observer],
              onGenerateInitialRoutes: (_, _) => [routeFor('/admin')],
            ),
          ),
      ),
    );
    final dark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onHorizontalDragUpdate: _drag,
      onHorizontalDragEnd: _drop,
      child: AnimatedBuilder(
        animation: _side,
        child: page,
        builder: (context, page) {
          final t = _side.value;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: dark || t > .5 ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
            child: Stack(children: [
              Positioned.fill(
                child: ExcludeSemantics(
                  excluding: t == 0,
                  child: SideMenu(
                    api: api,
                    out: _side,
                    current: sectionOf(menu, _path),
                    counts: _counts,
                    onPick: (href) {
                      _to(false);
                      openHref(context, href, tab: true);
                    },
                    onSignOut: () => askSignOut(context),
                  ),
                ),
              ),
              Transform(
                alignment: Alignment.centerLeft,
                transform: Matrix4.identity()
                  ..translateByDouble(_slide * t, 0, 0, 1)
                  ..scaleByDouble(1 - (1 - _scale) * t, 1 - (1 - _scale) * t, 1, 1),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: t > 0 ? () => _to(false) : null,
                  child: AbsorbPointer(
                    absorbing: t > 0,
                    child: ClipRRect(borderRadius: BorderRadius.circular(30 * t), child: page),
                  ),
                ),
              ),
            ]),
          );
        },
      ),
    );
  }
}

/// The menu: who is signed in, the six sections this person may open (with what is waiting), and Sign out.
class SideMenu extends StatelessWidget {
  const SideMenu({super.key, this.out = kAlwaysCompleteAnimation, required this.api, required this.current, required this.counts, required this.onPick, required this.onSignOut});
  final Animation<double> out; // how far the page has moved aside
  final Api api;
  final String current;
  final Map counts;
  final ValueChanged<String> onPick;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final c = C.of(context), me = api.me ?? const {};
    final name = '${me['name'] ?? ''}'.trim(), first = name.split(RegExp(r'\s+')).first;
    const ink = Colors.white;
    Widget row({required String key, required String icon, required String label, required bool on, int count = 0, required VoidCallback onTap}) {
      final fg = on ? c.menu : ink.withValues(alpha: .78);
      return Padding(
        padding: const EdgeInsets.only(bottom: 0),
        child: Semantics(
          selected: on,
          button: true,
          child: Press(
            child: AnimatedContainer(
            duration: Motion.of(context, 200),
            decoration: BoxDecoration(color: on ? ink : ink.withValues(alpha: 0), borderRadius: BorderRadius.circular(16)),
            child: Material(
            type: MaterialType.transparency,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              key: ValueKey(key),
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: SizedBox(
                width: 222,
                height: 52,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(children: [
                    ZIcon(icon, size: 22, color: fg),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(label,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: T.lg.copyWith(fontWeight: on ? FontWeight.w600 : FontWeight.w500, color: fg)),
                    ),
                    if (count > 0)
                      Semantics(
                        label: '$count waiting',
                        excludeSemantics: true,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 22),
                          height: 22,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: c.menuAccent, borderRadius: BorderRadius.circular(11)),
                          child: Text(count > 99 ? '99+' : '$count',
                              style: T.xs.copyWith(fontSize: 12, height: 1, fontWeight: FontWeight.w600, color: c.menu)),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
            ),
            ),
          ),
        ),
      );
    }

    return Material(
      color: c.menu,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _Follow(out, 0, Row(children: [
              ClipRRect(borderRadius: BorderRadius.circular(14), child: _Square(name: name, src: me['photo']?.toString())),
              const SizedBox(width: 12),
              // As wide as the part of the menu the page leaves free, so long positions wrap instead of going under it.
              SizedBox(
                width: _slide - 20 - 44 - 12 - 16,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Hello, ${first.isEmpty ? 'there' : first}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.xl.copyWith(height: 1.2, fontWeight: FontWeight.w600, letterSpacing: -.36, color: ink)),
                  const SizedBox(height: 2),
                  Text('${me['roles'] ?? ''}', style: T.sm.copyWith(fontSize: 13, height: 1.35, color: ink.withValues(alpha: .7))),
                ]),
              ),
            ])),
            const SizedBox(height: 34),
            Expanded(
              child: ListView(padding: EdgeInsets.zero, children: [
                for (final (i, s) in List<Map>.from(me['sections'] ?? const []).indexed)
                  _Follow(out, i + 1, Align(
                    alignment: Alignment.centerLeft,
                    child: row(
                      key: 'side:${s['id']}',
                      icon: '${s['icon']}',
                      label: '${s['label']}',
                      on: s['id'] == current,
                      count: (counts[s['id']] as num?)?.toInt() ?? 0,
                      onTap: () => onPick('${s['href']}'),
                    ),
                  )),
              ]),
            ),
            _Follow(out, 8, row(key: 'side:out', icon: 'logout', label: 'Sign out', on: false, onTap: onSignOut)),
          ]),
        ),
      ),
    );
  }
}

/// A row of the menu, sliding in after the page moves aside: the first rows arrive first. It follows the finger too.
class _Follow extends AnimatedWidget {
  const _Follow(Animation<double> out, this.i, this.child) : super(listenable: out);
  final int i;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (Motion.calm(context)) return child;
    final v = (listenable as Animation<double>).value, t = ((v - i * .05) / (1 - 8 * .05)).clamp(0.0, 1.0);
    return Opacity(opacity: t, child: Transform.translate(offset: Offset(-34 * (1 - t), 0), child: child));
  }
}

class _Square extends StatelessWidget {
  const _Square({required this.name, this.src});
  final String name;
  final String? src;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final ini = name.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).take(2).map((s) => s[0].toUpperCase()).join();
    final initials = Container(
      width: 44,
      height: 44,
      color: c.menuAccent,
      alignment: Alignment.center,
      child: Text(ini.isEmpty ? '?' : ini, style: T.lg.copyWith(fontWeight: FontWeight.w600, color: c.menu)),
    );
    return PersonPhoto(src, size: 44, fallback: initials);
  }
}

/// Knows which page is on top. It keeps the open pages in order itself: when a section replaces the pages above Home,
/// Flutter reports each closed page after the new one opened, and those reports say nothing about what is on top.
class _PathObserver extends NavigatorObserver {
  _PathObserver(this.onPath);
  final ValueChanged<String> onPath;
  final _open = <Route>[];
  void _tell() {
    final n = [for (final r in _open) ?r.settings.name].lastOrNull; // sheets and dialogs have no name
    if (n != null) WidgetsBinding.instance.addPostFrameCallback((_) => onPath(Uri.parse(n).path));
  }

  @override
  void didPush(Route route, Route? previousRoute) {
    _open.add(route);
    _tell();
  }

  @override
  void didPop(Route route, Route? previousRoute) => didRemove(route, previousRoute);
  @override
  void didRemove(Route route, Route? previousRoute) {
    _open.remove(route);
    _tell();
  }

  @override
  void didReplace({Route? newRoute, Route? oldRoute}) {
    final i = oldRoute == null ? -1 : _open.indexOf(oldRoute);
    if (newRoute != null) i < 0 ? _open.add(newRoute) : _open[i] = newRoute;
    _tell();
  }
}
