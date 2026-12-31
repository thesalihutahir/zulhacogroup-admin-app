import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zulhaco_admin/ui/forms.dart';
import 'package:zulhaco_admin/ui/rows.dart';

import 'flow_fixtures.dart';
import 'open_app.dart';
import 'price_fixtures.dart';

final _own = <String, Object>{
  '/api/app/pricing': ownPrices,
  'POST /api/admin/pricing': {'ok': true, 'id': 'x'},
};
Finder _box(String label) => find.descendant(of: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label), matching: find.byType(TextField));
Finder _field(String label) => find.descendant(of: find.widgetWithText(Field, label), matching: find.byType(TextField)).last;
Map _saved() => posts.lastWhere((p) => p.$1 == '/api/admin/pricing').$2;
Future<void> _settle(WidgetTester t) async {
  await t.pump(const Duration(milliseconds: 400));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('a new item: name, cost, the suggested price, a bigger order and an extra', (t) async {
    await openApp(t, '/admin/pricing', over: _own);
    expect(find.text('From 50, not online'), findsOneWidget);
    expect(find.text('a sq ft'), findsOneWidget);
    await tapOn(t, find.byTooltip('Add an item'));
    await t.enterText(_field('Name'), 'A4 letterhead');
    await t.enterText(_field('Costs us, each'), '85');
    await t.pumpAndSettle();
    expect(find.text('Use it'), findsOneWidget);
    await tapOn(t, find.text('Use it')); // 85 and 43%: ₦125
    expect(find.text('You make ₦40 on each'), findsOneWidget);
    await tapOn(t, find.text('Cheaper for bigger orders'));
    await t.enterText(_box('Price 2, from'), '1000');
    await t.enterText(_box('Price 2, each'), '112.5');
    await tapOn(t, find.text('Extras, such as gold foil'));
    await t.enterText(_box('Extra 1'), 'Gold foil');
    await t.enterText(_box('Extra 1, price each'), '1500');
    await t.pumpAndSettle();
    await tapOn(t, find.text('Save'));
    final item = _saved()['item'] as Map;
    expect(_saved()['action'], 'item.save');
    expect(item['name'], 'A4 letterhead');
    expect((item['division'], item['sold'], item['cost'], item['online']), ('prints', 'number', '85', true));
    expect(item['prices'], [
      {'from': '1', 'each': '125'},
      {'from': '1,000', 'each': '112.50'},
    ]);
    expect(item['options'], [
      {'label': 'Gold foil', 'price': '1,500'},
    ]);
    expect(find.byTooltip('Add an item'), findsOneWidget); // back on the list
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('an item sold by size, and a refusal stays on the page', (t) async {
    await openApp(t, '/admin/pricing?item=new&division=prints', over: {..._own, 'POST /api/admin/pricing': (400, {'error': 'Give it a price.'})});
    await tapOn(t, find.text('By size'));
    expect(find.text('Costs us, a sq ft'), findsOneWidget);
    await t.enterText(_field('Name'), 'Flex banner');
    await tapOn(t, find.text('Save'));
    expect((_saved()['item'] as Map)['sold'], 'size');
    expect(find.text('Give it a price.'), findsOneWidget);
    expect(find.text('New item'), findsOneWidget);
  });

  testWidgets('an online item needs its website page; its pictures can be put in order and removed', (t) async {
    final items = [
      for (final i in List<Map>.from(ownPrices['items'] as List)) i['id'] == 'a5' ? {...i, 'images': ['https://x/1.jpg', 'https://x/2.jpg']} : i,
    ];
    await openApp(t, '/admin/pricing?item=a5', over: {
      ..._own,
      '/api/app/pricing': {
        ...ownPrices,
        'items': items,
        'groups': {
          'prints': [{'slug': 'printed-materials', 'title': 'Printed materials'}, {'slug': 'packaging', 'title': 'Packaging'}],
        },
      },
    });
    t.view.physicalSize = const Size(360 * 3, 1500 * 3); // the whole form in view
    await t.pumpAndSettle();
    await tapOn(t, find.text('Save price'));
    expect(find.text('Choose where customers find it on the website.'), findsOneWidget);
    expect(posts, isEmpty);
    await tapOn(t, find.text('Choose a page'));
    await tapOn(t, find.text('Printed materials'));
    await tapOn(t, find.bySemanticsLabel('Make picture 2 the first'));
    await tapOn(t, find.text('Save price'));
    expect((_saved()['item'] as Map)['group'], 'printed-materials');
    expect((_saved()['item'] as Map)['images'], ['https://x/2.jpg', 'https://x/1.jpg']);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('home page pictures: a replaced one can be put back', (t) async {
    await openApp(t, '/admin/settings/pictures', over: {
      '/api/app/site-pictures': {
        'pages': [
          {
            'title': 'Zulhaco Prints home page',
            'pictures': [
              {'id': 'prints-1', 'src': 'https://x/1.jpg', 'alt': 'Bags', 'own': false},
              {'id': 'prints-2', 'src': 'https://x/2.jpg', 'alt': 'Work', 'own': true},
              {'id': 'prints-3', 'src': 'https://x/3.jpg', 'alt': 'Pens', 'own': false},
            ],
          },
        ],
      },
      'POST /api/admin/site-pictures': {'ok': true},
    });
    expect(find.text('Picture 1, the large one'), findsOneWidget);
    await tapOn(t, find.text('Put the first one back'));
    expect(posts.last.$1, '/api/admin/site-pictures');
    expect(posts.last.$2, {'id': 'prints-2', 'url': null});
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('going back with something typed asks first; removing asks too', (t) async {
    await openApp(t, '/admin/pricing', over: _own);
    await tapOn(t, find.text('A5 flyer, both sides'));
    expect(find.text('You make ₦60 on each'), findsOneWidget);
    expect(find.text('You make ₦45 on each'), findsOneWidget);
    await t.enterText(_box('Price 1, each'), '100');
    await t.pumpAndSettle();
    expect(find.text('You lose ₦20 on each'), findsOneWidget);
    await tapOn(t, find.byTooltip('Back').last);
    expect(find.text('Leave without saving?'), findsOneWidget);
    await tapOn(t, find.text('Cancel'));
    expect(find.text('Save price'), findsOneWidget);
    await tapOn(t, find.byTooltip('Remove').last);
    await tapOn(t, find.text('Remove').last);
    expect(_saved(), containsPair('action', 'item.delete'));
    expect(_saved()['id'], 'a5');
    expect(find.text('Save price'), findsNothing);
    await t.pump(const Duration(seconds: 5)); // the "Removed." note goes
  });

  testWidgets('price rules: seven lines, one number at a time', (t) async {
    await openApp(t, '/admin/pricing', over: _own);
    await tapOn(t, find.byTooltip('Price rules'));
    expect(find.byType(Item), findsNWidgets(7));
    await tapOn(t, find.text('Suggested price'));
    expect(find.text('Something that costs us ₦1,000 is suggested at ₦1,430.'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '50');
    await t.pumpAndSettle();
    expect(find.text('Something that costs us ₦1,000 is suggested at ₦1,500.'), findsOneWidget);
    await tapOn(t, find.text('Save'));
    expect(_saved()['rules'], {'suggestPct': 50});
    await tapOn(t, find.text('Deposit before work starts'));
    await t.enterText(find.byType(TextField).last, '400');
    await t.pumpAndSettle();
    expect(buttonOf(t, 'Save').onPressed, isNull);
  });

  testWidgets('the front desk: the price of a banner, then a job with it', (t) async {
    await openApp(t, '/admin/pricing', over: {
      'POST /api/app/price': bannerPrices,
      '/api/app/jobs/new': {
        'divisions': [{'slug': 'prints', 'name': 'Zulhaco Prints'}],
        'canPrice': true,
        'canPay': true,
        'designMin': 5000,
        'urgentPct': 20,
        'priceList': [{'id': 'fb', 'name': 'Flex banner', 'division': 'prints', 'sold': 'size', 'minQty': 0, 'options': [{'label': 'Metal eyelets', 'price': 1000}]}],
        'sources': [{'value': 'walk-in', 'label': 'Walk-in'}],
      },
    });
    t.view.physicalSize = const Size(360 * 3, 1400 * 3); // all of New job in view
    await t.pumpAndSettle();
    expect(find.byTooltip('Add an item'), findsNothing);
    expect(find.byTooltip('Price rules'), findsNothing);
    await tapOn(t, find.text('Flex banner'));
    expect(find.text('Type the size and how many to see the price.'), findsOneWidget);
    expect(posts, isEmpty);
    await t.enterText(_field('Width (ft)'), '6');
    await t.enterText(_field('Height (ft)'), '4');
    await t.enterText(_field('How many?'), '2');
    await _settle(t);
    expect(posts.last.$2['size'], {'w': 6, 'h': 4});
    expect(find.text('48 sq ft'), findsOneWidget);
    expect(find.text('₦16,800'), findsOneWidget);
    await tapOn(t, find.text('Start a job with this'));
    await _settle(t);
    expect(find.text('New job'), findsOneWidget);
    expect((t.widget<TextField>(_field('Width (ft)')).controller!.text, t.widget<TextField>(_field('How many?')).controller!.text), ('6', '2'));
    expect(find.text('₦16,800'), findsWidgets);
    expect(posts.last.$2['size'], {'w': 6, 'h': 4});
    await t.enterText(_field('Height (ft)'), '');
    await _settle(t);
    expect(find.text('No price yet. Save the job now and price it later.'), findsOneWidget);
  });

  testWidgets('a quote for a banner asks for its size and sends it', (t) async {
    await openApp(t, '/admin/jobs/requestJob', over: {
      'POST /api/app/price': bannerPrices,
      'POST /api/admin/quotes': {'ok': true},
      '/api/app/requests/requestJob': {
        ...(flowData['/api/app/requests/requestJob']! as Map).cast<String, dynamic>(),
        'canCreateQuote': true,
        'priceList': [{'id': 'fb', 'name': 'Flex banner', 'sold': 'size', 'minQty': 0, 'options': []}],
      },
    });
    t.view.physicalSize = const Size(360 * 3, 2400 * 3);
    await t.pumpAndSettle();
    await tapOn(t, find.text('Something else'));
    await tapOn(t, find.text('Flex banner').last);
    await _settle(t);
    expect(posts.where((p) => p.$1 == '/api/app/price'), isEmpty); // nothing to work out yet
    await t.enterText(_field('Width (ft)'), '6');
    await t.enterText(_field('Height (ft)'), '4');
    await _settle(t);
    await t.enterText(_field('How many?'), '2');
    await _settle(t);
    expect(find.text('₦16,800'), findsOneWidget);
    await tapOn(t, find.text('Send quote'));
    final item = (posts.lastWhere((p) => p.$1 == '/api/admin/quotes').$2['items'] as List).single as Map;
    expect((item['priceItemId'], item['qty'], item['unitPrice']), ('fb', 2, 8400));
    expect(item['size'], {'w': 6, 'h': 4});
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('a quote starts from what the customer picked, with their extras', (t) async {
    await openApp(t, '/admin/jobs/requestJob', over: {
      'POST /api/admin/quotes': {'ok': true},
      '/api/app/requests/requestJob': {
        ...(flowData['/api/app/requests/requestJob']! as Map).cast<String, dynamic>(),
        'canCreateQuote': true,
        'priceList': [{'id': 'wed', 'name': 'Wedding card', 'sold': 'number', 'minQty': 50, 'options': [{'label': 'Foil paper', 'price': 50}, {'label': 'Hard cover', 'price': 150}]}],
        'asked': {'description': 'Wedding card, Hard cover', 'qty': 200, 'unitPrice': 550, 'listUnitPrice': 550, 'floorUnitPrice': 400, 'priceItemId': 'wed', 'options': [1], 'urgent': false, 'size': null},
      },
    });
    t.view.physicalSize = const Size(360 * 3, 2400 * 3);
    await t.pumpAndSettle();
    expect(find.text('With Hard cover'), findsOneWidget);
    expect(find.text('₦110,000'), findsOneWidget);
    await tapOn(t, find.text('Send quote'));
    final item = (posts.lastWhere((p) => p.$1 == '/api/admin/quotes').$2['items'] as List).single as Map;
    expect((item['priceItemId'], item['qty'], item['unitPrice'], '${item['options']}'), ('wed', 200, 550, '[1]'));
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('large text and dark still fit', (t) async {
    for (final href in ['/admin/pricing', '/admin/pricing?item=a5', '/admin/pricing?item=new', '/admin/pricing/rules']) {
      await openApp(t, href, over: _own, scale: 1.5, b: Brightness.dark);
      expect(t.takeException(), isNull, reason: href);
    }
  });
}
