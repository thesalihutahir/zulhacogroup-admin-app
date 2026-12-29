// Forms, sheets and lists from the website (components/ui/forms.jsx, overlay.jsx, core.jsx DataTable, admin/Board.jsx),
// drawn the way a phone shows them.
import '../core/format.dart';
import '../core/theme.dart';
import 'package:material_ui/material_ui.dart';

import 'kit.dart';
import 'motion.dart';

/// `.soft-fields` (globals.css, 27 Dec 2026): inside it, fields are filled with the tint, have no border and 16px
/// corners, and their labels are dark. Used by the work screens (New job, Take payment, Hand over, the price).
class SoftFields extends InheritedWidget {
  const SoftFields({super.key, required super.child});
  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SoftFields>() != null;
  @override
  bool updateShouldNotify(SoftFields old) => false;
}

/// The box a select or date picker sits in: like the inputs around it.
ShapeBorder _boxShape(BuildContext context) => RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(SoftFields.of(context) ? 16 : 8),
    side: SoftFields.of(context) ? BorderSide.none : BorderSide(color: C.of(context).line));
Color _boxFill(BuildContext context) => SoftFields.of(context) ? C.of(context).tint : C.of(context).card;
double _boxHeight(BuildContext context) => SoftFields.of(context) ? 52 : 48;
double _boxPad(BuildContext context) => SoftFields.of(context) ? 16 : 12;

/// `.input`: min-h 48, rounded-lg (8), 1px line border, card fill, 16px text, link border when focused.
InputDecoration zInputDecoration(BuildContext context, {String? hint, Widget? prefix}) {
  final c = C.of(context);
  final soft = SoftFields.of(context);
  OutlineInputBorder b(Color col, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(soft ? 16 : 8), borderSide: BorderSide(color: col, width: w));
  final rest = soft ? Colors.transparent : c.line;
  return InputDecoration(
    hintText: hint,
    hintStyle: T.base.copyWith(fontSize: 15, color: c.muted),
    filled: true,
    fillColor: soft ? c.tint : c.card,
    isDense: true,
    constraints: BoxConstraints(minHeight: soft ? 52 : 48),
    contentPadding: EdgeInsets.symmetric(horizontal: soft ? 16 : 12, vertical: soft ? 15 : 13),
    prefixIcon: prefix,
    prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 40),
    border: b(rest),
    enabledBorder: b(rest),
    disabledBorder: b(rest),
    focusedBorder: b(c.link, 1.5),
    errorBorder: b(toneColorsOf(context, 'danger').$2),
    focusedErrorBorder: b(toneColorsOf(context, 'danger').$2, 1.5),
  );
}

/// An amount box: the naira sign sits right before the figure, on the same line.
InputDecoration nairaDecoration(BuildContext context, TextStyle style, {String? hint}) => zInputDecoration(context,
        hint: hint,
        prefix: Padding(padding: const EdgeInsets.only(left: 16, top: 1.5), child: Text('₦', style: style)))
    .copyWith(prefixIconConstraints: const BoxConstraints());

/// Label above a control (`.field-label`: text-sm muted, mb-1), with an optional hint or error below.
class Field extends StatelessWidget {
  const Field({super.key, this.label, required this.child, this.hint, this.error, this.required = false, this.good = false});
  final String? label, hint, error;
  final bool good; // the hint is good news: green and bold
  final bool required;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final danger = toneColorsOf(context, 'danger').$2;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (label != null)
        Padding(
          padding: EdgeInsets.only(bottom: SoftFields.of(context) ? 6 : 4),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: label),
            if (required) TextSpan(text: ' *', style: TextStyle(color: danger)),
          ]), style: T.sm.copyWith(
              color: SoftFields.of(context) ? c.fg : c.muted,
              fontSize: SoftFields.of(context) ? 13 : null,
              fontWeight: SoftFields.of(context) ? FontWeight.w600 : null)),
        ),
      child,
      if ((error ?? hint) != null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text((error ?? hint)!,
              style: T.sm.copyWith(
                  color: error != null ? danger : (good ? toneColorsOf(context, 'success').$2 : c.muted), fontWeight: good && error == null ? FontWeight.w600 : null)),
        ),
    ]);
  }
}

