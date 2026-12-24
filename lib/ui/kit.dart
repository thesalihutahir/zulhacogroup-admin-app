// The Zulhaco app design (approved 23 Dec 2026): soft white cards on the panel colour, big bold titles,
// round icon buttons, pill chips and a floating navy pill nav bar. The website uses the same sizes and colours.
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../core/icon_paths.dart';
import '../core/theme.dart';

/// Status colours (bg, fg) for a tone in the current brightness.
(Color, Color) toneColorsOf(BuildContext context, String? tone) => toneColors(tone, Theme.of(context).brightness);

/// Colour roles of the Group world (app/tokens.css), light or dark.
class C {
  C._(this.dark, [this.world]);
  final bool dark;
  final String? world; // a division's world (`data-world`), whose own colours win
  static C of(BuildContext context) =>
      C._(Theme.of(context).brightness == Brightness.dark, context.dependOnInheritedWidgetOfExactType<World>()?.division);

  Map<String, int>? get _w => _worlds['$world-${dark ? 'dark' : 'light'}'];
  Color _t(String k, Color base) => _w?[k] == null ? base : Color(_w![k]!);

  Color get canvas => _t('page', dark ? Z.dPage : Z.panel); // --c-canvas
  Color get page => _t('page', dark ? Z.dPage : Z.page);
  Color get card => _t('card', dark ? Z.dCard : Z.card);
  Color get panel => _t('panel', dark ? Z.dPanel : Z.panel);
  Color get tint => _t('tint', dark ? Z.dPanel : Z.tint);
  Color get fg => _t('fg', dark ? Z.dFg : Z.fg);
  /// Body text inside a world: text with no colour class keeps the page's own ink, not the world's --c-fg.
  Color get ink => dark ? Z.dFg : Z.fg;
  Color get muted => _t('muted', dark ? Z.dMuted : Z.muted);
  Color get line => _t('line', dark ? Z.dLine : Z.line);
  Color get link => _t('link', dark ? const Color(0xFF3C99C0) : const Color(0xFF0173A4));
  Color get primary => _t('primary', Z.primary);
  Color get onPrimary => Colors.white;
  Color get band => _t('band', dark ? Z.dCard : Z.fg);
  Color get onBand => _t('onBand', dark ? Z.dFg : Z.page);
  Color get dangerSolid => dark ? const Color(0xFFD13840) : Z.errorSolid;
  Color get warningSolid => const Color(0xFFF2B84B);
  Color get successSolid => dark ? const Color(0xFF2FB872) : const Color(0xFF1A7F4F);

  /// --shadow-sm / --shadow-md
  List<BoxShadow> get shadowSm => dark
      ? const []
      : [
          BoxShadow(color: const Color(0xFF0C1D32).withValues(alpha: .05), offset: const Offset(0, 1), blurRadius: 2),
          BoxShadow(color: const Color(0xFF0C1D32).withValues(alpha: .05), offset: const Offset(0, 8), blurRadius: 24),
        ];

  /// The selected chip and the active-tab ink: navy in light mode, near-white in dark mode.
  Color get chipOn => dark ? (world == null ? Z.dFg : fg) : band;
  Color get onChipOn => dark ? page : onBand;

  /// The hero card (one per page, holds the main figure): deep navy in light mode, card in dark mode.
  Color get hero => _t('band', dark ? Z.dCard : Z.fg);
  Color get onHero => _t('onBand', dark ? Z.dFg : Z.page);
  List<BoxShadow> get shadowMd =>
      [BoxShadow(color: const Color(0xFF0C1D32).withValues(alpha: dark ? .35 : .12), offset: const Offset(0, 6), blurRadius: 18)];
}

/// Type scale (tailwind.config.js): xs 11.5/16, sm 12.5/18, base 14/20, lg 16/22, xl 18/24, 2xl 20/26.
class T {
  static const xs = TextStyle(fontFamily: 'Inter', fontSize: 11.5, height: 16 / 11.5);
  static const sm = TextStyle(fontFamily: 'Inter', fontSize: 12.5, height: 18 / 12.5);
  static const base = TextStyle(fontFamily: 'Inter', fontSize: 14, height: 20 / 14);
  static const lg = TextStyle(fontFamily: 'Inter', fontSize: 16, height: 22 / 16);
  static const xl = TextStyle(fontFamily: 'Inter', fontSize: 18, height: 24 / 18);
  static const x2 = TextStyle(fontFamily: 'Inter', fontSize: 20, height: 26 / 20);
  static const x3 = TextStyle(fontFamily: 'Inter', fontSize: 24, height: 30 / 24);
  static const title = TextStyle(fontFamily: 'Inter', fontSize: 30, height: 1.1, fontWeight: FontWeight.w700, letterSpacing: -1.05);
  /// A large figure on a hero card (40px, tight, tabular).
  static const figure = TextStyle(fontFamily: 'Inter', fontSize: 40, height: 1.1, fontWeight: FontWeight.w700, letterSpacing: -1.6, fontFeatures: tabular);
  static const section = TextStyle(fontFamily: 'Inter', fontSize: 19, height: 24 / 19, fontWeight: FontWeight.w700, letterSpacing: -0.5);
  static const tabular = [FontFeature.tabularFigures()];

