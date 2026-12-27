/// Naira with thousands separators: ₦1,250,000 (kobo shown only when present).
String naira(num? v) {
  final n = (v ?? 0).toDouble();
  final neg = n < 0;
  final whole = n.abs().truncate();
  final kobo = ((n.abs() - whole) * 100).round();
  final s = whole.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '${neg ? '-' : ''}₦$s${kobo > 0 ? '.${kobo.toString().padLeft(2, '0')}' : ''}';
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