class ZInput extends StatefulWidget {
  const ZInput(
      {super.key,
      this.controller,
      this.hint,
      this.onChanged,
      this.onSubmitted,
      this.keyboard,
      this.lines = 1,
      this.autofocus = false,
      this.enabled = true,
      this.caps = false,
      this.obscure = false,
      this.money = false,
      this.sign = false,
      this.autofill,
      this.action});
  final TextEditingController? controller;
  final String? hint;
  final ValueChanged<String>? onChanged, onSubmitted;
  final bool caps; // autoCapitalize="characters"
  final bool obscure; // type="password": hidden, with an eye button to look at what was typed
  final bool money; // a naira amount: commas while typing, two kobo digits; read it with moneyOf()
  final bool sign; // ₦ in front, inside the box (the caller rebuilds as the text changes)
  final Iterable<String>? autofill; // autoComplete
  final TextInputAction? action;
  final TextInputType? keyboard;
  final int lines;
  final bool autofocus, enabled;
  @override
  State<ZInput> createState() => _ZInputState();
}

class _ZInputState extends State<ZInput> {
  bool _shown = false; // the password is on show
  FocusNode? _focus; // money boxes only

  @override
  void initState() {
    super.initState();
    if (!widget.money) return;
    _focus = FocusNode()..addListener(_tidy);
    _watch(widget.controller);
  }

  void _watch(TextEditingController? t) {
    t?.addListener(_tidy);
    _tidy();
  }

  /// Text that nobody is typing (a saved amount, a price from the list, a box just left) gets its commas and kobo.
  void _tidy() {
    final t = widget.controller;
    if (t == null || (_focus?.hasFocus ?? false)) return;
    final text = moneyTidy(t.text);
    if (text != t.text) t.text = text;
  }

  @override
  void didUpdateWidget(ZInput old) {
    super.didUpdateWidget(old);
    if (_focus == null || old.controller == widget.controller) return;
    old.controller?.removeListener(_tidy);
    _watch(widget.controller);
  }

  @override
  void dispose() {
    if (_focus != null) widget.controller?.removeListener(_tidy);
    _focus?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget, c = C.of(context);
    // Not before words, such as "If you know it".
    final sign = w.sign && ((w.controller?.text ?? '').isNotEmpty || RegExp(r'^\d').hasMatch(w.hint ?? '0'));
    final look = sign
        ? nairaDecoration(context, T.base.copyWith(fontSize: 16, color: (w.controller?.text ?? '').isEmpty ? c.muted : c.fg), hint: w.hint)
        : zInputDecoration(context, hint: w.hint);
    return TextField(
      controller: w.controller,
      focusNode: _focus,
      inputFormatters: w.money ? const [MoneyTyping()] : null,
      onChanged: w.onChanged,
      onSubmitted: w.onSubmitted,
      textCapitalization: w.caps ? TextCapitalization.characters : TextCapitalization.none,
      obscureText: w.obscure && !_shown,
      autocorrect: !w.obscure,
      enableSuggestions: !w.obscure, // the keyboard never learns a password, even while it is on show
      autofillHints: w.autofill,
      textInputAction: w.action,
      keyboardType: w.lines > 1 ? TextInputType.multiline : (w.obscure && _shown ? TextInputType.visiblePassword : w.money ? const TextInputType.numberWithOptions(decimal: true) : w.keyboard),
      minLines: w.lines,
      maxLines: w.lines == 1 ? 1 : w.lines + 4,
      autofocus: w.autofocus,
      enabled: w.enabled,
      style: T.base.copyWith(fontSize: 16, color: c.fg),
      decoration: !w.obscure
          ? look
          : look.copyWith(
              suffixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              suffixIcon: Semantics(
                button: true,
                label: _shown ? 'Hide password' : 'Show password',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _shown = !_shown),
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: Motion.of(context, 160),
                        transitionBuilder: (child, a) => FadeTransition(
                            opacity: a, child: ScaleTransition(scale: Tween(begin: .7, end: 1.0).animate(a), child: child)),
                        child: ZIcon(_shown ? 'eye-off' : 'eye', key: ValueKey(_shown), size: 20, color: _shown ? c.fg : c.muted),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// SearchInput: the input with a muted search icon inside on the left.
class ZSearchField extends StatelessWidget {
  const ZSearchField({super.key, required this.onChanged, this.hint = 'Search', this.controller, this.pill = false, this.onSubmitted, this.autofocus = false});
  final bool pill; // `.search-pill`: a white pill with a soft shadow
  final bool autofocus;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final String hint;
  final TextEditingController? controller;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final d = zInputDecoration(context,
        hint: hint, prefix: Padding(padding: EdgeInsets.only(left: pill ? 18 : 12, right: 8), child: ZIcon('search', size: 18, color: c.muted)));
    OutlineInputBorder b(Color col, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide(color: col, width: w));
    final field = TextField(
      controller: controller,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      autofocus: autofocus,
      textInputAction: TextInputAction.search,
      style: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w500, color: c.fg),
      decoration: pill
          ? d.copyWith(border: b(Colors.transparent), enabledBorder: b(Colors.transparent), focusedBorder: b(c.link, 1.5))
          : d,
    );
    return pill ? DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), boxShadow: c.shadowSm), child: field) : field;
  }
}

