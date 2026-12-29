import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';

/// What the Email screens share (components/admin/mail/parts.jsx, LaterMenu.jsx).

String mailSize(num? n) => (n ?? 0) >= 1048576 ? '${(n! / 1048576).toStringAsFixed(1)} MB' : '${((n ?? 0) / 1024).round().clamp(1, 1024)} KB';

int _day(int ms) => (ms + 3600000) ~/ 86400000;
const _monthNames = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// The heading an email stands under in a list.
String dayLabel(int at, {int? now}) {
  final ago = _day(now ?? DateTime.now().millisecondsSinceEpoch) - _day(at);
  if (ago < 0) return 'Later';
  if (ago == 0) return 'Today';
  if (ago == 1) return 'Yesterday';
  if (ago < 7) return 'This week';
  final d = lagos(at);
  return '${_monthNames[d.month - 1]} ${d.year}';
}

/// Its time, short: the clock for today and yesterday, else the date.
String shortWhen(int at, {int? now}) {
  final n = now ?? DateTime.now().millisecondsSinceEpoch;
  if ((_day(n) - _day(at)).abs() < 2) return fmtWhen(at, now: n).split(', ').last;
  final d = lagos(at);
  return '${d.day} ${_monthNames[d.month - 1].substring(0, 3)}';
}

/// "2026-12-30", "08:00" in Lagos → milliseconds; 0 when something is missing.
int lagosTime(String day, String time) => day.isEmpty || time.isEmpty ? 0 : DateTime.parse('${day}T$time:00+01:00').millisecondsSinceEpoch;

typedef LaterTime = ({String label, String say, int at});

/// Times to hide an email until, or to send it at.
List<LaterTime> laterTimes([int? ms]) {
  final now = ms ?? DateTime.now().millisecondsSinceEpoch, d = lagos(now);
  int at(int days, int h) => DateTime.utc(d.year, d.month, d.day + days, h - 1).millisecondsSinceEpoch;
  final toMonday = d.weekday == 1 ? 7 : 8 - d.weekday;
  return [
    if (at(0, 17) > now + 3600000) (label: 'This evening', say: '5:00 PM', at: at(0, 17)),
    (label: 'Tomorrow morning', say: '8:00 AM', at: at(1, 8)),
    if (toMonday > 1) (label: 'Monday morning', say: '8:00 AM', at: at(toMonday, 8)),
  ];
}

/// One tappable line of a sheet.
class SheetRow extends StatelessWidget {
  const SheetRow({super.key, required this.child, required this.onTap, this.on = false});
  final Widget child;
  final VoidCallback onTap;
  final bool on;
  @override
  Widget build(BuildContext context) => Material(
        color: on ? C.of(context).tint : Colors.transparent,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), child: Align(alignment: Alignment.centerLeft, heightFactor: 1, child: child)),
          ),
        ),
      );
}

/// Asks when: tomorrow, Monday, or a chosen day and time. null when it was closed.
Future<int?> pickLater(BuildContext context, {required String title, required String confirm}) async {
  final v = await showZSheet<int>(context, title: title, body: (ctx) {
    final c = C.of(ctx), st = T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w500, color: c.fg);
    return Column(children: [
      for (final t in laterTimes())
        SheetRow(
          onTap: () => Navigator.of(ctx).pop(t.at),
          child: Row(children: [Expanded(child: Text(t.label, style: st)), Text(t.say, style: st.copyWith(fontWeight: FontWeight.w400, color: c.muted))]),
        ),
      SheetRow(onTap: () => Navigator.of(ctx).pop(0), child: Text('Choose a time', style: st)),
    ]);
  });
  if (v != 0 || !context.mounted) return v;
  var day = '', time = '08:00';
  final again = ValueNotifier(0);
  bool ok() => lagosTime(day, time) > DateTime.now().millisecondsSinceEpoch;
  final own = await showZSheet<int>(context,
      title: title,
      body: (ctx) => StatefulBuilder(
            builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Field(
                label: 'Day',
                child: ZDatePicker(value: day, min: lagosToday(), title: 'Day', onChanged: (x) {
                  set(() => day = x);
                  again.value++;
                }),
              ),
              const SizedBox(height: 16),
              Field(
                label: 'Time',
                child: ZTimePicker(value: time, onChanged: (x) {
                  set(() => time = x);
                  again.value++;
                }),
              ),
            ]),
          ),
      footer: (ctx) => [
            ListenableBuilder(
              listenable: again,
              builder: (_, _) => ZButton(confirm, size: 'sm', onPressed: ok() ? () => Navigator.of(ctx).pop(lagosTime(day, time)) : null),
            ),
          ]);
  disposeLater([again]);
  return own;
}

/// A coloured line above an email or a form: a tinted box with an icon, words, and what can be done.
class MailNote extends StatelessWidget {
  const MailNote({super.key, this.icon, this.title, this.text, this.tone, this.action, this.onTap, this.trail = const []});
  final String? icon, title, text, tone, action;
  final VoidCallback? onTap;
  final List<Widget> trail;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context), t = tone == null ? (c.card, c.fg) : toneColorsOf(context, tone);
    final st = T.base.copyWith(height: 1.35, color: t.$2);
    return Material(
      color: t.$1,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, trail.isEmpty ? 12 : 8, trail.isEmpty ? 16 : 8, trail.isEmpty ? 12 : 8),
          child: Row(children: [
            if (icon != null) ...[ZIcon(icon!, size: 22, color: t.$2), const SizedBox(width: 12)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (title != null) Text(title!, style: st.copyWith(fontWeight: FontWeight.w600)),
                if (text != null) Text(text!, style: st),
              ]),
            ),
            if (action != null) ...[const SizedBox(width: 12), Text(action!, style: st.copyWith(fontWeight: FontWeight.w600))],
            for (final w in trail) ...[const SizedBox(width: 6), w],
          ]),
        ),
      ),
    );
  }
}
