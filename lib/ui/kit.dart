// The Zulhaco app design (approved 23 Dec 2026): soft white cards on the panel colour, big bold titles,
// round icon buttons and pill chips. The website uses the same sizes and colours.
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../main.dart';
import '../core/icon_paths.dart';
import '../core/theme.dart';
import 'motion.dart';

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
  /// The thin line round the quietest buttons (`border-fg/25` on the website): clearer than [line], lighter than a main button.
  Color get quiet => fg.withValues(alpha: .25);
  Color get link => _t('link', dark ? Z.dMark : Z.mark);
  Color get primary => _t('primary', dark ? Z.dPrimary : Z.primary);
  Color get onPrimary => _t('onPrimary', dark ? Z.fg : Z.page);
  /// --c-mark: icons, figures and small highlights (Group: the blue, its buttons stay charcoal).
  Color get mark => _t('mark', dark ? Z.dMark : Z.mark);
  Color get band => _t('band', dark ? Z.dCard : Z.fg);
  Color get onBand => _t('onBand', dark ? Z.dFg : Z.page);
  Color get dangerSolid => dark ? const Color(0xFFD13840) : Z.errorSolid;
  Color get warningSolid => const Color(0xFFF2B84B);
  Color get successSolid => dark ? const Color(0xFF2FB872) : const Color(0xFF1A7F4F);

  /// --shadow-sm / --shadow-md
  List<BoxShadow> get shadowSm => dark
      ? const []
      : [
          BoxShadow(color: Z.fg.withValues(alpha: .05), offset: const Offset(0, 1), blurRadius: 2),
          BoxShadow(color: Z.fg.withValues(alpha: .05), offset: const Offset(0, 8), blurRadius: 24),
        ];

  /// The selected chip and the active-tab ink: charcoal in light mode, near-white in dark mode.
  Color get chipOn => dark ? (world == null ? Z.dFg : fg) : band;
  Color get onChipOn => dark ? page : onBand;

  /// The side menu behind the page: the same charcoal in both modes, and the light blue that reads on it.
  Color get menu => Z.fg;
  Color get menuAccent => Z.dMark;

  /// The hero card (one per page, holds the main figure): charcoal in light mode, card in dark mode.
  Color get hero => _t('band', dark ? Z.dCard : Z.fg);
  Color get onHero => _t('onBand', dark ? Z.dFg : Z.page);
  Color get onHeroSoft => onHero.withValues(alpha: .75);
  List<BoxShadow> get shadowMd =>
      [BoxShadow(color: Z.fg.withValues(alpha: dark ? .35 : .12), offset: const Offset(0, 6), blurRadius: 18)];
}