typedef Opt = ({String value, String label});

List<Opt> optsFrom(dynamic list) => [
      for (final o in List<Map>.from(list ?? const [])) (value: '${o['value'] ?? ''}', label: '${o['label'] ?? ''}'),
    ];

/// Select: looks like the input with a down arrow; on a phone it opens a bottom sheet list (Popover sheetOnPhone).
class ZSelect extends StatelessWidget {
  const ZSelect(
      {super.key,
      required this.value,
      required this.options,
      required this.onChanged,
      this.placeholder = 'Select…',
      this.title,
      this.enabled = true,
      this.hints = const {},
      this.icons = const {},
      this.search = false});
  final Map<String, String> icons; // an icon before a choice, also in the box
  final bool search; // a long list: a search box above it
  final String value;
  final List<Opt> options;
  final Map<String, String> hints; // option hint lines (`hint` in the website's options)
  final ValueChanged<String> onChanged;
  final String placeholder;
  final String? title;
  final bool enabled; // `disabled`: the box stays as it is but does not open
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final sel = options.where((o) => o.value == value).firstOrNull;
    return Material(
      color: _boxFill(context),
      shape: _boxShape(context),
      child: InkWell(
        borderRadius: BorderRadius.circular(SoftFields.of(context) ? 16 : 8),
        onTap: !enabled
            ? null
            : () async {
                final v = await pickOption(context, title: title ?? placeholder, options: options, value: value, hints: hints, icons: icons, search: search);
                if (v != null) onChanged(v);
              },
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: _boxHeight(context)),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: _boxPad(context)),
            child: Row(children: [
              if (icons[value] != null) ...[ZIcon(icons[value]!, size: 18, color: c.fg), const SizedBox(width: 10)],
              Expanded(
                child: Text(sel?.label ?? placeholder,
                    overflow: TextOverflow.ellipsis,
                    style: T.base.copyWith(fontSize: 15, fontWeight: sel == null ? null : FontWeight.w500, color: sel == null ? c.muted : c.fg)),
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
    {required String title, required Widget Function(BuildContext) body, List<Widget> Function(BuildContext)? footer, bool close = true}) {
  return showModalBottomSheet<R>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: C.of(context).card,
    barrierColor: Z.fg.withValues(alpha: .6),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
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
            padding: close ? const EdgeInsets.fromLTRB(20, 12, 12, 4) : const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: Row(children: [
              Expanded(child: Text(title, style: T.section.copyWith(fontSize: 22, height: 1.2, letterSpacing: -.6, color: c.fg))),
              if (close) RoundButton('close', label: 'Close', onTap: () => Navigator.of(ctx).pop()),
            ]),
          ),
          Flexible(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 16), child: body(ctx))),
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
Future<String?> pickOption(BuildContext context,
        {required String title,
        required List<Opt> options,
        String? value,
        Map<String, String> hints = const {},
        Map<String, String> icons = const {},
        bool search = false}) =>
    showZSheet<String>(context, title: title, body: (ctx) {
      Widget rows(List<Opt> l) => Column(children: [
            for (final o in l)
              _optionRow(ctx, o, o.value == value, hints[o.value], () => Navigator.of(ctx).pop(o.value), icon: icons[o.value]),
          ]);
      if (!search) return rows(options);
      var q = '';
      return StatefulBuilder(builder: (ctx, set) {
        final found = [for (final o in options) if ('${o.label} ${hints[o.value] ?? ''}'.toLowerCase().contains(q)) o];
        return Column(children: [
          SoftFields(child: ZSearchField(onChanged: (v) => set(() => q = v.trim().toLowerCase()))),
          const SizedBox(height: 8),
          if (found.isEmpty)
            Padding(padding: const EdgeInsets.all(16), child: Text('Nothing found', style: T.base.copyWith(color: C.of(ctx).muted)))
          else
            rows(found),
        ]);
      });
    });

/// One Listbox row: label (and its hint under it), link colour and a tick when chosen.
Widget _optionRow(BuildContext ctx, Opt o, bool sel, String? hint, VoidCallback onTap, {String? icon}) {
  final c = C.of(ctx);
  return InkWell(
    borderRadius: BorderRadius.circular(8),
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: hint == null ? 0 : 8),
      decoration: BoxDecoration(color: sel ? c.panel : null, borderRadius: BorderRadius.circular(8)),
      child: Row(children: [
        if (icon != null) ...[ZIcon(icon, size: 18, color: c.fg), const SizedBox(width: 12)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(o.label, style: T.sm.copyWith(color: sel ? c.link : c.fg)),
            if (hint != null) Text(hint, style: T.xs.copyWith(color: c.muted)),
          ]),
        ),
        if (sel) ZIcon('check', size: 16, color: c.link),
      ]),
    ),
  );
}

