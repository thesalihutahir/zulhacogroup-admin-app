import 'package:flutter_test/flutter_test.dart';

import 'flow_fixtures.dart';
import 'open_app.dart';

const _post = 'POST /api/admin/marketing/testimonials';
Map<String, Object> _feedback({bool canEdit = true}) => {
      '/api/app/customers/feedback': {
        'canEdit': canEdit,
        'sub': 'The website shows only what you choose',
        'items': [
          {'id': 'r1', 'ref': 'ZG-PR-2026-0005', 'job': 'r1', 'rating': 4, 'text': 'Quick and neat work.', 'status': 'pending', 'statusLabel': 'Waiting', 'tone': 'warning', 'about': 'Zainab, Zulhaco Prints'},
          {'id': 'r2', 'ref': 'ZG-PR-2026-0004', 'job': null, 'rating': 5, 'text': 'A fair price.', 'status': 'approved', 'statusLabel': 'On the website', 'tone': 'success', 'about': 'Yakubu, Zulhaco Prints'},
        ],
      },
      _post: {'ok': true},
    };

void main() {
  testWidgets('Customers leads to the feedback, and the CEO puts one on the website', (t) async {
    await openApp(t, '/admin/customers', over: {
      '/api/app/customers': {...flowData['/api/app/customers'] as Map, 'feedbackWaiting': 1},
      ..._feedback(),
    });
    expect(find.text('1 waiting'), findsOneWidget);
    await tapOn(t, find.text('Feedback'));
    expect(find.text('Quick and neat work.'), findsOneWidget);
    await tapOn(t, find.text('Show on website'));
    expect(posts.last.$2, {'id': 'r1', 'action': 'approve'});
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
  });

  testWidgets('Someone who may only read it has no buttons, with big text too', (t) async {
    await openApp(t, '/admin/customers/feedback', scale: 1.6, over: _feedback(canEdit: false));
    expect(find.text('Quick and neat work.'), findsOneWidget);
    expect(find.text('Show on website'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('An older website sends no feedback, so Customers has no row for it', (t) async {
    await openApp(t, '/admin/customers');
    expect(find.text('Feedback'), findsNothing);
    expect(find.text('Amina Bello'), findsWidgets);
  });
}