  /// A global h2/h3 with `!text-lg`: semibold, -0.03em, line-height 1.1.
  static const h = TextStyle(fontFamily: 'Inter', fontSize: 16, height: 1.1, fontWeight: FontWeight.w600, letterSpacing: -0.48);
}

/// Solid icon from the website's set (Phosphor fill).
class ZIcon extends StatelessWidget {
  const ZIcon(this.name, {super.key, this.size = 24, this.color});
  final String name;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final d = kIconPaths[name] ?? kIconPaths['info']!;
    final c = color ?? IconTheme.of(context).color ?? C.of(context).fg;
    return SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256"><path d="$d"/></svg>',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(c, BlendMode.srcIn),
    );
  }
}

/// The Zulhaco mark as a single colour (the web header masks logo-group.svg with currentColor).
class ZLogo extends StatelessWidget {
  const ZLogo({super.key, this.height = 32, this.color});
  final double height;
  final Color? color;
  @override
  Widget build(BuildContext context) => SvgPicture.asset('assets/brand/logo-group.svg',
      height: height, colorFilter: ColorFilter.mode(color ?? C.of(context).fg, BlendMode.srcIn));
}

/// A soft white card (24px corners, no border).
class ZCard extends StatelessWidget {
  const ZCard({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.onTap, this.radius = 24, this.color});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final double radius;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(color: color ?? c.card, borderRadius: BorderRadius.circular(radius), boxShadow: c.shadowSm),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? Padding(padding: padding, child: child) : InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      ),
    );
  }
}

/// Panel: a card with an optional title row (dashboards/widgets.jsx).
class Panel extends StatelessWidget {
  const Panel({super.key, this.title, this.action, required this.child});
  final String? title;
  final Widget? action;
  final Widget child;
  @override
  Widget build(BuildContext context) => ZCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (title != null || action != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(children: [
                Expanded(child: Text(title ?? '', style: T.section.copyWith(color: C.of(context).fg))),
                ?action,
              ]),
            ),
          child,
        ]),
      );
}

/// Icon tile: a rounded square in the tint colour (it was a circle before the 23 Dec design).
class IconCircle extends StatelessWidget {
  const IconCircle(this.icon, {super.key, this.size = 44, this.bg, this.fg});
  final String icon;
  final double size;
  final Color? bg, fg;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg ?? c.tint, borderRadius: BorderRadius.circular(size * .33)),
      alignment: Alignment.center,
      child: ZIcon(icon, size: (size * .46).roundToDouble(), color: fg ?? c.primary),
    );
  }
}

/// Badge with a dot: status shown as word + dot, never colour alone.
class StatusPill extends StatelessWidget {
  const StatusPill(this.label, {super.key, this.tone = 'neutral', this.dot = true, this.icon});
  final String label;
  final String tone;
  final bool dot;
  final String? icon; // an icon before the label (12px), as in `<Badge><Icon size={12} /> …</Badge>`
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    var (bg, fg) = toneColors(tone, Theme.of(context).brightness);
    if (tone == 'neutral') (bg, fg) = (c.panel, c.fg);
    if (tone == 'primary') (bg, fg) = (c.primary, c.onPrimary);
    // Status as a dot and a coloured word (no fill); neutral and primary keep a soft pill so they still read as tags.
    final plain = dot && tone != 'neutral' && tone != 'primary';
    if (plain && tone == 'info') fg = Theme.of(context).brightness == Brightness.dark ? fg : c.primary;
    return Container(
      padding: plain ? EdgeInsets.zero : const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: plain ? null : BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (dot) ...[
          Container(width: 7, height: 7, decoration: BoxDecoration(color: fg, shape: BoxShape.circle)),
          const SizedBox(width: 5),
        ],
        if (icon != null) ...[ZIcon(icon!, size: 12, color: fg), const SizedBox(width: 4)],
        Flexible(child: Text(label, style: T.xs.copyWith(color: fg, fontWeight: FontWeight.w600))),
      ]),
    );
  }
}

/// Count bubble (solid error colour).
class CountBubble extends StatelessWidget {
  const CountBubble(this.n, {super.key});
  final int n;
  @override
  Widget build(BuildContext context) => n <= 0
      ? const SizedBox.shrink()
      : Container(
          constraints: const BoxConstraints(minWidth: 18),
          height: 18,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(color: C.of(context).dangerSolid, borderRadius: BorderRadius.circular(9)),
          alignment: Alignment.center,
          child: Text(n > 99 ? '99+' : '$n', style: const TextStyle(fontSize: 11, height: 1, color: Colors.white)),
        );
}

