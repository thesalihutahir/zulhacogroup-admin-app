// Forms, sheets and lists from the website (components/ui/forms.jsx, overlay.jsx, core.jsx DataTable, admin/Board.jsx),
// drawn the way a phone shows them.
import 'package:material_ui/material_ui.dart';

import 'kit.dart';

/// `.input`: min-h 48, rounded-lg (8), 1px line border, card fill, 16px text, link border when focused.
InputDecoration zInputDecoration(BuildContext context, {String? hint, Widget? prefix}) {
  final c = C.of(context);
  OutlineInputBorder b(Color col, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: col, width: w));
  return InputDecoration(
    hintText: hint,
    hintStyle: T.base.copyWith(fontSize: 16, color: c.muted.withValues(alpha: .7)),
    filled: true,
    fillColor: c.card,
    isDense: true,
    constraints: const BoxConstraints(minHeight: 48),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
    prefixIcon: prefix,
    prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 40),
    border: b(c.line),
    enabledBorder: b(c.line),
    focusedBorder: b(c.link, 1.5),
    errorBorder: b(toneColorsOf(context, 'danger').$2),
    focusedErrorBorder: b(toneColorsOf(context, 'danger').$2, 1.5),
  );
}

/// Label above a control (`.field-label`: text-sm muted, mb-1), with an optional hint or error below.
class Field extends StatelessWidget {
  const Field({super.key, this.label, required this.child, this.hint, this.error, this.required = false});
  final String? label, hint, error;
  final bool required;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final danger = toneColorsOf(context, 'danger').$2;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (label != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: label),
            if (required) TextSpan(text: ' *', style: TextStyle(color: danger)),
          ]), style: T.sm.copyWith(color: c.muted)),
        ),
      child,
      if ((error ?? hint) != null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text((error ?? hint)!, style: T.sm.copyWith(color: error != null ? danger : c.muted)),
        ),
    ]);
  }
}

class ZInput extends StatelessWidget {
  const ZInput(
      {super.key, this.controller, this.hint, this.onChanged, this.keyboard, this.lines = 1, this.autofocus = false, this.enabled = true});
  final TextEditingController? controller;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final TextInputType? keyboard;
  final int lines;
  final bool autofocus, enabled;
  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        onChanged: onChanged,
        keyboardType: lines > 1 ? TextInputType.multiline : keyboard,
        minLines: lines,
        maxLines: lines == 1 ? 1 : lines + 4,
        autofocus: autofocus,
        enabled: enabled,
        style: T.base.copyWith(fontSize: 16, color: C.of(context).fg),
        decoration: zInputDecoration(context, hint: hint),
      );
}

/// SearchInput: the input with a muted search icon inside on the left.
class ZSearchField extends StatelessWidget {
  const ZSearchField({super.key, required this.onChanged, this.hint = 'Search', this.controller});
  final ValueChanged<String> onChanged;
  final String hint;
  final TextEditingController? controller;
  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        style: T.base.copyWith(fontSize: 16, color: C.of(context).fg),
        decoration: zInputDecoration(context,
            hint: hint,
            prefix: Padding(padding: const EdgeInsets.only(left: 12, right: 8), child: ZIcon('search', size: 18, color: C.of(context).muted))),
      );
}

typedef Opt = ({String value, String label});

List<Opt> optsFrom(dynamic list) => [
      for (final o in List<Map>.from(list ?? const [])) (value: '${o['value'] ?? ''}', label: '${o['label'] ?? ''}'),
    ];

