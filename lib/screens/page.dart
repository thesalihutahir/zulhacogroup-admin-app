import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/live.dart';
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

  // Live: when something changes the data loads again, soon after the last of its writes and never too often. A page
  // under another one waits until it is on top again.
  static const _settle = Duration(milliseconds: 700), _gap = Duration(seconds: 4), _busy = Duration(seconds: 30);
  StreamSubscription<LiveChange>? _live;
  Timer? _due;
  final _done = <DateTime>[];
  bool _top = true, _stale = false;

  @override
  void initState() {
    super.initState();
    reload();
    _live = liveChanges.stream.listen((c) {
      if (c.mine || c.what.any((w) => w != 'inbox')) _soon();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _top = ModalRoute.of(context)?.isCurrent ?? true;
    if (_top && _stale) _soon();
  }

  @override
  void dispose() {
    _live?.cancel();
    _due?.cancel();
    super.dispose();
  }

  void _soon() {
    if (!_top) {
      _stale = true;
      return;
    }
    if (_due?.isActive == true) return;
    _stale = false;
    final now = DateTime.now();
    final gap = _done.length == 10 && now.difference(_done.first) < const Duration(minutes: 1) ? _busy : _gap;
    final wait = _done.isEmpty ? _settle : gap - now.difference(_done.last);
    _due = Timer(wait > _settle ? wait : _settle, () {
      _done.add(DateTime.now());
      if (_done.length > 10) _done.removeAt(0);
      if (_d != null) reload();
    });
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
