import 'package:material_ui/material_ui.dart';

import '../ui/kit.dart';
import 'new_request.dart';
import 'order_detail.dart';
import 'orders.dart';
import 'request_detail.dart';
import 'requests.dart';
import 'scan.dart';
import 'tasks.dart';

/// Opens an admin link (as the website writes them) on the matching native screen.
Future<void> openHref(BuildContext context, String href) {
  final u = Uri.parse(href);
  final p = u.pathSegments;
  Widget screen;
  if (u.path == '/admin/requests/new') {
    screen = const NewRequestScreen();
  } else if (p.length == 3 && p[1] == 'requests') {
    screen = RequestDetailScreen(id: p[2]);
  } else if (u.path == '/admin/requests') {
    screen = const RequestsScreen();
  } else if (p.length == 3 && p[1] == 'orders') {
    screen = OrderDetailScreen(id: p[2]);
  } else if (u.path == '/admin/orders') {
    screen = const OrdersScreen();
  } else if (u.path == '/admin/tasks') {
    screen = const TasksScreen();
  } else if (u.path == '/admin/scan') {
    screen = const ScanScreen();
  } else {
    screen = NotBuiltYet(path: u.path);
  }
  return Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
}

/// Test builds only: a module whose native screen is still being built. No release ships with this.
class NotBuiltYet extends StatelessWidget {
  const NotBuiltYet({super.key, required this.path});
  final String path;
  @override
  Widget build(BuildContext context) => Screen(children: [
        const PageHeader(title: 'Coming in a later build', back: true),
        EmptyState(
          icon: 'clock',
          title: 'This page is being built',
          body: 'The native screen for $path arrives in a later test build.',
        ),
      ]);
}