/// Select: looks like the input with a down arrow; on a phone it opens a bottom sheet list (Popover sheetOnPhone).
class ZSelect extends StatelessWidget {
  const ZSelect({super.key, required this.value, required this.options, required this.onChanged, this.placeholder = 'Select…', this.title});
  final String value;
  final List<Opt> options;
  final ValueChanged<String> onChanged;
  final String placeholder;
  final String? title;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final sel = options.where((o) => o.value == value).firstOrNull;
    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: c.line)),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () async {
          final v = await pickOption(context, title: title ?? placeholder, options: options, value: value);
          if (v != null) onChanged(v);
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Expanded(
                child: Text(sel?.label ?? placeholder,
                    overflow: TextOverflow.ellipsis,
                    style: T.base.copyWith(fontSize: 16, color: sel == null ? c.muted.withValues(alpha: .7) : c.fg)),
              ),
              const SizedBox(width: 8),
              ZIcon('down', size: 18, color: c.muted),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The phone sheet of overlay.jsx Modal: rounded-t-3xl, grab handle, title (text-xl), close, scrolling body, footer.
Future<R?> showZSheet<R>(BuildContext context,
    {required String title, required Widget Function(BuildContext) body, List<Widget> Function(BuildContext)? footer}) {
  return showModalBottomSheet<R>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: C.of(context).card,
    barrierColor: const Color(0xFF0C1D32).withValues(alpha: .6),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .9),
    builder: (ctx) {
      final c = C.of(ctx);
      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(
            child: Container(
                margin: const EdgeInsets.only(top: 8),
                width: 40,
                height: 6,
                decoration: BoxDecoration(color: c.line, borderRadius: BorderRadius.circular(999))),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 12, 8),
            child: Row(children: [
              Expanded(child: Text(title, style: T.xl.copyWith(fontWeight: FontWeight.w600, color: c.fg))),
              RoundButton('close', label: 'Close', onTap: () => Navigator.of(ctx).pop()),
            ]),
          ),
          Flexible(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 16), child: body(ctx))),
          if (footer != null)
            Container(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
              child: SafeArea(
                top: false,
                child: Wrap(alignment: WrapAlignment.end, spacing: 12, runSpacing: 12, children: footer(ctx)),
              ),
            )
          else
            const SafeArea(top: false, child: SizedBox(height: 8)),
        ]),
      );
    },
  );
}

/// Listbox in a sheet: 44px rows, rounded-lg, the chosen one in link colour with a tick.
Future<String?> pickOption(BuildContext context, {required String title, required List<Opt> options, String? value}) =>
    showZSheet<String>(context, title: title, body: (ctx) {
      final c = C.of(ctx);
      return Column(children: [
        for (final o in options)
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => Navigator.of(ctx).pop(o.value),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(color: o.value == value ? c.panel : null, borderRadius: BorderRadius.circular(8)),
              child: Row(children: [
                Expanded(child: Text(o.label, style: T.sm.copyWith(color: o.value == value ? c.link : c.fg))),
                if (o.value == value) ZIcon('check', size: 16, color: c.link),
              ]),
            ),
          ),
      ]);
    });

/// DropdownMenu on a phone: a sheet of 44px actions with icons; danger ones in red.
typedef MenuItem = ({String label, String? icon, bool danger, VoidCallback? onTap});

Future<void> showMenuSheet(BuildContext context, {required String title, required List<MenuItem?> items}) =>
    showZSheet<void>(context, title: title, body: (ctx) {
      final c = C.of(ctx);
      final danger = toneColorsOf(ctx, 'danger').$2;
      return Column(children: [
        for (final i in items)
          if (i == null)
            Divider(height: 9, color: c.line)
          else
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                Navigator.of(ctx).pop();
                i.onTap?.call();
              },
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  if (i.icon != null) ...[ZIcon(i.icon!, size: 18, color: i.danger ? danger : c.fg), const SizedBox(width: 12)],
                  Expanded(child: Text(i.label, style: T.sm.copyWith(color: i.danger ? danger : c.fg))),
                ]),
              ),
            ),
      ]);
    });

/// One column of a DataTable. `cell` draws the value; the first column is the card's heading on phones.
typedef Col<R> = ({String label, Widget Function(R row) cell});

/// DataTable on a phone: one card per row (rounded-row, p-4, shadow-sm), first column on top (text-base, mb-2),
/// then "label ... value" lines (text-sm, py-1, label muted, value right-aligned). 12px between cards.
class DataCards<R> extends StatelessWidget {
  const DataCards({super.key, required this.columns, required this.rows, this.empty, this.onTap});
  final List<Col<R>> columns;
  final List<R> rows;
  final Widget? empty;
  final void Function(R row)? onTap;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    if (rows.isEmpty) return empty ?? const EmptyState(title: 'Nothing here yet');
    return Column(children: [
      for (var k = 0; k < rows.length; k++) ...[
        if (k > 0) const SizedBox(height: 12),
        ZCard(
          radius: 16,
          padding: const EdgeInsets.all(16),
          onTap: onTap == null ? null : () => onTap!(rows[k]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < columns.length; i++)
              if (i == 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: DefaultTextStyle.merge(style: T.base.copyWith(color: c.fg), child: columns[0].cell(rows[k])),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(columns[i].label, style: T.sm.copyWith(color: c.muted)),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: DefaultTextStyle.merge(
                            textAlign: TextAlign.right, style: T.sm.copyWith(color: c.fg), child: columns[i].cell(rows[k])),
                      ),
                    ),
                  ]),
                ),
          ]),
        ),
      ],
    ]);
  }
}

