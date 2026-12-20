import 'package:material_ui/material_ui.dart';

import 'order_detail.dart';
import 'request_detail.dart';
import 'tasks.dart';
import 'web.dart';

/// Opens a website admin link in the best place: a native screen where there is one, otherwise the web page.
Future<void> openAdminLink(BuildContext context, String href) {
  final u = Uri.parse(href);
  final p = u.pathSegments;
  Widget? native;
  if (p.length == 3 && p[0] == 'admin' && p[1] == 'requests' && p[2] != 'new') native = RequestDetailScreen(id: p[2]);
  if (p.length == 3 && p[0] == 'admin' && p[1] == 'orders') native = OrderDetailScreen(id: p[2]);
  if (p.length == 2 && p[0] == 'admin' && p[1] == 'tasks') native = const TasksScreen();
  return Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => native ?? WebPage(path: u.hasQuery ? '${u.path}?${u.query}' : u.path)));
}
