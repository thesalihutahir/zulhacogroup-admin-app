import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zulhaco_admin/ui/forms.dart';
import 'package:zulhaco_admin/ui/kit.dart';

import 'open_app.dart';

const _list = '/api/app/content/portfolio';
Map<String, Object> _row(String id, {bool live = false, bool may = true, String world = 'prints'}) => {
      'id': id, 'title': 'Work $id', 'world': world, 'division': world == 'prints' ? 'Zulhaco Prints' : 'Zulhaco Apparel', 'kind': 'Packaging',
      'cover': '', 'pictures': live ? 3 : 0, 'when': 'December 2026', 'published': live, 'featured': live, 'canPublish': may,
      'url': live ? 'https://prints.zulhacogroup.com/portfolio/$id' : '',
    };
Map<String, Object> _item({bool live = false, bool may = true, List<String> images = const []}) => {
      'label': 'Our work',
      'fields': [],
      'work': {
        'divisions': [
          {'value': 'prints', 'label': 'Zulhaco Prints', 'canPublish': may},
          {'value': 'apparel', 'label': 'Zulhaco Apparel', 'canPublish': may},
        ],
        'kinds': {
          'prints': [{'value': 'packaging', 'label': 'Packaging'}],
        },
        'published': live,
        'url': '',
        'initial': {
          'title': live ? 'Paper bags' : '', 'division': live ? 'prints' : '', 'service': '', 'client': '', 'description': '',
          'images': images, 'date': '2026-12-05', 'featured': false,
        },
      },
    };

/// Taps, then waits until the message at the top is gone.
Future<void> _refused(WidgetTester t, String button) async {
  await tapOn(t, find.text(button));
  await _quiet(t);
}

Future<void> _quiet(WidgetTester t) async {
  await t.pump(const Duration(seconds: 8));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('the list: filters, and one tap puts work on the website', (t) async {
    await openApp(t, '/admin/content/portfolio', over: {
      _list: {'label': 'Our work', 'rows': [_row('a', live: true), _row('b'), _row('c', world: 'apparel', may: false)]},
      'POST /api/admin/content/portfolio': {'ok': true},
    });
    expect(find.text('December 2026 · 3 pictures'), findsOneWidget);
    expect(find.text('See it'), findsOneWidget);
    await tapOn(t, find.descendant(of: find.byType(Pill), matching: find.text('Apparel')));
    expect(find.text('Work a'), findsNothing);
    expect(t.widget<ZSwitch>(find.byType(ZSwitch)).onChanged, isNull); // may not publish here
    await tapOn(t, find.text('Every division'));
    await tapOn(t, find.text('Drafts'));
    expect(find.text('Work a'), findsNothing);
    await tapOn(t, find.byType(ZSwitch).first);
    expect(posts.last.$2, {'action': 'publish', 'id': 'b', 'published': true});
    await _quiet(t);
  });

  testWidgets('new work: it cannot be published without a picture, a draft can be saved', (t) async {
    await openApp(t, '/admin/content/portfolio/new', over: {
      '$_list/new': _item(),
      'POST /api/admin/content/portfolio': {'ok': true, 'id': 'n1'},
      '$_list/n1': _item(live: true, images: const ['https://x/1.jpg']),
    });
    await _refused(t, 'Publish');
    expect(posts, isEmpty);
    await t.enterText(find.descendant(of: find.widgetWithText(Field, 'Name of the work *'), matching: find.byType(TextField)), 'Gift boxes');
    await tapOn(t, find.text('Choose a division'));
    await tapOn(t, find.text('Zulhaco Prints').last);
    await tapOn(t, find.text('Choose one'));
    await tapOn(t, find.text('Packaging').last);
    expect(find.text('Gift boxes'), findsNWidgets(2)); // the box and the website's card
    expect(find.text('Prints · Packaging'), findsOneWidget);
    await _refused(t, 'Publish');
    expect(posts, isEmpty);
    await tapOn(t, find.text('Save as draft'));
    final data = posts.single.$2['data'] as Map;
    expect((data['title'], data['division'], data['service'], data['date'], data['published']), ('Gift boxes', 'prints', 'packaging', '2026-12-05', false));
    expect(find.text('Save changes'), findsOneWidget); // the saved one opens
    await _quiet(t);
  });

  testWidgets('someone who cannot publish saves drafts only', (t) async {
    await openApp(t, '/admin/content/portfolio/x', over: {'$_list/x': _item(live: true, may: false, images: const ['https://x/1.jpg'])});
    expect(find.text('Save changes'), findsNothing);
    expect(find.text('Delete'), findsNothing);
    expect(find.text('Save as draft'), findsOneWidget);
    expect(find.textContaining('this leaves the website'), findsOneWidget);
  });
}
