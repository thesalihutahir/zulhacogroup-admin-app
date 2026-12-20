import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../main.dart';
import '../ui/kit.dart';
import 'home.dart';
import 'inbox.dart';
import 'new_request.dart';
import 'orders.dart';
import 'profile.dart';
import 'requests.dart';
import 'search.dart';

/// The website's phone admin frame: top bar (logo, section name, search, bell) and
/// bottom tabs (Home, Requests, raised round + New, Orders, Profile avatar).
/// Tabs the person may not open are left out, as on the website.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  String _tab = 'home';
  int _unread = 0;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _count());
    _poll = Timer.periodic(const Duration(minutes: 1), (_) => _count());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _count() async {
    try {
      final r = await ApiScope.read(context).get('/api/admin/inbox', {'count': '1'});
      if (mounted) setState(() => _unread = (r['unread'] as num?)?.toInt() ?? 0);
    } catch (_) {/* the bell simply shows no number */}
  }

  List<({String id, String label, String icon, bool main})> _tabs(Api api) => [
        (id: 'home', label: 'Home', icon: 'home', main: false),
        if (api.can('requests:view')) (id: 'requests', label: 'Requests', icon: 'list', main: false),
        if (api.can('requests:create')) (id: 'new', label: 'New', icon: 'plus', main: true),
        if (api.can('orders:view')) (id: 'orders', label: 'Orders', icon: 'box', main: false),
        (id: 'profile', label: 'Profile', icon: 'user', main: false),
      ];

  static const _labels = {'home': 'Home', 'requests': 'Work', 'orders': 'Work', 'profile': 'Profile'};

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    final tabs = _tabs(api);
    final pages = tabs.where((t) => !t.main).toList();
    if (!pages.any((t) => t.id == _tab)) _tab = 'home';
    Widget page(String id) => switch (id) {
          'home' => const HomeScreen(),
          'requests' => const RequestsScreen(),
          'orders' => const OrdersScreen(),
          'profile' => const ProfileScreen(),
          _ => const SizedBox(),
        };
    return Scaffold(
      backgroundColor: C.of(context).canvas,
      appBar: TopBar(
        label: _labels[_tab] ?? 'Admin',
        onLogo: () => setState(() => _tab = 'home'),
        onSearch: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SearchScreen())),
        onBell: () async {
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const InboxScreen()));
          _count();
        },
        unread: _unread,
      ),
      body: IndexedStack(
        index: pages.indexWhere((t) => t.id == _tab),
        children: [for (final t in pages) page(t.id)],
      ),
      bottomNavigationBar: BottomTabs(
        tabs: tabs,
        current: _tab,
        name: api.me?['name']?.toString() ?? '',
        photo: api.me?['photo']?.toString(),
        onTap: (id) {
          if (id == 'new') {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NewRequestScreen()));
            return;
          }
          setState(() => _tab = id);
        },
      ),
    );
  }
}
