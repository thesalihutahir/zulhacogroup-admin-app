// The work-screen lists (components/ui/rows.jsx, approved 27 Dec 2026): one white card, a line between rows.
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart' show Z;
import '../core/format.dart';
import '../core/sound.dart';
import 'kit.dart';
import 'motion.dart';

/// White card of rows. Children: [Item].
class Items extends StatelessWidget {
  const Items({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return ZCard(
      padding: const EdgeInsets.all(6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) Divider(height: 1, thickness: 1, color: c.line.withValues(alpha: .6)),
          Rise(order: i, step: 35, dy: 8, child: children[i]),
        ],
      ]),
    );
  }
}

/// One row: icon, title, one line under it, and a figure or a status on the right.
class Item extends StatelessWidget {
  const Item(
      {super.key,
      this.icon,
      this.tone,
      required this.title,
      this.sub,
      this.subSpan,
      this.value,
      this.unit,
      this.status,
      this.statusTone = 'neutral',
      this.trail,
      this.compact = false,
      this.onTap});
  final bool compact; // a lower plain row, for a list of switches
  final String? icon, tone, sub, value, status;
  final String? unit; // a few small words under the value: "a sq ft"
  final String title, statusTone;
  final InlineSpan? subSpan;
  final Widget? trail;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final t = (tone ?? '').isEmpty ? null : toneColorsOf(context, tone);
    final small = T.sm.copyWith(fontSize: 13, height: 1.375, color: c.muted);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap == null
          ? null
          : () {
              Sound.play('tap');
              onTap!();
            },
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: compact ? 48 : 66),
        child: Padding(
          padding: compact ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8) : const EdgeInsets.all(12),
          child: Row(children: [
            if (icon != null) ...[IconCircle(icon!, size: 42, bg: t?.$1, fg: t?.$2), const SizedBox(width: 12)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: T.base.copyWith(fontSize: 15, height: 1.3, fontWeight: FontWeight.w600, letterSpacing: -.15, color: c.fg)),
                if (subSpan != null)
                  Text.rich(subSpan!, maxLines: 2, overflow: TextOverflow.ellipsis, style: small)
                else if ((sub ?? '').isNotEmpty)
                  Text(sub!, maxLines: 2, overflow: TextOverflow.ellipsis, style: small),
              ]),
            ),
            if (value != null || (status ?? '').isNotEmpty) ...[
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .42), // big text shrinks to fit
                child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                  if (value != null)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(value!, style: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w600, fontFeatures: T.tabular, color: c.fg)),
                    ),
                  if ((unit ?? '').isNotEmpty) Text(unit!, style: small),
                  if ((status ?? '').isNotEmpty)
                    Padding(
                      padding: EdgeInsets.only(top: value != null ? 2 : 0),
                      child: FittedBox(fit: BoxFit.scaleDown, child: StatusPill(status!, tone: statusTone)),
                    ),
                ]),
              ),
            ],
            if (trail != null) ...[const SizedBox(width: 12), trail!],
            if (onTap != null && value == null && (status ?? '').isEmpty && trail == null) ...[
              const SizedBox(width: 8),
              ZIcon('right', size: 16, color: c.muted),
            ],
          ]),
        ),
      ),
    );
  }
}

/// One job as a row (Home, Jobs, a customer's page). [who]: show the customer. [owed]: what is left to pay, not the total.
class JobItem extends StatelessWidget {
  const JobItem(this.r, {super.key, this.who = true, this.owed = false, required this.onTap});
  final Map r;
  final bool who, owed;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final open = r['step'] != 'done' && r['step'] != 'stopped', late = r['late'] == true;
    final label = '${r['dueLabel'] ?? ''}', due = label.isEmpty || !open ? '' : (late ? 'late, $label' : 'due $label');
    final what = '${r['what'] ?? ''}'.isEmpty ? '${r['ref'] ?? ''}' : '${r['what']}';
    return Item(
      icon: '${r['icon'] ?? 'briefcase'}',
      title: who ? '${r['name']}' : what,
      subSpan: TextSpan(children: [
        TextSpan(text: who ? what : '${r['ref'] ?? ''}'),
        if (due.isNotEmpty) ...[
          const TextSpan(text: ', '),
          TextSpan(text: due, style: late ? TextStyle(fontWeight: FontWeight.w500, color: toneColorsOf(context, 'danger').$2) : null),
        ],
      ]),
      value: owed ? naira(r['owed'] as num?) : (r['total'] == null ? 'No price yet' : naira(r['total'] as num?)),
      status: '${r['stepLabel'] ?? ''}',
      statusTone: '${r['tone'] ?? 'neutral'}',
      onTap: onTap,
    );
  }
}