/// MultiSelect (forms.jsx): the chosen labels as small panel chips in the box; the sheet stays open and each tap
/// adds or removes one.
class ZMultiSelect extends StatelessWidget {
  const ZMultiSelect({super.key, required this.value, required this.options, required this.onChanged, this.placeholder = 'Select…', this.title, this.plain = false, this.hints = const {}, this.enabled = true});
  final bool plain; // the chosen labels as ordinary words, not chips
  final bool enabled;
  final Map<String, String> hints; // a line under a choice in the sheet
  final List<String> value;
  final List<Opt> options;
  final ValueChanged<List<String>> onChanged;
  final String placeholder;
  final String? title;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final soft = SoftFields.of(context);
    final labels = options.where((o) => value.contains(o.value)).map((o) => o.label).toList();
    return Material(
      color: _boxFill(context),
      shape: _boxShape(context),
      child: InkWell(
        borderRadius: BorderRadius.circular(soft ? 16 : 8),
        onTap: !enabled ? null : () {
          var cur = [...value];
          showZSheet<void>(context, title: title ?? placeholder, body: (ctx) => StatefulBuilder(
                builder: (ctx, set) => Column(children: [
                  for (final o in options)
                    _optionRow(ctx, o, cur.contains(o.value), hints[o.value], () {
                      set(() => cur = cur.contains(o.value) ? cur.where((x) => x != o.value).toList() : [...cur, o.value]);
                      onChanged(cur);
                    }),
                ]),
              ));
        },
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: soft ? 52 : 48),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: soft ? 16 : 12, vertical: 8),
            child: Row(children: [
              Expanded(
                child: labels.isEmpty
                    ? Text(placeholder, style: T.base.copyWith(fontSize: 15, color: c.muted))
                    : plain
                    ? Text(labels.join(', '), style: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w500, color: c.fg))
                    : Wrap(spacing: 4, runSpacing: 4, children: [
                        for (final l in labels)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(999)),
                            child: Text(l, style: T.xs.copyWith(color: c.fg)),
                          ),
                      ]),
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
                  // justify-between: the value sits at the right edge; a long label wraps instead of overflowing.
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    if (columns[i].label.isEmpty) const SizedBox() else Flexible(child: Text(columns[i].label, style: T.sm.copyWith(color: c.muted))),
                    const SizedBox(width: 16),
                    Flexible(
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
  const LinkText(this.text, {super.key, this.onTap, this.align});
  final String text;
  final VoidCallback? onTap;
  final TextAlign? align; // a link button keeps `text-left` inside a right-aligned cell
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Text(text, textAlign: align, style: const TextStyle(decoration: TextDecoration.underline)),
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
  final ValueChanged<bool>? onChanged; // null: greyed, cannot be changed
  final String? label;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      toggled: value,
      enabled: onChanged != null,
      label: label,
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        borderRadius: BorderRadius.circular(999),
        child: Opacity(
          opacity: onChanged == null ? .5 : 1,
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
            if (label != null) ...[const SizedBox(width: 12), Flexible(child: Text(label!, style: T.base.copyWith(color: c.fg)))],
          ]),
        ),
      ),
    );
  }
}

