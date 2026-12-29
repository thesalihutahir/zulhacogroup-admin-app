import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../ui/kit.dart';

/// `Amina Bello <amina@x.com>, b@y.com` ↔ what the field shows.
List<String> splitTo(Object? s) => [for (final x in '${s ?? ''}'.split(RegExp(r'[,;\n]'))) if (x.trim().isNotEmpty) x.trim()];
final _both = RegExp(r'^(.*?)\s*<([^<>]+)>$');
String nameIn(String v) {
  final n = _both.firstMatch(v)?.group(1)?.replaceAll('"', '').trim() ?? '';
  return n.isEmpty ? emailIn(v) : n;
}

String emailIn(String v) => (_both.firstMatch(v)?.group(2) ?? v).trim().toLowerCase();
bool goodAddress(String v) => RegExp(r'^[^\s@<>,;:"]+@[^\s@<>,;:"]+\.[^\s@<>,;:".]{2,}$').hasMatch(emailIn(v));

/// To, Copy to and Hidden (AddressField.jsx): each address is a chip, and names appear while one is typed.
class AddressField extends StatefulWidget {
  const AddressField({super.key, required this.label, required this.value, required this.onChanged, this.after, this.autofocus = false});
  final String label;
  final List<String> value;
  final ValueChanged<List<String>> onChanged;
  final Widget? after;
  final bool autofocus;
  @override
  State<AddressField> createState() => AddressFieldState();
}

class AddressFieldState extends State<AddressField> {
  final _t = TextEditingController();
  late final FocusNode _f = FocusNode()..addListener(() => _f.hasFocus ? null : take());
  List<Map> _found = const [];
  Timer? _due;

  @override
  void dispose() {
    _due?.cancel();
    _t.dispose();
    _f.dispose();
    super.dispose();
  }

  void _add(List<String> list) {
    final have = widget.value.map(emailIn).toSet();
    _due?.cancel();
    _t.clear();
    if (mounted) setState(() => _found = const []);
    final fresh = [for (final v in list) if (have.add(emailIn(v))) v];
    if (fresh.isNotEmpty) widget.onChanged([...widget.value, ...fresh]);
  }

  /// Keeps what was typed, when there is an address in it.
  void take() => _t.text.contains('@') ? _add(splitTo(_t.text)) : null;

  void _typed(String v) {
    if (RegExp(r'[,;\n]').hasMatch(v) && v.contains('@')) return take();
    _due?.cancel();
    final q = v.trim();
    if (q.isEmpty) return setState(() => _found = const []);
    _due = Timer(const Duration(milliseconds: 200), () async {
      try {
        final r = await ApiScope.read(context).get('/api/admin/mail', {'people': q}) as Map;
        if (!mounted || _t.text.trim() != q) return;
        final have = widget.value.map(emailIn).toSet();
        setState(() => _found = [for (final p in List<Map>.from(r['people'] ?? const [])) if (!have.contains(p['email'])) p]);
      } catch (_) {/* names are a help, not a need */}
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context), st = T.base.copyWith(fontSize: 15, color: c.fg), bad = toneColorsOf(context, 'danger');
    return MailLine(
      label: widget.label,
      onTap: _f.requestFocus,
      after: widget.after,
      below: _found.isEmpty
          ? null
          : Column(children: [
              for (final p in _found.take(5))
                InkWell(
                  onTap: () => _add(['${'${p['name']}'.replaceAll(RegExp('[,;<>"]'), ' ').trim()} <${p['email']}>']),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                    child: Row(children: [
                      Avatar(name: '${p['name']}', size: 34),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${p['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: st.copyWith(fontSize: 14, fontWeight: FontWeight.w600)),
                          Text('${p['email']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.sm.copyWith(fontSize: 13, color: c.muted)),
                        ]),
                      ),
                      const SizedBox(width: 8),
                      Text('${p['kind']}', style: T.sm.copyWith(fontSize: 13, color: c.muted)),
                    ]),
                  ),
                ),
              const SizedBox(height: 6),
            ]),
      child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final v in widget.value)
          Container(
            constraints: const BoxConstraints(minHeight: 36),
            decoration: BoxDecoration(color: goodAddress(v) ? c.tint : bad.$1, borderRadius: BorderRadius.circular(18)),
            padding: const EdgeInsets.only(left: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Avatar(name: nameIn(v), size: 28),
              const SizedBox(width: 8),
              Flexible(child: Text(nameIn(v), maxLines: 1, overflow: TextOverflow.ellipsis, style: st.copyWith(fontSize: 14, fontWeight: FontWeight.w500, color: goodAddress(v) ? c.fg : bad.$2))),
              Semantics(
                button: true,
                label: 'Remove ${nameIn(v)}',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => widget.onChanged([for (final x in widget.value) if (x != v) x]),
                  child: SizedBox(width: 36, height: 36, child: Center(child: ZIcon('cross', size: 13, color: c.muted))),
                ),
              ),
            ]),
          ),
        IntrinsicWidth(
          stepWidth: 48,
          child: TextField(
            controller: _t,
            focusNode: _f,
            autofocus: widget.autofocus,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autocorrect: false,
            onChanged: _typed,
            onEditingComplete: () {
              take();
              if (_found.isNotEmpty) return;
              _f.unfocus();
            },
            style: st.copyWith(fontSize: 16),
            decoration: bareInput,
          ),
        ),
      ]),
    );
  }
}

/// A field with no box of its own: the line around it is enough.
const bareInput = InputDecoration(
  border: InputBorder.none,
  enabledBorder: InputBorder.none,
  focusedBorder: InputBorder.none,
  filled: false,
  isDense: true,
  counterText: '',
  contentPadding: EdgeInsets.symmetric(vertical: 9),
);

/// One line of the form: its name on the left, a thin line under it.
class MailLine extends StatelessWidget {
  const MailLine({super.key, required this.label, required this.child, this.after, this.below, this.onTap});
  final String label;
  final Widget child;
  final Widget? after, below;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context), name = Text(label, style: T.base.copyWith(fontSize: 15, color: c.muted));
    final big = MediaQuery.textScalerOf(context).scale(10) > 13; // big text: the name goes above
    return Material(
      type: MaterialType.transparency,
      child: Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line.withValues(alpha: .6)))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(children: [
                  if (!big) ...[ConstrainedBox(constraints: const BoxConstraints(minWidth: 66), child: name), const SizedBox(width: 8)],
                  Expanded(
                    child: Semantics(
                      label: label,
                      child: big ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [ExcludeSemantics(child: name), child]) : child,
                    ),
                  ),
                  if (after != null) ...[const SizedBox(width: 8), after!],
                ]),
              ),
            ),
          ),
          ?below,
        ]),
      ),
    );
  }
}