/// Type scale (tailwind.config.js): xs 11.5/16, sm 12.5/18, base 14/20, lg 16/22, xl 18/24, 2xl 20/26.
class T {
  static const xs = TextStyle(fontFamily: 'Inter', fontSize: 11.5, height: 16 / 11.5, letterSpacing: 0);
  static const sm = TextStyle(fontFamily: 'Inter', fontSize: 12.5, height: 18 / 12.5, letterSpacing: 0);
  static const base = TextStyle(fontFamily: 'Inter', fontSize: 14, height: 20 / 14, letterSpacing: 0);
  static const lg = TextStyle(fontFamily: 'Inter', fontSize: 16, height: 22 / 16, letterSpacing: 0);
  static const xl = TextStyle(fontFamily: 'Inter', fontSize: 18, height: 24 / 18, letterSpacing: 0);
  static const x2 = TextStyle(fontFamily: 'Inter', fontSize: 20, height: 26 / 20, letterSpacing: 0);
  static const x3 = TextStyle(fontFamily: 'Inter', fontSize: 24, height: 30 / 24, letterSpacing: 0);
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

/// The zhc: symbol as a single colour, for places too small for the full logo.
class ZLogo extends StatelessWidget {
  const ZLogo({super.key, this.height = 32, this.color});
  final double height;
  final Color? color;
  @override
  Widget build(BuildContext context) => SvgPicture.asset('assets/brand/symbol.svg',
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
    return Press(
      on: onTap != null,
      to: .98,
      child: DecoratedBox(
      decoration: BoxDecoration(color: color ?? c.card, borderRadius: BorderRadius.circular(radius), boxShadow: c.shadowSm),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? Padding(padding: padding, child: child) : InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      ),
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
      child: ZIcon(icon, size: (size * .46).roundToDouble(), color: fg ?? c.mark),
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
    if (plain && tone == 'info') fg = Theme.of(context).brightness == Brightness.dark ? fg : c.mark;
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

/// Pill button (buttonClass in core.jsx): rounded-full, 2px border, sm 44 / md 50 / lg 56 high.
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
      BtnVariant.soft => (c.tint, c.fg, c.line),
      BtnVariant.ghost => (Colors.transparent, c.fg, c.quiet), // a thin line, so it never reads as plain words,
      BtnVariant.danger => (c.dangerSolid, Colors.white, c.dangerSolid),
    };
    final h = size == 'sm' ? 44.0 : (size == 'lg' ? 56.0 : 50.0);
    final px = size == 'sm' ? 16.0 : (size == 'lg' ? 32.0 : 24.0);
    final fs = size == 'sm' ? 12.5 : (size == 'lg' ? 16.0 : 15.0);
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
      child: Press(
        on: !disabled,
        child: Material(
        color: bg,
        shape: StadiumBorder(side: BorderSide(color: border, width: variant == BtnVariant.ghost || variant == BtnVariant.soft ? 1 : 2)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: disabled ? null : onPressed,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: h, minWidth: block ? double.infinity : 0), // border-2 is painted inside, as with box-sizing
            child: Padding(padding: EdgeInsets.symmetric(horizontal: px), child: Center(widthFactor: 1, child: child)),
          ),
        ),
        ),
      ),
    );
  }
}

/// A small action beside a title or inside a card (`.btn-quiet` on the website): see-through with a thin line.
/// The pill is 36 high and the tap area 44.
class QuietButton extends StatelessWidget {
  const QuietButton(this.label, {super.key, required this.onTap, this.icon, this.trailing, this.color, this.busy = false, this.hint});
  final String label;
  final VoidCallback? onTap;
  final String? icon, trailing, hint;
  final Color? color; // for a dark card or a warning
  final bool busy;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context), fg = color ?? c.fg;
    return Semantics(
      button: true,
      hint: hint,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        excludeFromSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Material(
            color: Colors.transparent,
            shape: StadiumBorder(side: BorderSide(color: color == null ? c.quiet : fg.withValues(alpha: .4))),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (busy)
                      SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
                    else if (icon != null)
                      ZIcon(icon!, size: 15, color: fg),
                    if (busy || icon != null) const SizedBox(width: 6),
                    Flexible(child: Text(label, style: T.sm.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: fg))),
                    if (trailing != null) ...[const SizedBox(width: 6), ZIcon(trailing!, size: 14, color: fg)],
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Round icon button: a 44px white circle with a soft shadow ([filled]), or a bare icon.
class RoundButton extends StatelessWidget {
  const RoundButton(this.icon,
      {super.key, required this.label, this.onTap, this.badge = 0, this.size = 44, this.filled = false, this.primary = false, this.tint});
  final String icon, label;
  final Color? tint; // the icon's own colour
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
        // The shadow goes behind the circle: inside it, it would darken the white.
        child: Press(
          on: onTap != null,
          to: .9,
          child: DecoratedBox(
          decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: filled || primary ? c.shadowSm : null),
          child: Material(
          color: primary ? c.primary : (filled ? c.card : Colors.transparent),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: size,
              height: size,
              child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
                ZIcon(icon, size: 20, color: primary ? c.onPrimary : (onTap == null ? c.muted : tint ?? c.fg)),
                if (badge > 0) Positioned(top: 2, right: 0, child: Pop(key: ValueKey(badge), child: CountBubble(badge))),
              ]),
            ),
          ),
        ),
        ),
        ),
      ),
    );
  }
}

