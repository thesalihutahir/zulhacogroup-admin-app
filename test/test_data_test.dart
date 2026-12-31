import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zulhaco_admin/ui/kit.dart';

import 'finance_fixtures.dart';
import 'open_app.dart';

Future<ZButton> _open(WidgetTester t, Map preview) async {
  await openApp(t, '/admin/system', over: {
    '/api/app/system': {
      ...systemData['/api/app/system'] as Map,
      'owner': true,
      'testdata': {'seededAt': null, 'preview': {'records': 12, 'accounts': 3, ...preview}},
    },
  });
  final f = find.widgetWithText(ZButton, 'Clear test data');
  await t.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
  return t.widget<ZButton>(f);
}

void main() {
  testWidgets('Clearing test data says how much real money stays, and waits when the website says why', (t) async {
    const why = 'Paystack did not answer, so nothing can be cleared now.';
    expect((await _open(t, {'real': 2, 'blocked': ''})).onPressed, isNotNull);
    expect(find.textContaining('use Start fresh on the website'), findsOneWidget);
    expect(find.text('Clear and go live'), findsNothing);
    expect(find.textContaining('2 records of real payments and transfers stay too'), findsOneWidget);
    expect((await _open(t, {'real': 0, 'blocked': why})).onPressed, isNull);
    expect(find.text(why), findsOneWidget);
    expect(find.textContaining('real payments'), findsNothing);
    expect((await _open(t, {})).onPressed, isNotNull); // an older website sends neither
  });
}