enum BtnVariant { primary, outline, soft, ghost, danger }

/// Pill button (buttonClass in core.jsx): rounded-full, 2px border, sm 38 / md 48 / lg 56 high.
class ZButton extends StatelessWidget {
  const ZButton(this.label,
      {super.key, this.onPressed, this.icon, this.variant = BtnVariant.primary, this.size = 'md', this.block = false, this.loading = false});
  final String label;
  final VoidCallback? onPressed;
  final String? icon;
  final BtnVariant variant;
  final String size;
  final bool block, loading;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final (bg, fg, border) = switch (variant) {
      BtnVariant.primary => (c.primary, c.onPrimary, c.primary),
      BtnVariant.outline => (Colors.transparent, c.fg, c.line),
      BtnVariant.soft => (c.tint, c.fg, Colors.transparent),
      BtnVariant.ghost => (Colors.transparent, c.fg, Colors.transparent),
      BtnVariant.danger => (c.dangerSolid, Colors.white, c.dangerSolid),
    };
    final h = size == 'sm' ? 38.0 : (size == 'lg' ? 56.0 : 50.0);
    final px = size == 'sm' ? 16.0 : (size == 'lg' ? 32.0 : 24.0);
    final fs = size == 'sm' ? 12.5 : (size == 'lg' ? 16.0 : 14.0);
    final disabled = onPressed == null || loading;
    final child = Row(mainAxisSize: block ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
      if (loading)
        SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5, color: fg))
      else if (icon != null)
        ZIcon(icon!, size: 18, color: fg),
      if (loading || icon != null) const SizedBox(width: 8),
      Flexible(child: Text(label, style: TextStyle(fontFamily: 'Inter', fontSize: fs, fontWeight: FontWeight.w600, color: fg), overflow: TextOverflow.ellipsis)),
    ]);
    return Opacity(
      opacity: disabled && !loading ? .5 : 1,
      child: Material(
        color: bg,
        shape: StadiumBorder(side: BorderSide(color: border, width: 2)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: disabled ? null : onPressed,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: h, minWidth: block ? double.infinity : 0), // border-2 is painted inside, as with box-sizing
            child: Padding(padding: EdgeInsets.symmetric(horizontal: px), child: Center(widthFactor: 1, child: child)),
          ),
        ),
      ),
    );
  }
}

/// Round icon button: a 44px white circle with a soft shadow ([filled]), or a bare icon.
class RoundButton extends StatelessWidget {
  const RoundButton(this.icon,
      {super.key, required this.label, this.onTap, this.badge = 0, this.size = 44, this.filled = false, this.primary = false});
  final String icon, label;
  final VoidCallback? onTap;
  final int badge;
  final double size;
  final bool filled;
  final bool primary; // the main action: a primary-coloured circle
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: Material(
          color: primary ? c.primary : (filled ? c.card : Colors.transparent),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Container(
              width: size,
              height: size,
              decoration: filled || primary ? BoxDecoration(shape: BoxShape.circle, boxShadow: c.shadowSm) : null,
              child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
                ZIcon(icon, size: 20, color: primary ? c.onPrimary : c.fg),
                if (badge > 0) Positioned(top: 2, right: 0, child: CountBubble(badge)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pages opened by a bottom tab (no back button on them).
const kTabRoots = {'/admin', '/admin/requests', '/admin/orders'};

/// What the app frame puts on every page header: the menu (sidebar), New request and Scan when allowed,
/// search and the bell (with its unread count).
class ShellBar extends InheritedWidget {
  const ShellBar(
      {super.key, required this.onSearch, required this.onBell, required this.unread, this.onMenu, this.onNew, this.onScan, required super.child});
  final VoidCallback onSearch, onBell;
  final VoidCallback? onMenu, onNew, onScan;
  final int unread;
  static ShellBar? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ShellBar>();
  @override
  bool updateShouldNotify(ShellBar old) => old.unread != unread;
}

class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.name, this.src, this.size = 36});
  final String name;
  final String? src;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    if (src != null && src!.startsWith('http')) {
      return ClipOval(
          child: Image.network(src!, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, _, _) => _initials(c)));
    }
    return _initials(c);
  }

  Widget _initials(C c) {
    final ini = name.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).take(2).map((s) => s[0].toUpperCase()).join();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(ini.isEmpty ? '?' : ini, style: TextStyle(fontSize: size * .38, color: c.onPrimary, fontWeight: FontWeight.w500)),
    );
  }
}

