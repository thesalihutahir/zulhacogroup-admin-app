import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/config.dart';
import '../core/push.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../core/theme.dart';
import '../ui/kit.dart';
import 'inbox.dart';
import 'router.dart';
import 'search.dart';

/// The app frame: pages open inside it, each with its own big header (menu, New request, Scan, search and bell
/// from [ShellBar]), above the floating pill nav bar (Home, Requests, Orders, Profile; it shrinks to the tabs a
/// person has). The menu is a dark sidebar: the page slides aside to show every module the person can open.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with SingleTickerProviderStateMixin {
  late final _side = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
  void _openSide() => _side.forward();
  void _closeSide() => _side.reverse();
  String _path = '/admin';
  int _unread = 0;
  Timer? _poll;
  late final _observer = _PathObserver((p) {
    if (mounted && p != _path) setState(() => _path = p);
  });

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _count();
      final h = PhonePush.takePending(); // the app was opened by tapping a notification
      if (h != null) shellNav.currentState?.push(routeFor(h));
    });
    _poll = Timer.periodic(const Duration(minutes: 1), (_) => _count());
    PhonePush.received.addListener(_count);
  }

  @override
  void dispose() {
    PhonePush.received.removeListener(_count);
    _poll?.cancel();
    _side.dispose();
    super.dispose();
  }

  Future<void> _count() async {
    try {
      final r = await ApiScope.read(context).get('/api/admin/inbox', {'count': '1'});
      if (mounted) setState(() => _unread = (r['unread'] as num?)?.toInt() ?? 0);
    } catch (_) {/* the bell simply shows no number */}
  }

  static bool _on(String path, String href, {bool exact = false}) =>
      exact ? path == href : path == href || path.startsWith('$href/');

  List<({String id, String label, String icon, bool main})> _tabs(Api api) => [
        (id: '/admin', label: 'Home', icon: 'home', main: false),
        if (api.can('requests:view')) (id: '/admin/requests', label: 'Requests', icon: 'list', main: false),
        if (api.can('orders:view')) (id: '/admin/orders', label: 'Orders', icon: 'box', main: false),
        (id: 'profile', label: 'Profile', icon: 'user', main: false),
      ];

  String _current(List<({String id, String label, String icon, bool main})> tabs) {
    if (_path.startsWith('/admin/me') || _path.startsWith('/admin/security')) return 'profile';
    for (final t in tabs.where((t) => !t.main && t.id != 'profile' && t.id != '/admin')) {
      if (_on(_path, t.id) && _path != '/admin/requests/new') return t.id;
    }
    return _path == '/admin' ? '/admin' : '';
  }

  void _userMenu(Api api) {
    final me = api.me ?? {};
    showMenuSheet(context, title: '${me['name'] ?? 'Account'}', items: [
      (label: '${me['roles'] ?? ''}', icon: me['isProtected'] == true ? 'lock' : 'shield', danger: false, onTap: null),
      null,
      (label: 'My profile', icon: 'user', danger: false, onTap: () => openHref(context, '/admin/me')),
      if (me['employee'] != false) (label: 'My pay', icon: 'wallet', danger: false, onTap: () => openHref(context, '/admin/me/pay')),
      (label: 'Security', icon: 'shield', danger: false, onTap: () => openHref(context, '/admin/security')),
      (label: 'Appearance', icon: 'sun', danger: false, onTap: () => _appearance(api)),
      (label: 'View public site', icon: 'globe', danger: false, onTap: () => openExternal(site('/').toString())),
      (label: 'Sign out', icon: 'logout', danger: true, onTap: api.signOut),
    ]);
  }

  void _appearance(Api api) => showZSheet<void>(context, title: 'Appearance', body: (ctx) {
        final c = C.of(ctx);
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Light, dark or follow this device', style: T.sm.copyWith(color: c.muted)),
            const SizedBox(height: 8),
            StatefulBuilder(
              builder: (ctx, set) => Segmented(
                items: const [('system', 'Device'), ('light', 'Light'), ('dark', 'Dark')],
                current: api.theme,
                onChanged: (t) async {
                  await api.setTheme(t);
                  set(() {});
                },
              ),
            ),
          ]),
        );
      });

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    final tabs = _tabs(api);
    final menu = List<Map>.from(api.me?['menu'] ?? []);
    final scan = menu.any((m) => m['href'] == '/admin/scan');
    final page = Scaffold(
      backgroundColor: C.of(context).canvas,
      body: SafeArea(
        bottom: false,
        child: ShellBar(
          unread: _unread,
          onMenu: _openSide,
          onNew: api.can('requests:create') ? () => openHref(context, '/admin/requests/new') : null,
          onScan: scan ? () => openHref(context, '/admin/scan') : null,
          onSearch: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SearchScreen())),
          onBell: () async {
            await showInbox(context);
            _count();
          },
          child: NavigatorPopHandler(
            onPopWithResult: (_) => _side.value > 0 ? _closeSide() : shellNav.currentState?.maybePop(),
            child: Navigator(
              key: shellNav,
              observers: [_observer],
              onGenerateInitialRoutes: (_, _) => [routeFor('/admin')],
            ),
          ),
        ),
      ),
      bottomNavigationBar: BottomTabs(
        tabs: tabs,
        current: _current(tabs),
        name: '${api.me?['name'] ?? ''}',
        photo: api.me?['photo']?.toString(),
        onTap: (id) {
          if (id == 'profile') return _userMenu(api);
          openHref(context, id, tab: !tabs.firstWhere((t) => t.id == id).main);
        },
      ),
    );
    return Sidebar(
      progress: _side,
      path: _path,
      api: api,
      items: menu,
      onPick: (href) {
        _closeSide();
        openHref(context, href, tab: href == '/admin');
      },
      onClose: _closeSide,
      onSignOut: api.signOut,
      child: page,
    );
  }
}