/// The six main screens: they show the menu button; every other page shows a back button.
const kMainPages = {'/admin', '/admin/jobs', '/admin/customers', '/admin/mail', '/admin/pricing', '/admin/money', '/admin/settings', '/admin/me'};

/// What the app frame gives every page header: the menu, search, handing over and the bell with its unread count.
class ShellBar extends InheritedWidget {
  const ShellBar({super.key, required this.onMenu, required this.onSearch, required this.onScan, required this.onBell, required this.unread, required super.child});
  final VoidCallback onMenu, onSearch, onScan, onBell;
  final int unread;
  static ShellBar? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ShellBar>();
  @override
  bool updateShouldNotify(ShellBar old) => old.unread != unread;
}

/// A person's picture. A picture they uploaded lives on our website behind the sign-in ("/api/avatar/…"), so it is
/// asked for with this session; a Google picture has a full address and never gets the session.
class PersonPhoto extends StatelessWidget {
  const PersonPhoto(this.src, {super.key, required this.size, required this.fallback});
  final String? src;
  final double size;
  final Widget fallback;
  @override
  Widget build(BuildContext context) {
    final s = src ?? '', ours = s.startsWith('/') && !s.startsWith('//');
    if (!ours && !s.startsWith('https://')) return fallback;
    final token = ours ? ApiScope.maybeRead(context)?.token : null;
    return Image.network(
      ours ? '$siteUrl$s' : s,
      headers: token == null ? null : {'authorization': 'Bearer $token'},
      width: size,
      height: size,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => fallback,
      frameBuilder: (_, child, frame, now) => frame == null && !now ? fallback : child,
    );
  }
}

class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.name, this.src, this.size = 36});
  final String name;
  final String? src;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return ClipOval(child: PersonPhoto(src, size: size, fallback: _initials(c)));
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

/// The top of every page (components/shell/PageHead.jsx): the menu button on the six main screens, otherwise back (a
/// cross once a step is finished), round buttons on the right, then the big title. [tools]: "search", "scan", "bell".
/// [action]: one or more [ZButton]s; those with an icon become round buttons on the top line, others sit by the title.
class PageHeader extends StatelessWidget {
  const PageHeader(
      {super.key, this.title = '', this.sub, this.back, this.action, this.actions = const [], this.tools = const [], this.close = false, this.onBack, this.subStyle});
  final String title;
  final String? sub;
  final bool? back; // null: a back button on every page that is not one of the main screens
  final Widget? action;
  final List<Widget> actions;
  final List<String> tools;
  final bool close;
  final VoidCallback? onBack;
  final TextStyle? subStyle;

  static Widget? _round(Widget w) => switch (w) {
        RoundButton() => w,
        ZButton(icon: final String icon) => RoundButton(icon,
            label: w.label, onTap: w.onPressed, primary: w.variant == BtnVariant.primary, filled: w.variant != BtnVariant.primary),
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final bar = ShellBar.of(context);
    final route = ModalRoute.of(context);
    final path = Uri.tryParse(route?.settings.name ?? '')?.path ?? '';
    final canBack = onBack != null || (back ?? ((route?.canPop ?? false) && !kMainPages.contains(path)));
    final given = [?action, ...actions];
    final right = <Widget>[
      if (bar != null)
        for (final t in tools)
          switch (t) {
            'search' => RoundButton('search', label: 'Search', filled: true, onTap: bar.onSearch),
            'scan' => RoundButton('qr', label: 'Hand over a job', filled: true, onTap: bar.onScan),
            _ => RoundButton('bell', label: 'Notifications', filled: true, onTap: bar.onBell, badge: bar.unread),
          },
      for (final w in given) ?_round(w),
    ];
    final beside = [for (final w in given) if (_round(w) == null) w];
    final Widget? left = canBack
        ? RoundButton(close ? 'close' : 'left',
            label: close ? 'Close' : 'Back', filled: true, onTap: onBack ?? () => Navigator.of(context).maybePop())
        : bar != null
            ? RoundButton('menu', label: 'Menu', filled: true, onTap: bar.onMenu)
            : null;
    return Padding(
      padding: EdgeInsets.only(bottom: title.isEmpty ? 0 : 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (left != null || right.isNotEmpty)
          Row(children: [
            ?left,
            const Spacer(),
            for (var i = 0; i < right.length; i++) ...[if (i > 0) const SizedBox(width: 10), right[i]],
          ]),
        if (title.isNotEmpty) ...[
          const SizedBox(height: 16),
          Rise(dy: 10, child: Semantics(header: true, child: Padding(padding: const EdgeInsets.only(left: 2), child: Text(title, style: T.title.copyWith(color: c.fg))))),
          if (sub != null && sub!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Rise(order: 1, dy: 10, child: Padding(padding: const EdgeInsets.only(left: 2), child: Text(sub!, style: subStyle ?? T.base.copyWith(color: c.muted)))),
          ],
          for (final w in beside) Padding(padding: const EdgeInsets.only(top: 12), child: w),
        ],
      ]),
    );
  }
}