/// Page header: one row of round buttons on top (back, or the menu on top-level pages, on the left; New
/// request, Scan, search and the bell on the right), then the big bold title with its sub line. [action] sits on
/// the right of the title.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.sub, this.back, this.action, this.buttons = true, this.subStyle});
  final String title;
  final String? sub;
  final bool? back; // null: a back button whenever there is a page to go back to
  final Widget? action;
  final bool buttons; // false: no frame buttons (the page is not inside the app frame)
  final TextStyle? subStyle;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final bar = buttons ? ShellBar.of(context) : null;
    final route = ModalRoute.of(context);
    final path = Uri.tryParse(route?.settings.name ?? '')?.path ?? '';
    // Pages that a bottom tab opens are tab roots: no back button, as on Home.
    final canBack = back ?? ((route?.canPop ?? false) && !kTabRoots.contains(path));
    final right = <Widget>[
      if (bar != null) ...[
        if (bar.onNew != null && path != '/admin/requests/new') RoundButton('plus', label: 'New request', primary: true, onTap: bar.onNew),
        if (bar.onScan != null && path != '/admin/scan') RoundButton('qr', label: 'Scan a code', filled: true, onTap: bar.onScan),
        RoundButton('search', label: 'Search', filled: true, onTap: bar.onSearch),
        RoundButton('bell', label: 'Notifications', filled: true, onTap: bar.onBell, badge: bar.unread),
      ],
    ];
    final Widget? left = canBack
        ? RoundButton('left', label: 'Back', filled: true, onTap: () => Navigator.of(context).maybePop())
        : bar?.onMenu != null
            ? RoundButton('menu', label: 'Menu', filled: true, onTap: bar!.onMenu)
            : null;
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: T.title.copyWith(color: c.fg)),
      if (sub != null && sub!.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(sub!, style: subStyle ?? T.base.copyWith(color: c.muted)),
      ],
    ]);
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (left != null || right.isNotEmpty) ...[
          Row(children: [
            ?left,
            const Spacer(),
            for (var i = 0; i < right.length; i++) ...[if (i > 0) const SizedBox(width: 8), right[i]],
          ]),
          const SizedBox(height: 16),
        ],
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: text),
          if (action != null) ...[const SizedBox(width: 12), action!],
        ]),
      ]),
    );
  }
}

/// Segmented switch (lens tabs): a row of pill chips, the selected one navy, each with an optional count.
class Segmented extends StatelessWidget {
  const Segmented({super.key, required this.items, required this.current, required this.onChanged, this.badges = const {}, this.fill = false});
  final List<(String id, String label)> items;
  final String current;
  final ValueChanged<String> onChanged;
  final Map<String, int> badges; // count after a tab's label
  final bool fill; // kept for callers; the chips always start on the left
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (id, label) in items)
            _KeepVisible(
              active: id == current,
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Pill(label: label, on: id == current, count: badges[id] ?? 0, onTap: () => onChanged(id)),
              ),
            ),
        ]),
      );
}

/// One pill chip (38px): white, or navy when selected; an optional count bubble after the label.
class Pill extends StatelessWidget {
  const Pill({super.key, required this.label, required this.on, required this.onTap, this.count = 0});
  final String label;
  final bool on;
  final int count;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final fg = on ? c.onChipOn : c.fg;
    return Semantics(
      selected: on,
      button: true,
      child: Material(
        color: on ? c.chipOn : c.card,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(label, style: T.base.copyWith(fontWeight: FontWeight.w500, color: fg)),
              if (count > 0)
                Container(
                  margin: const EdgeInsets.only(left: 6),
                  constraints: const BoxConstraints(minWidth: 20),
                  height: 20,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: on ? c.onChipOn.withValues(alpha: .18) : c.panel, borderRadius: BorderRadius.circular(999)),
                  child: Text('$count', style: T.xs.copyWith(fontWeight: FontWeight.w600, color: fg, height: 1)),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Scrolls its child into view inside the nearest horizontal scroller when it becomes active
/// (the selected tab of a Segmented that is wider than its box), the way a browser shows a clicked tab.
class _KeepVisible extends StatefulWidget {
  const _KeepVisible({required this.active, required this.child});
  final bool active;
  final Widget child;
  @override
  State<_KeepVisible> createState() => _KeepVisibleState();
}

class _KeepVisibleState extends State<_KeepVisible> {
  void _show() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final pos = Scrollable.maybeOf(context, axis: Axis.horizontal)?.position;
        final ro = context.findRenderObject();
        if (pos == null || ro == null) return;
        pos.ensureVisible(ro, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
        pos.ensureVisible(ro, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
      });

  @override
  void initState() {
    super.initState();
    if (widget.active) _show();
  }

  @override
  void didUpdateWidget(_KeepVisible old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _show();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Section title with an action link on the right ("Arrange", "All", "See all").
class Heading extends StatelessWidget {
  const Heading(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    // Arrange.jsx Heading: mb-2, the button is min-h 36, rounded-full, px-3, text-sm medium, link colour.
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 0, 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 36),
        child: Row(children: [
          Expanded(child: Text(title, style: T.section.copyWith(color: c.fg))),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: const StadiumBorder(),
                foregroundColor: c.muted,
                textStyle: T.sm.copyWith(fontWeight: FontWeight.w500),
              ),
              child: Text(action!),
            ),
        ]),
      ),
    );
  }
}

