import 'package:flutter_test/flutter_test.dart';
import 'package:zulhaco_admin/core/format.dart';

void main() {
  test('naira groups thousands and shows kobo only when present', () {
    expect(naira(0), '₦0');
    expect(naira(1250000), '₦1,250,000');
    expect(naira(999.5), '₦999.50');
    expect(naira(-2500), '-₦2,500');
  });

  test('dates are shown in Lagos time', () {
    // 23:30 UTC on 31 Dec is already 1 Jan in Lagos.
    final ms = DateTime.utc(2026, 12, 31, 23, 30).millisecondsSinceEpoch;
    expect(fmtDate(ms), '1 Jan 2027');
    expect(fmtDateTime(ms), '1 Jan 2027, 00:30');
    expect(fmtIsoDate('2026-12-24'), '24 Dec 2026');
  });

  test('ago reads naturally', () {
    final now = DateTime.utc(2026, 12, 20, 12).millisecondsSinceEpoch;
    expect(ago(now - 30 * 1000, now: now), 'just now');
    expect(ago(now - 5 * 60000, now: now), '5 min ago');
    expect(ago(now - 3 * 3600000, now: now), '3 h ago');
    expect(ago(now - 26 * 3600000, now: now), 'yesterday');
  });

  test('status tones match the website', () {
    expect(requestTone('new'), 'info');
    expect(requestTone('quoted'), 'primary');
    expect(orderTone('ready'), 'success');
    expect(orderTone('on_hold'), 'warning');
    expect(orderTone('cancelled'), 'danger');
    expect(orderTone('unknown'), 'neutral');
    expect(humanize('in_production'), 'In production');
  });
}