/// Text with a smaller muted line under it (`<span class="block text-xs text-muted">`).
class TwoLine extends StatelessWidget {
  const TwoLine(this.top, this.bottom, {super.key, this.end = true, this.badge});
  final String top, bottom;
  final bool end;
  final Widget? badge;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Column(crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (badge == null)
        Text(top)
      else
        Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [Text(top), badge!]),
      if (bottom.isNotEmpty) Text(bottom, style: T.xs.copyWith(color: c.muted)),
    ]);
  }
}

/// Underlined link text (`className="underline"`).
class LinkText extends StatelessWidget {
  const LinkText(this.text, {super.key, this.onTap});
  final String text;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Text(text, style: const TextStyle(decoration: TextDecoration.underline)),
      );
}

/// Kanban board (Board.jsx): 260px columns on bg-panel/60, rounded-3xl, label and count, cards with a Move menu.
typedef BoardItem = ({String id, String col, String title, String subtitle, ({String tone, String text})? badge});

class ZBoard extends StatelessWidget {
  const ZBoard({super.key, required this.columns, required this.items, required this.onMove, required this.onOpen});
  final List<Opt> columns;
  final List<BoardItem> items;
  final void Function(BoardItem item, String to) onMove;
  final void Function(BoardItem item) onOpen;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final col in columns) ...[
          Container(
            width: 260,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: c.panel.withValues(alpha: c.dark ? .6 : 1), borderRadius: BorderRadius.circular(24)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                child: Row(children: [
                  Expanded(child: Text(col.label, style: T.sm.copyWith(color: c.fg))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(999)),
                    child: Text('${items.where((i) => i.col == col.value).length}', style: T.xs.copyWith(color: c.muted)),
                  ),
                ]),
              ),
              for (final i in items.where((i) => i.col == col.value))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    decoration: BoxDecoration(
                        color: c.card,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: c.line),
                        boxShadow: c.shadowSm),
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => onOpen(i),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(i.title, overflow: TextOverflow.ellipsis, style: T.sm.copyWith(color: c.fg)),
                              Text(i.subtitle, overflow: TextOverflow.ellipsis, style: T.xs.copyWith(color: c.muted)),
                            ]),
                          ),
                        ),
                        InkResponse(
                          radius: 18,
                          onTap: () => showMenuSheet(context, title: i.title, items: [
                            (label: 'Open', icon: 'eye', danger: false, onTap: () => onOpen(i)),
                            null,
                            for (final x in columns.where((x) => x.value != col.value))
                              (label: 'Move to ${x.label}', icon: null, danger: false, onTap: () => onMove(i, x.value)),
                          ]),
                          child: SizedBox(width: 32, height: 32, child: Center(child: ZIcon('more', size: 18, color: c.muted))),
                        ),
                      ]),
                      if (i.badge != null) Padding(padding: const EdgeInsets.only(top: 8), child: StatusPill(i.badge!.text, tone: i.badge!.tone, dot: false)),
                    ]),
                  ),
                ),
              if (!items.any((i) => i.col == col.value))
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: c.line)),
                  child: Text('Empty', textAlign: TextAlign.center, style: T.xs.copyWith(color: c.muted)),
                ),
            ]),
          ),
          const SizedBox(width: 16),
        ],
      ]),
    );
  }
}

/// Switch (forms.jsx): 48x28 track, primary when on, line when off; 24px card knob with shadow-sm.
class ZSwitch extends StatelessWidget {
  const ZSwitch({super.key, required this.value, required this.onChanged, this.label});
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? label;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      toggled: value,
      label: label,
      child: InkWell(
        onTap: () => onChanged(!value),
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: EdgeInsets.zero,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 48,
              height: 28,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(color: value ? c.primary : c.line, borderRadius: BorderRadius.circular(999)),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(width: 24, height: 24, decoration: BoxDecoration(color: c.card, shape: BoxShape.circle, boxShadow: c.shadowSm)),
              ),
            ),
            if (label != null) ...[const SizedBox(width: 12), Text(label!, style: T.base.copyWith(color: c.fg))],
          ]),
        ),
      ),
    );
  }
}