/// Drawer (overlay.jsx) on a phone: full-width panel sliding in from the right, title row with close, scrolling body.
/// [fill]: the body takes the whole space above the keyboard and scrolls by itself (a chat).
Future<R?> showZDrawer<R>(BuildContext context,
        {required String title, required Widget Function(BuildContext) body, List<Widget> Function(BuildContext)? footer, bool canvas = false, bool fill = false}) =>
    Navigator.of(context, rootNavigator: true).push<R>(PageRouteBuilder(
      opaque: false,
      barrierColor: Z.fg.withValues(alpha: .6),
      barrierDismissible: true,
      transitionDuration: const Duration(milliseconds: 250),
      pageBuilder: (ctx, _, _) {
        final c = C.of(ctx);
        return Align(
          alignment: Alignment.centerRight,
          child: Material(
            color: canvas ? c.canvas : c.card,
            child: SafeArea(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                  child: Row(children: [
                    Expanded(child: Text(title, style: T.section.copyWith(fontSize: 22, height: 1.2, letterSpacing: -.6, color: c.fg))),
                    RoundButton('close', label: 'Close', onTap: () => Navigator.of(ctx).pop()),
                  ]),
                ),
                Expanded(
                    child: fill
                        ? Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom), child: body(ctx))
                        : SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(canvas ? 16 : 20, 12, canvas ? 16 : 20, 16 + (footer == null ? MediaQuery.of(ctx).viewInsets.bottom : 0)),
                        child: body(ctx))),
                if (footer != null)
                  Container(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                    decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
                    child: Wrap(alignment: WrapAlignment.end, spacing: 12, runSpacing: 12, children: footer(ctx)),
                  ),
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
  const ZCheckbox({super.key, required this.value, required this.onChanged, this.label, this.note, this.enabled = true});
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? label;
  final String? note; // a small muted note after the label (`ml-2 text-xs text-muted`)
  final bool enabled; // `disabled`: opacity-50 and no tap
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final box = Semantics(
      checked: value,
      label: label,
      child: InkWell(
        onTap: enabled ? () => onChanged(!value) : null,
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
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: label!),
                    if (note != null) TextSpan(text: '  $note', style: T.xs.copyWith(color: c.muted)),
                  ]),
                  style: T.base.copyWith(color: c.fg),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
    return enabled ? box : Opacity(opacity: .5, child: box);
  }
}

/// RadioGroup (forms.jsx): 20px rings with a filled dot, label and an optional muted hint under it; 8px apart.
class ZRadioGroup extends StatelessWidget {
  const ZRadioGroup({super.key, required this.value, required this.options, required this.onChanged, this.hints = const {}});
  final String value;
  final List<Opt> options;
  final Map<String, String> hints;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, o) in options.indexed) ...[
        if (i > 0) const SizedBox(height: 8),
        Semantics(
          inMutuallyExclusiveGroup: true,
          checked: o.value == value,
          label: o.label,
          child: InkWell(
            onTap: () => onChanged(o.value),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                margin: const EdgeInsets.only(top: 2),
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                    color: c.card, shape: BoxShape.circle, border: Border.all(color: o.value == value ? c.primary : c.line, width: 2)),
                alignment: Alignment.center,
                child: o.value == value
                    ? Container(width: 10, height: 10, decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle))
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(o.label, style: T.base.copyWith(color: c.fg)),
                  if (hints[o.value] != null) Text(hints[o.value]!, style: T.sm.copyWith(color: c.muted)),
                ]),
              ),
            ]),
          ),
        ),
      ],
    ]);
  }
}