/// The menu: a dark navy panel behind the page (the founders' sample, 24 Dec 2026). Opening it slides the page to
/// the right and shrinks it into a rounded card; tapping the page or a module closes it.
class Sidebar extends StatelessWidget {
  const Sidebar({
    super.key,
    required this.progress,
    required this.path,
    required this.api,
    required this.items,
    required this.onPick,
    required this.onClose,
    required this.onSignOut,
    required this.child,
  });
  final Animation<double> progress;
  final String path;
  final Api api;
  final List<Map> items;
  final ValueChanged<String> onPick;
  final VoidCallback onClose, onSignOut;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final me = api.me ?? {};
    final name = '${me['name'] ?? ''}';
    final first = name.trim().split(RegExp(r'\s+')).first;
    const ink = Colors.white;
    final rows = <({String href, String label, String icon})>[
      (href: '/admin', label: 'Home', icon: 'home'),
      (href: '/admin/me', label: 'My profile', icon: 'user'),
      for (final m in items)
        if (m['href'] != '/admin') (href: '${m['href']}', label: '${m['label']}', icon: '${m['icon'] ?? 'grid'}'),
    ];
    bool on(String h) => h == '/admin' ? path == '/admin' : path == h || path.startsWith('$h/');
    final panel = Material(
      color: Z.fg,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 0, 16),
          child: FractionallySizedBox(
            widthFactor: .56,
            alignment: Alignment.centerLeft,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ClipRRect(borderRadius: BorderRadius.circular(18), child: _Square(name: name, src: me['photo']?.toString())),
              const SizedBox(height: 14),
              Text('Hello,', style: T.base.copyWith(color: ink.withValues(alpha: .7))),
              Text(first.isEmpty ? 'there' : first,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: T.section.copyWith(color: ink, fontSize: 22)),
              const SizedBox(height: 22),
              Expanded(
                child: ListView(padding: EdgeInsets.zero, children: [
                  for (final r in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Material(
                        color: on(r.href) ? ink.withValues(alpha: .12) : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          key: ValueKey('side:${r.href}'),
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => onPick(r.href),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                            child: Row(children: [
                              ZIcon(r.icon, size: 20, color: ink),
                              const SizedBox(width: 14),
                              Expanded(
                                  child: Text(r.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: T.base.copyWith(color: ink, fontWeight: on(r.href) ? FontWeight.w600 : FontWeight.w500))),
                            ]),
                          ),
                        ),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 8),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: onSignOut,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  child: Row(children: [
                    ZIcon('logout', size: 20, color: ink.withValues(alpha: .8)),
                    const SizedBox(width: 14),
                    Text('Sign out', style: T.base.copyWith(color: ink.withValues(alpha: .8), fontWeight: FontWeight.w500)),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
    return AnimatedBuilder(
      animation: progress,
      child: child,
      builder: (context, page) {
        final t = Curves.easeOutCubic.transform(progress.value);
        if (t == 0) return page!;
        final w = MediaQuery.sizeOf(context).width;
        return Stack(children: [
          Positioned.fill(child: Opacity(opacity: t.clamp(0, 1), child: panel)),
          Transform(
            alignment: Alignment.centerLeft,
            transform: Matrix4.identity()
              ..translateByDouble(w * .66 * t, 0, 0, 1)
              ..scaleByDouble(1 - .16 * t, 1 - .16 * t, 1, 1),
            child: GestureDetector(
              onTap: onClose,
              onHorizontalDragEnd: (d) => (d.primaryVelocity ?? 0) < 0 ? onClose() : null,
              child: AbsorbPointer(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28 * t),
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(28 * t)),
                    child: page,
                  ),
                ),
              ),
            ),
          ),
        ]);
      },
    );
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
      width: 64,
      height: 64,
      color: c.primary,
      alignment: Alignment.center,
      child: Text(ini.isEmpty ? '?' : ini, style: TextStyle(fontFamily: 'Inter', fontSize: 24, fontWeight: FontWeight.w600, color: c.onPrimary)),
    );
    if (src == null || !src!.startsWith('http')) return initials;
    return Image.network(src!, width: 64, height: 64, fit: BoxFit.cover, errorBuilder: (_, _, _) => initials);
  }
}

class _PathObserver extends NavigatorObserver {
  _PathObserver(this.onPath);
  final ValueChanged<String> onPath;
  void _top(Route? r) {
    final n = r?.settings.name;
    if (n != null) WidgetsBinding.instance.addPostFrameCallback((_) => onPath(Uri.parse(n).path));
  }

  @override
  void didPush(Route route, Route? previousRoute) => _top(route);
  @override
  void didPop(Route route, Route? previousRoute) => _top(previousRoute);
  @override
  void didRemove(Route route, Route? previousRoute) => _top(previousRoute);
  @override
  void didReplace({Route? newRoute, Route? oldRoute}) => _top(newRoute);
}