/// Segmented switch (lens tabs): a row of pill chips, the selected one charcoal, each with an optional count.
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

/// One pill chip (44px): white, or charcoal when selected; an optional count bubble after the label.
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
      child: Press(
        to: .95,
        child: AnimatedContainer(
        duration: Motion.of(context, 220),
        curve: Curves.easeOut,
        decoration: BoxDecoration(color: on ? c.chipOn : c.card, borderRadius: BorderRadius.circular(999)),
        child: Material(
        type: MaterialType.transparency,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 18),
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
  void _show({bool moving = false}) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final pos = Scrollable.maybeOf(context, axis: Axis.horizontal)?.position;
        final ro = context.findRenderObject();
        if (pos == null || ro == null) return;
        final d = moving ? Motion.of(context, 260) : Duration.zero;
        final from = pos.pixels;
        // Only one of the two edges can be cut off, so only one of these moves it.
        pos.ensureVisible(ro, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd, duration: d, curve: Motion.arrive);
        if (pos.pixels == from && !pos.isScrollingNotifier.value) {
          pos.ensureVisible(ro, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart, duration: d, curve: Motion.arrive);
        }
      });

  @override
  void initState() {
    super.initState();
    if (widget.active) _show();
  }

  @override
  void didUpdateWidget(_KeepVisible old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _show(moving: true);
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
            QuietButton(action!, onTap: onAction),
        ]),
      ),
    );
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

/// --c-primary of each division's world (app/tokens.css), light and dark.
Color worldPrimary(String? division, bool dark) => switch (division) {
      'prints' => const Color(0xFF007C92),
      'multimedia' => dark ? const Color(0xFFDDB06A) : const Color(0xFF183630),
      'apparel' => dark ? const Color(0xFFB89A7D) : const Color(0xFF2F455C),
      'aid' => dark ? const Color(0xFF96BF8A) : const Color(0xFF00412E),
      _ => dark ? Z.dMark : Z.mark,
    };

/// --c-link of each division's world (app/tokens.css), light and dark.
Color worldLink(String? division, bool dark) => switch (division) {
      'prints' => dark ? const Color(0xFF7FD3E0) : const Color(0xFF007085),
      'multimedia' => dark ? const Color(0xFFC3CFBC) : const Color(0xFF486055),
      'apparel' => dark ? const Color(0xFFBA9D80) : const Color(0xFF2F455C),
      'aid' => dark ? const Color(0xFF96BF8A) : const Color(0xFF457B59),
      _ => dark ? Z.dMark : Z.mark,
    };

/// `data-world`: a division's own colours (app/tokens.css) for everything inside.
class World extends InheritedWidget {
  const World({super.key, required this.division, required super.child});
  final String? division;
  @override
  bool updateShouldNotify(World old) => old.division != division;
}