/// FileDropzone on a phone: dashed rounded-3xl box with the upload icon, a label and a hint; tap to choose.
class ZDropzone extends StatelessWidget {
  const ZDropzone({super.key, required this.onTap, this.label = 'Drop files here or tap to choose', this.hint, this.disabled = false, this.slim = false});
  final bool slim; // one line of words inside a form card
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
          painter: _Dashed(c.line, slim ? 16 : 24, slim ? 1.2 : 2),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: slim ? 16 : 32),
            child: Column(children: [
              ZIcon('upload', size: slim ? 22 : 28, color: slim ? c.fg : c.link),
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
  _Dashed(this.color, this.radius, this.width);
  final Color color;
  final double radius, width;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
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


/// useDialogs().confirm: a small sheet with the message, Cancel and the confirm button (red when dangerous).
Future<bool> confirmSheet(BuildContext context,
    {required String title, String? message, String confirmLabel = 'Confirm', String cancelLabel = 'Cancel', bool danger = false}) async {
  final r = await showZSheet<bool>(context,
      title: title,
      body: (ctx) => message == null ? const SizedBox.shrink() : Text(message, style: T.base.copyWith(color: C.of(ctx).muted)),
      footer: (ctx) => [
            ZButton(cancelLabel, size: 'sm', variant: BtnVariant.outline, onPressed: () => Navigator.of(ctx).pop(false)),
            ZButton(confirmLabel, size: 'sm', variant: danger ? BtnVariant.danger : BtnVariant.primary, onPressed: () => Navigator.of(ctx).pop(true)),
          ]);
  return r == true;
}

const _monthsShort = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _monthsLong = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// lib/format.js fmtISO: "2026-12-24" → "24 Dec 2026".
String fmtISO(String? v) {
  final p = (v ?? '').split('-').map(int.tryParse).toList();
  if (p.length != 3 || p.contains(null) || p[1]! < 1 || p[1]! > 12) return '';
  return '${p[2]} ${_monthsShort[p[1]! - 1]} ${p[0]}';
}

String _iso(int y, int m, int d) => '$y-${'$m'.padLeft(2, '0')}-${'$d'.padLeft(2, '0')}';

/// DatePicker (forms.jsx): looks like the input with a calendar icon; opens the month calendar in a sheet.
/// Value is "YYYY-MM-DD" or "".
class ZDatePicker extends StatelessWidget {
  const ZDatePicker(
      {super.key, required this.value, required this.onChanged, this.placeholder = 'Choose a date', this.title, this.min, this.max, this.enabled = true});
  final String value;
  final ValueChanged<String> onChanged;
  final String placeholder;
  final String? title, min, max;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Material(
      color: _boxFill(context),
      shape: _boxShape(context),
      child: InkWell(
        borderRadius: BorderRadius.circular(SoftFields.of(context) ? 16 : 8),
        onTap: !enabled
            ? null
            : () async {
                final v = await showZSheet<String>(context,
                    title: title ?? placeholder, body: (ctx) => _Calendar(value: value, min: min, max: max));
                if (v != null) onChanged(v);
              },
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: _boxHeight(context)),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: _boxPad(context)),
            child: Row(children: [
              Expanded(
                child: Text(value.isEmpty ? placeholder : fmtISO(value),
                    style: T.base.copyWith(fontSize: 15, fontWeight: value.isEmpty ? null : FontWeight.w500, color: value.isEmpty ? c.muted : c.fg)),
              ),
              ZIcon('calendar', size: 18, color: c.muted),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Calendar extends StatefulWidget {
  const _Calendar({required this.value, this.min, this.max});
  final String value;
  final String? min, max;
  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  late int _y, _m;
  @override
  void initState() {
    super.initState();
    final p = widget.value.split('-').map(int.tryParse).toList();
    final now = DateTime.now();
    _y = p.length == 3 && p[0] != null ? p[0]! : now.year;
    _m = p.length == 3 && p[1] != null ? p[1]! : now.month;
  }

  bool _off(String s) => (widget.min != null && s.compareTo(widget.min!) < 0) || (widget.max != null && s.compareTo(widget.max!) > 0);
  void _go(int n) => setState(() {
        final d = DateTime(_y, _m + n);
        _y = d.year;
        _m = d.month;
      });

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final now = DateTime.now();
    final today = _iso(now.year, now.month, now.day);
    final lead = (DateTime(_y, _m, 1).weekday + 6) % 7, days = DateTime(_y, _m + 1, 0).day;
    Widget small(String icon, String label, VoidCallback on) =>
        Semantics(label: label, button: true, child: InkResponse(onTap: on, radius: 14, child: SizedBox(width: 28, height: 28, child: Center(child: ZIcon(icon, size: 14, color: c.muted)))));
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        RoundButton('left', label: 'Previous month', onTap: () => _go(-1), size: 36),
        Expanded(
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(_monthsLong[_m - 1], style: T.base.copyWith(color: c.fg)),
            const SizedBox(width: 4),
            small('minus', 'Previous year', () => setState(() => _y--)),
            Text('$_y', style: T.base.copyWith(color: c.fg)),
            small('plus', 'Next year', () => setState(() => _y++)),
          ]),
        ),
        RoundButton('right', label: 'Next month', onTap: () => _go(1), size: 36),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        for (final d in const ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'])
          Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(d, textAlign: TextAlign.center, style: T.xs.copyWith(color: c.muted)))),
      ]),
      LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth / 7;
        return Wrap(runSpacing: 4, children: [
          for (var i = 0; i < lead; i++) SizedBox(width: w, height: 40),
          for (var d = 1; d <= days; d++)
            Builder(builder: (context) {
              final s = _iso(_y, _m, d), sel = s == widget.value, dis = _off(s);
              return SizedBox(
                width: w,
                child: Center(
                  child: Opacity(
                    opacity: dis ? .3 : 1,
                    child: Material(
                      color: sel ? c.primary : Colors.transparent,
                      shape: CircleBorder(side: !sel && s == today ? BorderSide(color: c.link) : BorderSide.none),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: dis ? null : () => Navigator.of(context).pop(s),
                        child: SizedBox(width: 40, height: 40, child: Center(child: Text('$d', style: T.sm.copyWith(color: sel ? c.onPrimary : c.fg)))),
                      ),
                    ),
                  ),
                ),
              );
            }),
        ]);
      }),
      const SizedBox(height: 8),
      Divider(height: 1, color: c.line),
      const SizedBox(height: 8),
      Row(children: [
        TextButton(
            onPressed: _off(today) ? null : () => Navigator.of(context).pop(today),
            style: TextButton.styleFrom(foregroundColor: c.link, textStyle: T.sm),
            child: const Text('Today')),
        const Spacer(),
        TextButton(onPressed: () => Navigator.of(context).pop(''), style: TextButton.styleFrom(foregroundColor: c.muted, textStyle: T.sm), child: const Text('Clear')),
      ]),
    ]);
  }
}