/// Arrange.jsx Arranger: number, name, up and down; Save order or Cancel. Saved per person on the website.
class Arranger extends StatefulWidget {
  const Arranger({super.key, required this.items, required this.onSave, required this.onCancel});
  final List<({String key, String label})> items;
  final Future<void> Function(List<String> keys) onSave;
  final VoidCallback onCancel;
  @override
  State<Arranger> createState() => _ArrangerState();
}

class _ArrangerState extends State<Arranger> {
  late final _list = [...widget.items];
  bool _busy = false;

  void _move(int i, int d) {
    final j = i + d;
    if (j < 0 || j >= _list.length) return;
    setState(() {
      final x = _list[i];
      _list[i] = _list[j];
      _list[j] = x;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    Widget arrow(String icon, String label, VoidCallback? on) => Semantics(
          button: true,
          label: label,
          child: InkResponse(
            onTap: on,
            radius: 20,
            child: SizedBox(
                width: 40, height: 40, child: Center(child: Opacity(opacity: on == null ? .3 : 1, child: ZIcon(icon, size: 18, color: c.fg)))),
          ),
        );
    return ZCard(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text('The first ones show on Home. Move what you use most to the top.', style: T.sm.copyWith(color: c.muted)),
        ),
        for (var i = 0; i < _list.length; i++) ...[
          if (i > 0) Divider(height: 1, color: c.line),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 0, 6),
            child: Row(children: [
              SizedBox(
                  width: 24,
                  child: Text('${i + 1}', textAlign: TextAlign.right, style: T.sm.copyWith(color: c.muted, fontFeatures: T.tabular))),
              const SizedBox(width: 8),
              Expanded(child: Text(_list[i].label, overflow: TextOverflow.ellipsis, style: T.base.copyWith(color: c.fg))),
              arrow('up', 'Move ${_list[i].label} up', i == 0 ? null : () => _move(i, -1)),
              const SizedBox(width: 8),
              arrow('down', 'Move ${_list[i].label} down', i == _list.length - 1 ? null : () => _move(i, 1)),
            ]),
          ),
        ],
        const SizedBox(height: 12),
        Row(children: [
          ZButton('Save order', size: 'sm', loading: _busy, onPressed: () async {
            setState(() => _busy = true);
            try {
              await widget.onSave([for (final x in _list) x.key]);
            } finally {
              if (mounted) setState(() => _busy = false);
            }
          }),
          const SizedBox(width: 8),
          ZButton('Cancel', size: 'sm', variant: BtnVariant.ghost, onPressed: _busy ? null : widget.onCancel),
        ]),
      ]),
    );
  }
}

/// One figure on Home (Stat, phone row): icon circle, label, hint, figure; tone tints the circle and figure.
class Figure {
  const Figure({required this.label, required this.value, this.icon = 'chart', this.hint, this.tone, this.onTap});
  final String label, value, icon;
  final String? hint, tone;
  final VoidCallback? onTap;
}

/// Figures card (ArrangeFigures on phones): the first [rows] rows, then "N more ▾".
class FigureRows extends StatefulWidget {
  const FigureRows({super.key, required this.items, this.rows = 2});
  final List<Figure> items;
  final int rows;
  @override
  State<FigureRows> createState() => _FigureRowsState();
}

class _FigureRowsState extends State<FigureRows> {
  bool _all = false;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final b = Theme.of(context).brightness;
    final extra = widget.items.length - widget.rows;
    final shown = _all || extra <= 0 ? widget.items : widget.items.take(widget.rows).toList();
    final children = <Widget>[];
    for (final f in shown) {
      final t = f.tone == 'danger' || f.tone == 'warning' ? toneColors(f.tone, b) : null;
      children.add(InkWell(
        onTap: f.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(children: [
            IconCircle(f.icon, size: 40, bg: t?.$1, fg: t?.$2),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(f.label, style: T.base.copyWith(fontWeight: FontWeight.w500, color: c.fg, height: 1.35)),
                if (f.hint != null) Text(f.hint!, style: T.xs.copyWith(color: c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
            const SizedBox(width: 12),
            Text(f.value,
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w600, fontFeatures: T.tabular, color: t?.$2 ?? c.fg)),
            if (f.onTap != null) ...[const SizedBox(width: 6), ZIcon('right', size: 16, color: c.muted)],
          ]),
        ),
      ));
      children.add(Divider(height: 1, thickness: 1, color: c.line));
    }
    if (extra > 0) {
      children.add(InkWell(
        onTap: () => setState(() => _all = !_all),
        child: SizedBox(
          height: 48,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(_all ? 'Show less' : '$extra more', style: T.sm.copyWith(fontWeight: FontWeight.w500, color: c.link)),
            const SizedBox(width: 6),
            ZIcon(_all ? 'up' : 'down', size: 16, color: c.link),
          ]),
        ),
      ));
    } else if (children.isNotEmpty) {
      children.removeLast();
    }
    return ZCard(padding: EdgeInsets.zero, child: Column(children: children));
  }
}