/// Drawer (overlay.jsx) on a phone: full-width panel sliding in from the right, title row with close, scrolling body.
Future<void> showZDrawer(BuildContext context, {required String title, required Widget Function(BuildContext) body}) =>
    Navigator.of(context, rootNavigator: true).push(PageRouteBuilder(
      opaque: false,
      barrierColor: const Color(0xFF0C1D32).withValues(alpha: .6),
      barrierDismissible: true,
      transitionDuration: const Duration(milliseconds: 250),
      pageBuilder: (ctx, _, _) {
        final c = C.of(ctx);
        return Align(
          alignment: Alignment.centerRight,
          child: Material(
            color: c.card,
            child: SafeArea(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(24, 12, 12, 12),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
                  child: Row(children: [
                    Expanded(child: Text(title, style: T.xl.copyWith(fontWeight: FontWeight.w600, color: c.fg))),
                    RoundButton('close', label: 'Close', onTap: () => Navigator.of(ctx).pop()),
                  ]),
                ),
                Expanded(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(24, 16, 24, 16), child: body(ctx))),
              ]),
            ),
          ),
        );
      },
      transitionsBuilder: (_, a, _, child) => SlideTransition(
        position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: const Cubic(.22, 1, .36, 1))),
        child: child,
      ),
    ));

/// Checkbox (forms.jsx): 20px box, rounded-md, 2px line border; primary fill with a tick when checked.
class ZCheckbox extends StatelessWidget {
  const ZCheckbox({super.key, required this.value, required this.onChanged, this.label});
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? label;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      checked: value,
      label: label,
      child: InkWell(
        onTap: () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 28),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              margin: const EdgeInsets.only(top: 2),
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: value ? c.primary : c.card,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: value ? c.primary : c.line, width: 2),
              ),
              alignment: Alignment.center,
              child: value ? ZIcon('check', size: 14, color: c.onPrimary) : null,
            ),
            if (label != null) ...[
              const SizedBox(width: 12),
              Expanded(child: Text(label!, style: T.base.copyWith(color: c.fg))),
            ],
          ]),
        ),
      ),
    );
  }
}

/// FileDropzone on a phone: dashed rounded-3xl box with the upload icon, a label and a hint; tap to choose.
class ZDropzone extends StatelessWidget {
  const ZDropzone({super.key, required this.onTap, this.label = 'Drop files here or tap to choose', this.hint, this.disabled = false});
  final VoidCallback onTap;
  final String label;
  final String? hint;
  final bool disabled;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Opacity(
      opacity: disabled ? .5 : 1,
      child: InkWell(
        onTap: disabled ? null : onTap,
        borderRadius: BorderRadius.circular(24),
        child: CustomPaint(
          painter: _Dashed(c.line),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: Column(children: [
              ZIcon('upload', size: 28, color: c.link),
              const SizedBox(height: 8),
              Text(label, textAlign: TextAlign.center, style: T.base.copyWith(color: c.fg)),
              if (hint != null) ...[
                const SizedBox(height: 4),
                Text(hint!, textAlign: TextAlign.center, style: T.sm.copyWith(color: c.muted)),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class _Dashed extends CustomPainter {
  _Dashed(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(24)));
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 10) {
        canvas.drawPath(m.extractPath(d, d + 5), p);
      }
    }
  }

  @override
  bool shouldRepaint(_Dashed old) => old.color != color;
}

/// A white card (rounded-card, p-5, shadow-sm) with an h3 title: the website's section card.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.title, required this.children, this.big = false, this.gap = 8});
  final String title;
  final List<Widget> children;
  final bool big; // `!text-lg` titles on the action cards
  final double gap;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return ZCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title,
            style: T.lg.copyWith(fontWeight: FontWeight.w600, letterSpacing: big ? -0.35 : -0.24, height: big ? 22 / 16 : 1.1, color: c.fg)),
        SizedBox(height: gap),
        ...children,
      ]),
    );
  }
}
