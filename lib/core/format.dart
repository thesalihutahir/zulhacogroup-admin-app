import 'package:flutter/services.dart';

// ---- Money (the website's lib/format.js) ----
// Every naira figure in the app goes through these, so commas and kobo never go missing.
String _commas(String digits) => digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');

String _written(num? v, {required bool always}) {
  final n = (v ?? 0) * 100;
  final all = n.isFinite ? n.round() : 0, kobo = all.abs() % 100;
  return '${all < 0 ? '−' : ''}₦${_commas('${all.abs() ~/ 100}')}${always || kobo > 0 ? '.${'$kobo'.padLeft(2, '0')}' : ''}';
}

/// ₦1,250,000 or ₦1,250.50: kobo only when there are some, and then both digits. Never rounded to whole naira.
String naira(num? v) => _written(v, always: false);

/// ₦1,250.00: always with kobo, for columns of figures that must line up.
String naira2(num? v) => _written(v, always: true);

/// What is typed in a money box, or a saved amount, as the box shows it: "23004756.7" to "23,004,756.7". No more than two
/// kobo digits. A number comes back with both kobo digits when it has any.
String moneyText(Object? v) {
  if (v is num) return v == v.truncate() ? _commas('${v.abs().truncate()}') : moneyText(v.toStringAsFixed(2));
  final p = '${v ?? ''}'.replaceAll(RegExp(r'[^\d.]'), '').split('.');
  if (p.length == 1) return _commas(p[0]);
  final kobo = p.skip(1).join();
  return '${p[0].isEmpty ? '0' : _commas(p[0])}.${kobo.length > 2 ? kobo.substring(0, 2) : kobo}';
}

/// The same, tidied for a box nobody is typing in: "1,250.5" to "1,250.50", "1,250." to "1,250".
String moneyTidy(String v) {
  final t = moneyText(v);
  return t.isEmpty || RegExp(r'\.\d\d$').hasMatch(t) ? t : moneyText(moneyOf(t));
}

/// Typed text as a number: "₦1,250.50" to 1250.5 (0 when empty).
num moneyOf(String v) => num.tryParse(v.replaceAll(RegExp(r'[^\d.]'), '')) ?? 0;

/// Puts the commas in while a person types, and keeps the cursor beside the digit it was at.
class MoneyTyping extends TextInputFormatter {
  const MoneyTyping();
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue now) {
    var text = moneyText(now.text);
    final end = now.selection.end < 0 ? now.text.length : now.selection.end;
    var seen = moneyText(now.text.substring(0, end)).replaceAll(',', '').length;
    // Typing over a lone 0 replaces it.
    if (old.text == '0' && RegExp(r'^0\d$').hasMatch(text)) (text, seen) = (text.substring(1), 1);
    var at = 0;
    for (; at < text.length && seen > 0; at++) {
      if (text[at] != ',') seen--;
    }
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: at));
  }
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Times are shown in Lagos time (UTC+1), the company's time zone, whatever the phone is set to.
DateTime lagos(int ms) => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).add(const Duration(hours: 1));

String fmtDate(int? ms) {
  if (ms == null || ms == 0) return '';
  final d = lagos(ms);
  return '${d.day} ${_months[d.month - 1]} ${d.year}';
}

String fmtDateTime(int? ms) {
  if (ms == null || ms == 0) return '';
  final d = lagos(ms);
  return '${fmtDate(ms)}, ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

/// The website's fmtDate (lib/format.js): "05 Dec 2026, 15:04", Lagos time.
String webDate(int? ms) {
  if (ms == null || ms == 0) return '';
  final d = lagos(ms);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)} ${_months[d.month - 1]} ${d.year}, ${two(d.hour)}:${two(d.minute)}';
}

/// Today in Lagos as "2026-12-24".
String lagosToday() => lagos(DateTime.now().millisecondsSinceEpoch).toIso8601String().substring(0, 10);

/// The website's fmtWhen: "today, 4:42 PM", "yesterday, 9:05 AM", "Wed 24 Dec, 2:00 PM" (with the year when it is not
/// this one), Lagos time.
String fmtWhen(int? ms, {int? now}) {
  if (ms == null || ms == 0) return '';
  final d = lagos(ms), n = lagos(now ?? DateTime.now().millisecondsSinceEpoch);
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final time = '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
  final days = DateTime.utc(n.year, n.month, n.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
  if (days == 0) return 'today, $time';
  if (days == 1) return 'yesterday, $time';
  const week = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return '${week[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}${d.year == n.year ? '' : ' ${d.year}'}, $time';
}

/// "2026-12-24" → "24 Dec 2026".
String fmtIsoDate(String? iso) {
  if (iso == null || iso.length < 10) return iso ?? '';
  final p = iso.substring(0, 10).split('-');
  final m = int.tryParse(p[1]) ?? 1;
  return '${int.tryParse(p[2]) ?? p[2]} ${_months[(m - 1).clamp(0, 11)]} ${p[0]}';
}

/// "3 min ago", "2 h ago", "5 days ago", then the date.
String ago(int? ms, {int? now}) {
  if (ms == null || ms == 0) return '';
  final diff = (now ?? DateTime.now().millisecondsSinceEpoch) - ms;
  final m = diff ~/ 60000;
  if (m < 1) return 'just now';
  if (m < 60) return '$m min ago';
  final h = m ~/ 60;
  if (h < 24) return '$h h ago';
  final d = h ~/ 24;
  if (d < 7) return d == 1 ? 'yesterday' : '$d days ago';
  return fmtDate(ms);
}

/// Tones match the website's lib/status.js exactly.
const _requestTones = {
  'new': 'info', 'contacted': 'warning', 'quoted': 'primary', 'accepted': 'success', 'converted': 'success',
  'lost': 'neutral', 'closed': 'neutral',
};
const _orderTones = {
  'confirmed': 'info', 'awaiting_specs': 'warning', 'proof_sent': 'primary', 'proof_approved': 'success',
  'sizes_confirmed': 'success', 'sample_approved': 'success', 'shoot_scheduled': 'info', 'editing': 'primary',
  'client_review': 'primary', 'in_production': 'primary', 'quality_check': 'warning', 'ready': 'success',
  'delivered': 'success', 'completed': 'success', 'on_hold': 'warning', 'cancelled': 'danger',
};
String requestTone(String? s) => _requestTones[s] ?? 'neutral';
String orderTone(String? s) => _orderTones[s] ?? 'neutral';

String taskTone(String? s) => switch (s) {
      'done' => 'success',
      'doing' => 'info',
      _ => 'neutral',
    };

/// Turns "in_production" into "In production" when the site gave no label.
String humanize(String? s) {
  if (s == null || s.isEmpty) return '';
  final t = s.replaceAll('_', ' ');
  return t[0].toUpperCase() + t.substring(1);
}