/// Home menu (ArrangeMenu on phones): four tiles per row; with more than four, the last is More.
class MenuTiles extends StatefulWidget {
  const MenuTiles({super.key, required this.items});
  final List<({String label, String icon, VoidCallback onTap})> items;
  @override
  State<MenuTiles> createState() => _MenuTilesState();
}

class _MenuTilesState extends State<MenuTiles> {
  bool _all = false;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final fits = widget.items.length <= 4;
    final shown = fits || _all ? widget.items : widget.items.take(3).toList();
    Widget tile(String icon, String label, VoidCallback onTap) => ZCard(
          radius: 16,
          padding: EdgeInsets.zero,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 84),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                ZIcon(icon, size: 24, color: c.link),
                const SizedBox(height: 6),
                Text(label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: T.sm.copyWith(fontWeight: FontWeight.w500, color: c.fg, height: 1.2)),
              ]),
            ),
          ),
        );
    final tiles = [
      for (final i in shown) tile(i.icon, i.label, i.onTap),
      if (!fits) tile(_all ? 'up' : 'more', _all ? 'Less' : 'More', () => setState(() => _all = !_all)),
    ];
    return LayoutBuilder(builder: (context, box) {
      final w = (box.maxWidth - 3 * 10) / 4;
      return Wrap(spacing: 10, runSpacing: 10, children: [for (final t in tiles) SizedBox(width: w, child: t)]);
    });
  }
}

/// List row (Row in ui/app.jsx): icon circle, title, sub-line, value/status on the right, chevron when tappable.
class ListRow extends StatelessWidget {
  const ListRow(
      {super.key, required this.title, this.sub, this.icon, this.lead, this.value, this.valueSub, this.status, this.tone = 'neutral', this.trail, this.onTap});
  final String title;
  final String? sub, icon, value, valueSub, status;
  final String tone;
  final Widget? lead, trail;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return ZCard(
      radius: 20,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(children: [
          if (lead != null) ...[lead!, const SizedBox(width: 12)] else if (icon != null) ...[IconCircle(icon!, size: 42), const SizedBox(width: 12)],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.lg.copyWith(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -0.15, color: c.fg)),
              if (sub != null && sub!.isNotEmpty)
                Text(sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.sm.copyWith(color: c.muted)),
            ]),
          ),
          if (value != null || status != null || valueSub != null) ...[
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
              if (value != null) Text(value!, style: T.base.copyWith(fontWeight: FontWeight.w600, fontFeatures: T.tabular, color: c.fg)),
              if (status != null) Padding(padding: EdgeInsets.only(top: value != null ? 2 : 0), child: StatusPill(status!, tone: tone)),
              if (valueSub != null) Text(valueSub!, style: T.sm.copyWith(color: c.muted, fontFeatures: T.tabular)),
            ]),
          ],
          ?trail,
          if (onTap != null && trail == null) ...[const SizedBox(width: 8), ZIcon('right', size: 16, color: c.muted)],
        ]),
      ),
    );
  }
}

/// EmptyState (core.jsx).
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.title, this.icon = 'box', this.body, this.action});
  final String title;
  final String icon;
  final String? body;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return ZCard(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      child: Column(children: [
        IconCircle(icon, size: 56),
        const SizedBox(height: 12),
        Text(title, textAlign: TextAlign.center, style: T.lg.copyWith(color: c.fg)),
        if (body != null) ...[
          const SizedBox(height: 4),
          Text(body!, textAlign: TextAlign.center, style: T.base.copyWith(color: c.muted)),
        ],
        if (action != null) ...[const SizedBox(height: 16), action!],
      ]),
    );
  }
}

/// Hub page chips (HubChips): the pages of a hub as pill chips, the active one navy.
class Chips extends StatelessWidget {
  const Chips({super.key, required this.items, required this.current, required this.onChanged});
  final List<(String id, String label)> items;
  final String current;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          for (final (id, label) in items)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Pill(label: label, on: id == current, onTap: () => onChanged(id)),
            ),
        ]),
      );
}

