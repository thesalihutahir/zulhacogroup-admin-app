import 'package:material_ui/material_ui.dart';

import '../ui/kit.dart';
import '../ui/motion.dart';

/// Page title: the big header (PageHeader).
class PageTitle extends StatelessWidget {
  const PageTitle(this.title, {super.key, this.action, this.sub, this.subSmall = false});
  final String title;
  final String? sub;
  final bool subSmall; // a smaller sub line
  final Widget? action;
  @override
  Widget build(BuildContext context) => PageHeader(
      title: title, sub: sub, action: action, subStyle: subSmall ? T.sm.copyWith(color: C.of(context).muted) : null);
}

/// A page inside the admin frame: loads its data, then shows its blocks [gap] apart. While it loads, and when it
/// cannot, the menu or back button is already there. [foot]: buttons that stay at the bottom.
class DataPage extends StatefulWidget {
  const DataPage({super.key, required this.path, required this.load, required this.builder, this.gap = 12, this.foot});
  final double gap;
  final String path;
  final Future<Map<String, dynamic>> Function(BuildContext context) load;
  final List<Widget> Function(BuildContext context, Map<String, dynamic> d, Future<void> Function() reload) builder;
  final Widget? Function(BuildContext context, Map<String, dynamic> d, Future<void> Function() reload)? foot;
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
            const PageHeader(),
            if (_err == null)
              Waiting(fill: c.dark ? c.card : c.line.withValues(alpha: .6))
            else
              EmptyState(
                icon: 'alert',
                title: 'This page did not load',
                body: '$_err',
                action: ZButton('Try again', size: 'sm', variant: BtnVariant.outline, onPressed: reload),
              ),
          ]
        : widget.builder(context, d, reload);
    final list = RefreshIndicator(
      color: c.link,
      onRefresh: reload,
      // The page plays in once, when its data first arrives; a refresh just changes the figures.
      child: Entrance(
        key: ValueKey(d != null),
        child: _Blocks(blocks, gap: widget.gap, physics: const AlwaysScrollableScrollPhysics()),
      ),
    );
    final foot = d == null ? null : widget.foot?.call(context, d, reload);
    return foot == null ? list : Column(children: [Expanded(child: list), foot]);
  }
}

/// A page with no data to load: its blocks [gap] apart, and [foot] at the bottom.
class PageList extends StatelessWidget {
  const PageList({super.key, required this.path, required this.children, this.gap = 12, this.foot});
  final String path;
  final List<Widget> children;
  final double gap;
  final Widget? foot;
  @override
  Widget build(BuildContext context) {
    final list = Entrance(child: _Blocks(children, gap: gap));
    return foot == null ? list : Column(children: [Expanded(child: list), foot!]);
  }
}

class _Blocks extends StatelessWidget {
  const _Blocks(this.blocks, {required this.gap, this.physics});
  final List<Widget> blocks;
  final double gap;
  final ScrollPhysics? physics;
  // The header carries its own space below it, and headings their own above, so only plain blocks get the gap.
  static bool _own(Widget w) => w is PageHeader || w is PageTitle;
  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        physics: physics,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          for (var i = 0; i < blocks.length; i++) ...[if (i > 0 && !_own(blocks[i - 1])) SizedBox(height: gap), _own(blocks[i]) ? blocks[i] : Rise(order: i, child: blocks[i])],
        ],
      );
}
