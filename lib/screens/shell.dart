import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../main.dart';
import 'new_request.dart';
import 'orders.dart';
import 'profile.dart';
import 'requests.dart';
import 'today.dart';

/// Bottom bar as on the website's phone admin: Home, Requests, + New, Orders, Profile.
/// Tabs the person may not open are left out.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _i = 0;

  void goTo(String tab) {
    final tabs = _tabs(ApiScope.read(context));
    final i = tabs.indexWhere((t) => t.id == tab);
    if (i >= 0) setState(() => _i = i);
  }

  List<_Tab> _tabs(Api api) => [
        const _Tab('home', 'Home', Icons.home_outlined, Icons.home),
        if (api.can('requests:view')) const _Tab('requests', 'Requests', Icons.inbox_outlined, Icons.inbox),
        if (api.can('requests:create')) const _Tab('new', 'New', Icons.add_circle_outline, Icons.add_circle),
        if (api.can('orders:view')) const _Tab('orders', 'Orders', Icons.work_outline, Icons.work),
        const _Tab('profile', 'Profile', Icons.person_outline, Icons.person),
      ];

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    final tabs = _tabs(api);
    if (_i >= tabs.length) _i = 0;
    Widget page(String id) => switch (id) {
          'home' => TodayScreen(onOpenTab: goTo),
          'requests' => const RequestsScreen(),
          'orders' => const OrdersScreen(),
          'profile' => const ProfileScreen(),
          _ => const SizedBox(),
        };
    return Scaffold(
      body: IndexedStack(
        index: _i,
        children: [for (final t in tabs) t.id == 'new' ? const SizedBox() : page(t.id)],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _i,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        height: 64,
        onDestinationSelected: (i) {
          if (tabs[i].id == 'new') {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NewRequestScreen()));
            return;
          }
          setState(() => _i = i);
        },
        destinations: [
          for (final t in tabs)
            NavigationDestination(
              icon: Icon(t.icon, size: t.id == 'new' ? 30 : 24, color: t.id == 'new' ? Theme.of(context).colorScheme.primary : null),
              selectedIcon: Icon(t.selected),
              label: t.label,
            ),
        ],
      ),
    );
  }
}

class _Tab {
  const _Tab(this.id, this.label, this.icon, this.selected);
  final String id, label;
  final IconData icon, selected;
}
