import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/config.dart';
import '../core/push.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'inbox.dart';
import 'page.dart';
import 'router.dart';
import 'search.dart';

/// The website's phone admin frame (AdminNav): top bar (logo, hub name, search, bell) and bottom tabs
/// (Home, Requests, raised round + New, Orders, Profile). Pages open inside it, so both bars stay on every page.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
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
        if (api.can('requests:create')) (id: '/admin/requests/new', label: 'New', icon: 'plus', main: true),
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
    final menu = List<Map>.from(api.me?['menu'] ?? const []);
    final hubs = List<Map>.from(api.me?['hubs'] ?? const []);
    final hub = hubOf(menu, _path);
    final label = hub == 'today' ? 'Home' : '${hubs.where((h) => h['id'] == hub).firstOrNull?['label'] ?? 'Admin'}';
    return Scaffold(
      backgroundColor: C.of(context).canvas,
      appBar: TopBar(
        label: label,
        onLogo: () => openHref(context, '/admin', tab: true),
        onSearch: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SearchScreen())),
        onBell: () async {
          await showInbox(context);
          _count();
        },
        unread: _unread,
      ),
      body: NavigatorPopHandler(
        onPopWithResult: (_) => shellNav.currentState?.maybePop(),
        child: Navigator(
          key: shellNav,
          observers: [_observer],
          onGenerateInitialRoutes: (_, _) => [routeFor('/admin')],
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