const _worlds = <String, Map<String, int>>{
  'prints-light': {'page': 0xFFFFFFFF, 'card': 0xFFFFFFFF, 'panel': 0xFFEAFDFF, 'tint': 0xFFF2FEFF, 'fg': 0xFF003A4F, 'muted': 0xFF33616F, 'line': 0xFFD3E3E6, 'link': 0xFF007085, 'primary': 0xFF007C92, 'onPrimary': 0xFFFFFFFF, 'mark': 0xFF007C92, 'band': 0xFF003A4F, 'onBand': 0xFFFFFFFF},
  'prints-dark': {'page': 0xFF00202C, 'card': 0xFF042D3C, 'panel': 0xFF0E3A4A, 'tint': 0xFF0E3A4A, 'fg': 0xFFFFFFFF, 'muted': 0xFFB0C4CA, 'line': 0xFF2A4F5C, 'link': 0xFF7FD3E0, 'primary': 0xFF007C92, 'onPrimary': 0xFFFFFFFF, 'mark': 0xFF007C92, 'band': 0xFF042D3C, 'onBand': 0xFFFFFFFF},
  'multimedia-light': {'page': 0xFFF8F4EC, 'card': 0xFFFFFFFF, 'panel': 0xFFECEFE6, 'tint': 0xFFF1F1E8, 'fg': 0xFF183630, 'muted': 0xFF3D544C, 'line': 0xFFD5DACB, 'link': 0xFF486055, 'primary': 0xFF183630, 'onPrimary': 0xFFDDB06A, 'mark': 0xFF183630, 'band': 0xFF183630, 'onBand': 0xFFF8F4EC},
  'multimedia-dark': {'page': 0xFF0C1B18, 'card': 0xFF192623, 'panel': 0xFF24302B, 'tint': 0xFF24302B, 'fg': 0xFFF8F4EC, 'muted': 0xFFADB5A6, 'line': 0xFF333D38, 'link': 0xFFC3CFBC, 'primary': 0xFFDDB06A, 'onPrimary': 0xFF183630, 'mark': 0xFFDDB06A, 'band': 0xFF192623, 'onBand': 0xFFF8F4EC},
  'apparel-light': {'page': 0xFFF8F8F8, 'card': 0xFFFFFFFF, 'panel': 0xFFECE8E4, 'tint': 0xFFF0EEEB, 'fg': 0xFF2F455C, 'muted': 0xFF536578, 'line': 0xFFD8DBDF, 'link': 0xFF2F455C, 'primary': 0xFF2F455C, 'onPrimary': 0xFFF8F8F8, 'mark': 0xFF2F455C, 'band': 0xFF2F455C, 'onBand': 0xFFF8F8F8},
  'apparel-dark': {'page': 0xFF18222E, 'card': 0xFF252F3A, 'panel': 0xFF313A44, 'tint': 0xFF313A44, 'fg': 0xFFF8F8F8, 'muted': 0xFFB5B8BB, 'line': 0xFF404952, 'link': 0xFFBA9D80, 'primary': 0xFFB89A7D, 'onPrimary': 0xFF18222E, 'mark': 0xFFB89A7D, 'band': 0xFF252F3A, 'onBand': 0xFFF8F8F8},
  'aid-light': {'page': 0xFFFFFFFF, 'card': 0xFFFFFFFF, 'panel': 0xFFF5F6F3, 'tint': 0xFFF8F9F7, 'fg': 0xFF00412E, 'muted': 0xFF2E6354, 'line': 0xFFD6E1DE, 'link': 0xFF457B59, 'primary': 0xFF00412E, 'onPrimary': 0xFFFFFFFF, 'mark': 0xFF00412E, 'band': 0xFF00412E, 'onBand': 0xFFFFFFFF},
  'aid-dark': {'page': 0xFF002017, 'card': 0xFF0F2D25, 'panel': 0xFF1C3931, 'tint': 0xFF1C3931, 'fg': 0xFFFFFFFF, 'muted': 0xFFB2BCB9, 'line': 0xFF2E4841, 'link': 0xFF96BF8A, 'primary': 0xFF96BF8A, 'onPrimary': 0xFF00412E, 'mark': 0xFF96BF8A, 'band': 0xFF0F2D25, 'onBand': 0xFFFFFFFF},
};