/// A screen on the canvas with the phone top bar (logo, section name, search, bell) or a plain back header.
class Screen extends StatelessWidget {
  const Screen({super.key, required this.children, this.topBar, this.onRefresh, this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 32)});
  final List<Widget> children;
  final PreferredSizeWidget? topBar;
  final Future<void> Function()? onRefresh;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    final list = ListView(padding: padding, physics: const AlwaysScrollableScrollPhysics(), children: children);
    return Scaffold(
      backgroundColor: C.of(context).canvas,
      appBar: topBar,
      body: SafeArea(top: topBar == null, bottom: false, child: onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list)),
    );
  }
}

/// Phone top bar (AdminNav header): h-14, logo, muted section name, search and bell.
class TopBar extends StatelessWidget implements PreferredSizeWidget {
  const TopBar({super.key, required this.label, this.onLogo, this.onSearch, this.onBell, this.unread = 0});
  final String label;
  final VoidCallback? onLogo, onSearch, onBell;
  final int unread;
  @override
  Size get preferredSize => const Size.fromHeight(56);
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Material(
      color: c.canvas.withValues(alpha: .9),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              InkResponse(onTap: onLogo, child: const SizedBox(width: 44, height: 44, child: Center(child: ZLogo(height: 32)))),
              const SizedBox(width: 4),
              Expanded(child: Text(label, overflow: TextOverflow.ellipsis, style: T.base.copyWith(fontWeight: FontWeight.w500, color: c.muted))),
              if (onSearch != null) RoundButton('search', label: 'Search', onTap: onSearch),
              if (onBell != null) RoundButton('bell', label: 'Notifications', onTap: onBell, badge: unread),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The floating pill nav bar: a 68px navy pill 16px from the sides. The current tab is a white pill with its
/// icon and name; the others show their icon only; New is a blue circle. Labels stay for screen readers.
class BottomTabs extends StatelessWidget {
  const BottomTabs({super.key, required this.tabs, required this.current, required this.onTap, this.photo, this.name = ''});
  final List<({String id, String label, String icon, bool main})> tabs;
  final String current;
  final ValueChanged<String> onTap;
  final String? photo;
  final String name;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final dark = c.dark;
    final bar = dark ? Z.dCard : Z.fg;
    final idle = dark ? Z.dMuted : Colors.white.withValues(alpha: .66);
    final onBg = dark ? Z.dFg : Colors.white;
    final onFg = dark ? Z.dPage : Z.fg;
    Widget item(({String id, String label, String icon, bool main}) t) {
      final on = current == t.id && !t.main;
      final Widget body;
      if (t.main) {
        body = Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: ZIcon('plus', size: 22, color: c.onPrimary),
        );
      } else if (on) {
        body = AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 48,
          padding: const EdgeInsets.fromLTRB(14, 0, 18, 0),
          decoration: BoxDecoration(color: onBg, borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            t.id == 'profile' ? Avatar(name: name, src: photo, size: 24) : ZIcon(t.icon, size: 22, color: onFg),
            const SizedBox(width: 7),
            Flexible(
              child: Text(t.label,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w600, color: onFg)),
            ),
          ]),
        );
      } else {
        body = SizedBox(
          width: 48,
          height: 48,
          child: Center(child: t.id == 'profile' && photo != null ? Avatar(name: name, src: photo, size: 26) : ZIcon(t.icon, size: 22, color: idle)),
        );
      }
      final w = Semantics(
        button: true,
        selected: on,
        label: t.label,
        excludeSemantics: true,
        child: GestureDetector(key: ValueKey('tab:${t.id}'), behavior: HitTestBehavior.opaque, onTap: () => onTap(t.id), child: body),
      );
      return on ? Flexible(child: w) : w;
    }

    final items = [for (final t in tabs) item(t)];

    return Container(
      color: c.canvas,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          // The bar is as wide as its buttons: with few tabs it shrinks and stays centred, never leaving gaps.
          child: Center(
            heightFactor: 1,
            child: Container(
            height: 68,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: bar,
              borderRadius: BorderRadius.circular(999),
              border: dark ? Border.all(color: Z.dLine) : null,
              boxShadow: [BoxShadow(color: (dark ? Colors.black : Z.fg).withValues(alpha: dark ? .5 : .35), offset: const Offset(0, 10), blurRadius: 30)],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < items.length; i++) ...[if (i > 0) const SizedBox(width: 8), items[i]],
            ]),
          ),
          ),
        ),
      ),
    );
  }
}