/// "Needs you" and other headings between lists, with an optional link on the right.
class Head extends StatelessWidget {
  const Head(this.title, {super.key, this.link, this.onLink, this.top = 22});
  final String title;
  final String? link;
  final VoidCallback? onLink;
  final double top;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(4, top, 4, 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Expanded(child: Semantics(header: true, child: Text(title, style: T.section.copyWith(color: c.fg)))),
        if (link != null)
          Semantics(
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onLink,
              child: Padding(
                padding: const EdgeInsets.only(left: 24),
                child: Text(link!, style: T.sm.copyWith(fontSize: 13, fontWeight: FontWeight.w500, color: c.muted)),
              ),
            ),
          ),
      ]),
    );
  }
}

/// ₦2,275,850.00 with the kobo quieter.
class Money extends StatelessWidget {
  const Money(this.value, {super.key, this.size = 40, this.color, this.reads});
  final num? reads; // the figure read aloud while this one is still counting up
  final num? value;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final v = value ?? 0, fg = color ?? C.of(context).fg;
    final kobo = (v.abs() * 100).round();
    final style = T.figure.copyWith(fontSize: size, letterSpacing: -.04 * size, color: fg);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text.rich(semanticsLabel: reads == null ? null : naira(reads), TextSpan(style: style, children: [
        TextSpan(text: '${v < 0 ? '−' : ''}${naira(kobo ~/ 100)}'),
        TextSpan(
            text: '.${'${kobo % 100}'.padLeft(2, '0')}',
            style: TextStyle(fontSize: size * .55, letterSpacing: -.02 * size, fontWeight: FontWeight.w600, color: fg.withValues(alpha: .5))),
      ])),
    );
  }
}

/// The charcoal card at the top of Home, Money and a customer.
class HeroCard extends StatelessWidget {
  const HeroCard({super.key, required this.label, required this.amount, this.note, this.onTap, this.buttons = const [], this.child, this.warn, this.blank = false});
  final String? warn; // amber words under the amount: the money is low
  final bool blank; // the figure is not known: only the words
  final Widget? child; // under the amount, in place of a note
  final String? label, note;
  final num? amount;
  final VoidCallback? onTap;
  final List<Widget> buttons;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final small = T.sm.copyWith(fontSize: 13, color: c.onHeroSoft);
    return ZCard(
      radius: 28,
      color: c.hero,
      padding: const EdgeInsets.all(20),
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (label != null) ...[
          Text(label!, style: small),
          const SizedBox(height: 6),
          if (!blank) CountTo((amount ?? 0).toDouble(), builder: (_, v) => Money(v, color: c.onHero, reads: amount ?? 0)),
        ],
        if (warn != null)
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(color: Z.warningSolid, borderRadius: BorderRadius.circular(20)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const ZIcon('alert', size: 16, color: Z.warningOn),
                const SizedBox(width: 6),
                Flexible(child: Text(warn!, style: T.sm.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: Z.warningOn))),
              ]),
            ),
          ),
        if (note != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(note!, style: small)),
        ?child,
        if (buttons.isNotEmpty) ...[
          if (label != null) const SizedBox(height: 18),
          Row(children: [
            for (var i = 0; i < buttons.length; i++) ...[if (i > 0) const SizedBox(width: 10), Expanded(child: buttons[i])],
          ]),
        ],
      ]),
    );
  }
}

/// A 46px button on the charcoal card: white for the main one, see-through for the other.
class HeroButton extends StatelessWidget {
  const HeroButton(this.label, {super.key, this.icon, required this.onTap, this.main = false});
  final String label;
  final String? icon;
  final VoidCallback onTap;
  final bool main;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final bg = main ? (c.dark ? c.primary : c.onHero) : c.onHero.withValues(alpha: .12);
    final fg = main ? (c.dark ? c.onPrimary : c.hero) : c.onHero;
    return Press(
      child: Material(
      color: bg,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 46,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icon != null) ...[ZIcon(icon!, size: 18, color: fg), const SizedBox(width: 8)],
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: T.base.copyWith(fontWeight: FontWeight.w600, color: fg))),
          ]),
        ),
      ),
      ),
    );
  }
}

/// A quiet line with an icon, under a card.
class Hint extends StatelessWidget {
  const Hint(this.text, {super.key, this.icon = 'info'});
  final String text, icon;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: ZIcon(icon, size: 18, color: c.fg)),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: T.base.copyWith(fontSize: 13.5, height: 1.4, color: c.muted))),
      ]),
    );
  }
}

/// The one or two buttons that stay at the bottom of a working screen.
class FootBar extends StatelessWidget {
  const FootBar(this.buttons, {super.key, this.after = const []});
  final List<Widget> buttons, after; // [after]: round buttons, no wider than they are
  static bool _long(Widget b) => b is ZButton && b.label.length > 14; // more room for long words
  @override
  Widget build(BuildContext context) => ColoredBox(
        color: C.of(context).canvas,
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 24),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Row(children: [
              for (var i = 0; i < buttons.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(flex: _long(buttons[i]) ? 3 : 2, child: buttons[i]),
              ],
              for (final w in after) ...[const SizedBox(width: 10), w],
            ]),
          ),
        ),
      );
}
