import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../ui/kit.dart';
import 'router.dart';

/// The menu item a path belongs to (the longest matching href), as AdminNav works it out.
Map? currentItem(List<Map> menu, String path) {
  Map? best;
  for (final i in menu) {
    final h = '${i['href']}';
    if (h == '/admin' && path != '/admin') continue; // Home is only Home itself
    if ((path == h || path.startsWith('$h/')) && (best == null || h.length > '${best['href']}'.length)) best = i;
  }
  return best;
}

String hubOf(List<Map> menu, String path) => path == '/admin'
    ? 'today'
    : path.startsWith('/admin/hub/')
        ? path.split('/')[3]
        : '${currentItem(menu, path)?['hub'] ?? ''}';

/// HubChips: the pages of this hub as chips under the top bar (only when the hub has two or more).
class HubChips extends StatelessWidget {
  const HubChips({super.key, required this.path});
  final String path;
  @override
  Widget build(BuildContext context) {
    final menu = List<Map>.from(ApiScope.of(context).me?['menu'] ?? const []);
    final hub = hubOf(menu, path);
    final items = menu.where((i) => i['hub'] == hub && hub != 'today').toList();
    if (items.length < 2) return const SizedBox.shrink();
    final cur = currentItem(menu, path)?['href'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: SizedBox(
        height: 40,
        child: OverflowBox(
          maxWidth: MediaQuery.of(context).size.width,
          child: Chips(
            items: [for (final i in items) ('${i['href']}', '${i['label']}')],
            current: '$cur',
            onChanged: (h) => h == cur ? null : openHref(context, h),
          ),
        ),
      ),
    );
  }
}

/// Page title row (`h1` 20px semibold, action button on the right, items-end).
class PageTitle extends StatelessWidget {
  const PageTitle(this.title, {super.key, this.action, this.sub, this.subSmall = false});
  final String title;
  final String? sub;
  final bool subSmall; // `text-sm text-muted` instead of a plain muted <p>
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: T.title.copyWith(color: c.fg, height: 1.02)), // admin h1: 20px, line-height 1.02
          if (sub != null) Text(sub!, style: (subSmall ? T.sm : T.base.copyWith(height: 1.5)).copyWith(color: c.muted)),
        ]),
      ),
      if (action != null) ...[const SizedBox(width: 12), action!],
    ]);
  }
}

/// A page inside the admin frame: loads its data, then shows the hub chips and its blocks 20px apart (space-y-5).
class DataPage extends StatefulWidget {
  const DataPage({super.key, required this.path, required this.load, required this.builder, this.gap = 20});
  final double gap; // space-y-5 on list pages, space-y-6 on detail pages
  final String path;
  final Future<Map<String, dynamic>> Function(BuildContext context) load;
  final List<Widget> Function(BuildContext context, Map<String, dynamic> d, Future<void> Function() reload) builder;
  @override
  State<DataPage> createState() => DataPageState();
}

class DataPageState extends State<DataPage> {
  Map<String, dynamic>? _d;
  Object? _err;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final d = await widget.load(context);
      if (mounted) setState(() => (_d = d, _err = null));
    } catch (e) {
      if (mounted) setState(() => _err = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final d = _d;
    final blocks = d == null
        ? [
            if (_err == null)
              const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
            else
              EmptyState(
                icon: 'alert',
                title: 'This page did not load',
                body: '$_err',
                action: ZButton('Try again', size: 'sm', variant: BtnVariant.outline, onPressed: reload),
              ),
          ]
        : widget.builder(context, d, reload);
    return RefreshIndicator(
      color: c.link,
      onRefresh: reload,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          HubChips(path: widget.path),
          for (var i = 0; i < blocks.length; i++) ...[if (i > 0) SizedBox(height: widget.gap), blocks[i]],
        ],
      ),
    );
  }
}

/// A page with no data to load: the hub chips, then its blocks `gap` apart.
class PageList extends StatelessWidget {
  const PageList({super.key, required this.path, required this.children, this.gap = 20});
  final String path;
  final List<Widget> children;
  final double gap;
  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          HubChips(path: path),
          for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(height: gap), children[i]],
        ],
      );
}