/// --c-primary of each division's world (app/tokens.css), light and dark.
Color worldPrimary(String? division, bool dark) => switch (division) {
      'prints' => const Color(0xFF108287),
      'multimedia' => dark ? const Color(0xFFE5C690) : const Color(0xFF183630),
      'apparel' => dark ? const Color(0xFFB89A7D) : const Color(0xFF2F455C),
      'aid' => dark ? const Color(0xFF96BF8A) : const Color(0xFF00412E),
      _ => Z.primary,
    };

/// --c-link of each division's world (app/tokens.css), light and dark.
Color worldLink(String? division, bool dark) => switch (division) {
      'prints' => dark ? const Color(0xFF65B6B9) : const Color(0xFF0E7A80),
      'multimedia' => dark ? const Color(0xFFA8B5A0) : const Color(0xFF486055),
      'apparel' => dark ? const Color(0xFFBA9D80) : const Color(0xFF2F455C),
      'aid' => dark ? const Color(0xFF96BF8A) : const Color(0xFF457B59),
      _ => dark ? const Color(0xFF3C99C0) : const Color(0xFF0173A4),
    };

/// `data-world`: a division's own colours (app/tokens.css) for everything inside.
class World extends InheritedWidget {
  const World({super.key, required this.division, required super.child});
  final String? division;
  @override
  bool updateShouldNotify(World old) => old.division != division;
}

const _worlds = <String, Map<String, int>>{
  'prints-light': {'page': 0xFFFFFFFF, 'card': 0xFFFFFFFF, 'panel': 0xFFEAF5FA, 'tint': 0xFFF1F8FC, 'fg': 0xFF064F55, 'muted': 0xFF336F74, 'line': 0xFFD7E3E4, 'link': 0xFF0E7A80, 'primary': 0xFF108287, 'band': 0xFF064F55, 'onBand': 0xFFFFFFFF},
  'prints-dark': {'page': 0xFF032B2F, 'card': 0xFF12383B, 'panel': 0xFF1F4246, 'tint': 0xFF1F4246, 'fg': 0xFFFFFFFF, 'muted': 0xFFB3BFC1, 'line': 0xFF305154, 'link': 0xFF65B6B9, 'primary': 0xFF108287, 'band': 0xFF12383B, 'onBand': 0xFFFFFFFF},
  'multimedia-light': {'page': 0xFFE3DAC9, 'card': 0xFFF2EEE7, 'panel': 0xFFE4D1AF, 'tint': 0xFFE4D4B8, 'fg': 0xFF183630, 'muted': 0xFF3D544C, 'line': 0xFFC3C0B1, 'link': 0xFF486055, 'primary': 0xFF183630, 'band': 0xFF183630, 'onBand': 0xFFE3DAC9},
  'multimedia-dark': {'page': 0xFF0C1B18, 'card': 0xFF192623, 'panel': 0xFF24302B, 'tint': 0xFF24302B, 'fg': 0xFFE3DAC9, 'muted': 0xFFA2A194, 'line': 0xFF333D38, 'link': 0xFFA8B5A0, 'primary': 0xFFE5C690, 'band': 0xFF192623, 'onBand': 0xFFE3DAC9},
  'apparel-light': {'page': 0xFFF8F8F8, 'card': 0xFFFFFFFF, 'panel': 0xFFECE8E4, 'tint': 0xFFF0EEEB, 'fg': 0xFF2F455C, 'muted': 0xFF536578, 'line': 0xFFD8DBDF, 'link': 0xFF2F455C, 'primary': 0xFF2F455C, 'band': 0xFF2F455C, 'onBand': 0xFFF8F8F8},
  'apparel-dark': {'page': 0xFF18222E, 'card': 0xFF252F3A, 'panel': 0xFF313A44, 'tint': 0xFF313A44, 'fg': 0xFFF8F8F8, 'muted': 0xFFB5B8BB, 'line': 0xFF404952, 'link': 0xFFBA9D80, 'primary': 0xFFB89A7D, 'band': 0xFF252F3A, 'onBand': 0xFFF8F8F8},
  'aid-light': {'page': 0xFFFFFFFF, 'card': 0xFFFFFFFF, 'panel': 0xFFF5F6F3, 'tint': 0xFFF8F9F7, 'fg': 0xFF00412E, 'muted': 0xFF2E6354, 'line': 0xFFD6E1DE, 'link': 0xFF457B59, 'primary': 0xFF00412E, 'band': 0xFF00412E, 'onBand': 0xFFFFFFFF},
  'aid-dark': {'page': 0xFF002017, 'card': 0xFF0F2D25, 'panel': 0xFF1C3931, 'tint': 0xFF1C3931, 'fg': 0xFFFFFFFF, 'muted': 0xFFB2BCB9, 'line': 0xFF2E4841, 'link': 0xFF96BF8A, 'primary': 0xFF96BF8A, 'band': 0xFF0F2D25, 'onBand': 0xFFFFFFFF},
};