/// Frees a drawer's controllers once its closing slide has finished, not while it still shows them.
void disposeLater(List<ChangeNotifier> l) => Future.delayed(const Duration(milliseconds: 400), () {
      for (final x in l) {
        x.dispose();
      }
    });

/// useDialogs().prompt on a phone: a sheet with one text box. Returns the text, or null when cancelled.
Future<String?> promptSheet(BuildContext context,
    {required String title, required String label, String? message, String confirmLabel = 'OK', bool multiline = false, bool danger = false}) async {
  final text = TextEditingController();
  final r = await showZSheet<String>(context,
      title: title,
      body: (ctx) {
        final f = Field(label: label.isEmpty ? null : label, child: ZInput(controller: text, lines: multiline ? 3 : 1, autofocus: true));
        if (message == null) return f;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(message, style: T.base.copyWith(color: C.of(ctx).muted)),
          const SizedBox(height: 12),
          f,
        ]);
      },
      footer: (ctx) => [
            ZButton('Cancel', size: 'sm', variant: BtnVariant.outline, onPressed: () => Navigator.of(ctx).pop()),
            ZButton(confirmLabel,
                size: 'sm',
                variant: danger ? BtnVariant.danger : BtnVariant.primary,
                onPressed: () => Navigator.of(ctx).pop(text.text.trim())),
          ]);
  disposeLater([text]);
  return r;
}

/// A drawer (or sheet) whose main button posts something: Cancel, then [submit] with a spinner while [run] works.
/// [run] returns true when done; the drawer then closes and this returns true.
Future<bool> actionDrawer(BuildContext context,
    {required String title,
    required Widget Function(BuildContext ctx, StateSetter set) body,
    required String submit,
    required Future<bool> Function(BuildContext ctx) run,
    bool Function()? ready,
    Widget Function(BuildContext ctx)? lead,
    bool sheet = false,
    BtnVariant variant = BtnVariant.primary}) async {
  final busy = ValueNotifier(false);
  final tick = ValueNotifier(0);
  Widget content(BuildContext ctx) => StatefulBuilder(builder: (ctx, set) {
        return body(ctx, (fn) {
          set(fn);
          tick.value++;
        });
      });
  List<Widget> footer(BuildContext ctx) => [
        if (lead != null) ListenableBuilder(listenable: tick, builder: (ctx, _) => lead(ctx)),
        ZButton('Cancel', size: 'sm', variant: BtnVariant.outline, onPressed: () => Navigator.of(ctx).pop(false)),
        ListenableBuilder(
          listenable: Listenable.merge([busy, tick]),
          builder: (_, _) => ZButton(submit,
              size: 'sm',
              variant: variant,
              loading: busy.value,
              onPressed: ready != null && !ready()
                  ? null
                  : () async {
                      busy.value = true;
                      final ok = await run(ctx);
                      busy.value = false;
                      if (ok && ctx.mounted) Navigator.of(ctx).pop(true);
                    }),
        ),
      ];
  final r = sheet
      ? await showZSheet<bool>(context, title: title, body: content, footer: footer)
      : await showZDrawer<bool>(context, title: title, body: content, footer: footer);
  disposeLater([busy, tick]);
  return r == true;
}

String _p2(int n) => '$n'.padLeft(2, '0');

/// TimePicker (forms.jsx): looks like the input with a clock icon; a sheet with an hours list and a minutes list
/// (5-minute steps). Picking an hour changes it in place; picking the minutes also closes. Value "HH:MM" or "".
class ZTimePicker extends StatelessWidget {
  const ZTimePicker({super.key, required this.value, required this.onChanged, this.placeholder = 'Choose a time', this.step = 5});
  final String value;
  final ValueChanged<String> onChanged;
  final String placeholder;
  final int step;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Material(
      color: _boxFill(context),
      shape: _boxShape(context),
      child: InkWell(
        borderRadius: BorderRadius.circular(SoftFields.of(context) ? 16 : 8),
        onTap: () {
          var cur = value;
          showZSheet<void>(context, title: placeholder, body: (ctx) => StatefulBuilder(builder: (ctx, set) {
                final p = cur.isEmpty ? null : cur.split(':').map(int.parse).toList();
                Widget list(String label, List<int> items, int? sel, ValueChanged<int> pick) => Expanded(
                      child: Semantics(
                        label: label,
                        child: Container(
                          height: 224,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(color: c.panel.withValues(alpha: .5), borderRadius: BorderRadius.circular(8)),
                          child: ListView(children: [
                            for (final x in items)
                              InkWell(
                                borderRadius: BorderRadius.circular(6),
                                onTap: () => pick(x),
                                child: Container(
                                  height: 40,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(color: x == sel ? c.primary : null, borderRadius: BorderRadius.circular(6)),
                                  child: Text(_p2(x), style: T.sm.copyWith(color: x == sel ? c.onPrimary : c.fg, fontFeatures: T.tabular)),
                                ),
                              ),
                          ]),
                        ),
                      ),
                    );
                return Row(children: [
                  list('Hours', List.generate(24, (i) => i), p?[0], (h) {
                    set(() => cur = '${_p2(h)}:${_p2(p?[1] ?? 0)}');
                    onChanged(cur);
                  }),
                  const SizedBox(width: 8),
                  list('Minutes', List.generate(60 ~/ step, (i) => i * step), p?[1], (m) {
                    onChanged('${_p2(p?[0] ?? 9)}:${_p2(m)}');
                    Navigator.of(ctx).pop();
                  }),
                ]);
              }));
        },
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: _boxHeight(context)),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: _boxPad(context)),
            child: Row(children: [
              Expanded(
                child: Text(value.isEmpty ? placeholder : value,
                    style: T.base.copyWith(fontSize: 15, fontWeight: value.isEmpty ? null : FontWeight.w500, color: value.isEmpty ? c.muted : c.fg)),
              ),
              ZIcon('clock', size: 18, color: c.muted),
            ]),
          ),
        ),
      ),
    );
  }
}
