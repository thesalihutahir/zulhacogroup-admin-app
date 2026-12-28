import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zulhaco_admin/screens/mail.dart';
import 'package:zulhaco_admin/screens/router.dart';
import 'package:zulhaco_admin/ui/forms.dart';

import 'fake_web.dart';
import 'flow_fixtures.dart';
import 'open_app.dart';

const _send = 'POST /api/admin/mail';
Map<String, Object> _mail({String sender = 'no', String place = 'inbox', bool unread = true}) => {
      '/api/app/mail': {
        'box': 'all',
        'view': 'inbox',
        'unread': 1,
        'views': [
          for (final (id, l) in [('inbox', 'Inbox'), ('sent', 'Sent'), ('done', 'Done'), ('bin', 'Bin')]) {'id': id, 'label': l},
        ],
        'boxes': [
          {'id': 'info', 'label': 'info@', 'address': 'info@zulhacogroup.com', 'unread': 0},
          {'id': 'prints', 'label': 'prints@', 'address': 'prints@zulhacogroup.com', 'unread': 1},
        ],
        'items': [
          {'id': 'a1', 'box': 'prints', 'boxLabel': 'prints@', 'who': 'Musa Ali', 'email': 'musa@client.com', 'subject': '500 flyers', 'preview': 'Good morning. How much?', 'replied': false, 'unread': unread, 'files': true, 'at': 1798480000000, 'href': '/admin/mail/prints/a1'},
        ],
      },
      '/api/app/mail/thread': {
        'id': 'a1',
        'box': {'id': 'prints', 'label': 'prints@', 'address': 'prints@zulhacogroup.com'},
        'subject': '500 flyers',
        'unread': unread,
        'place': place,
        'reply': {'to': ['musa@client.com'], 'cc': ['shop@client.com']},
        'messages': [
          {'id': 'm1', 'mine': false, 'from': 'Musa Ali', 'email': 'musa@client.com', 'by': '', 'to': ['prints@zulhacogroup.com'], 'cc': ['shop@client.com'], 'bcc': [], 'when': '28 Dec 2026, 20:58', 'text': 'Good morning.\nHow much? See https://client.com/logo.', 'quote': 'An older message', 'designed': true, 'sender': sender, 'note': null, 'files': [
            {'name': 'logo.pdf', 'size': 20480, 'picture': false, 'url': '/api/admin/mail/file?n=0', 'view': null},
          ]},
        ],
      },
      _send: {'ok': true, 'id': 'a1', 'kept': true},
      'POST /api/admin/mail/upload': {'url': 'https://storage/x', 'contentType': 'application/pdf', 'receipt': 'r1'},
    };
Future<void> _settle(WidgetTester t) async {
  await t.pump(const Duration(seconds: 6));
  await t.pumpAndSettle();
}

Finder _field(String label) => find.descendant(of: find.widgetWithText(Field, label), matching: find.byType(TextField));
List<Map> _sent() => [for (final p in posts) if (p.$1 == '/api/admin/mail') p.$2];

void main() {
  testWidgets('An email is opened, marked as read, and answered', (t) async {
    await openApp(t, '/admin/mail', over: _mail());
    await tapOn(t, find.text('500 flyers'));
    expect(_sent(), [{'action': 'read', 'box': 'prints', 'id': 'a1'}]);
    expect(find.textContaining('could not confirm who sent this'), findsOneWidget);
    expect(find.text('An older message'), findsNothing);
    await tapOn(t, find.text('Show earlier messages'));
    expect(find.text('An older message'), findsOneWidget);
    await tapOn(t, find.text('Reply'));
    expect(t.widget<TextField>(_field('To')).controller!.text, 'musa@client.com');
    expect(find.text('Copy to'), findsNothing);
    await tapOn(t, find.text('Send'));
    expect(find.text('Write a message first.'), findsOneWidget);
    await t.enterText(_field('Message'), '45,000 naira.');
    await _settle(t);
    await tapOn(t, find.text('Send'));
    final m = _sent().last;
    expect((m['action'], m['box'], m['thread'], m['to'], m['body']), ('send', 'prints', 'a1', 'musa@client.com', '45,000 naira.'));
    expect(find.text('How much?'), findsNothing);
    expect(find.text('Reply to all'), findsOneWidget); // back in the conversation
    await _settle(t);
  });

  testWidgets('Reply to all copies the others, and what was typed is kept until it is sent', (t) async {
    await openApp(t, '/admin/mail/prints/a1', over: {..._mail(sender: 'yes', unread: false), _send: (400, {'error': 'That address refused an earlier email.'})});
    expect(posts.where((p) => p.$1 == '/api/admin/mail'), isEmpty);
    expect(find.textContaining('could not confirm'), findsNothing);
    await tapOn(t, find.text('Reply to all'));
    expect(t.widget<TextField>(_field('Copy to')).controller!.text, 'shop@client.com');
    await t.enterText(_field('Message'), 'Half written');
    await tapOn(t, find.text('Send'));
    expect(find.text('That address refused an earlier email.'), findsOneWidget);
    await _settle(t);
    await tapOn(t, find.byTooltip('Close'));
    await tapOn(t, find.text('Reply'));
    expect(find.text('Half written'), findsOneWidget);
  });

  testWidgets('A new email needs a person and a subject, and carries its files', (t) async {
    await openApp(t, '/admin/mail', over: _mail());
    openHref(t.element(find.byType(MailPage)), '/admin/mail/new?box=prints');
    await t.pumpAndSettle();
    expect(find.text('prints@zulhacogroup.com'), findsOneWidget);
    await tapOn(t, find.text('Send'));
    expect(find.text('Add who it is for.'), findsOneWidget);
    await _settle(t);
    await t.enterText(_field('To'), 'a@b.com');
    await t.enterText(_field('Subject'), 'Hello');
    await t.enterText(_field('Message'), 'Hi');
    await tapOn(t, find.text('Send'));
    expect([_sent().last['subject'], _sent().last['thread'], _sent().last['files']], ['Hello', null, []]);
    await _settle(t);

    // The file picker is the phone's own, so the page is given one here.
    shellNav.currentState!.push(pageRoute('/x', ComposePage(
        thread: 'a1', box: 'prints', to: 'a@b.com', pick: () async => [
          MailFile('quote.pdf', 4, () async => Uint8List.fromList([1, 2, 3, 4])),
          MailFile('film.mp4', 20 * 1048576, () async => Uint8List(0)),
        ])));
    await t.pumpAndSettle();
    await tapOn(t, find.text('Attach'));
    expect(find.text('quote.pdf'), findsOneWidget);
    expect(find.text('film.mp4'), findsNothing);
    expect(find.textContaining('up to 15 MB'), findsOneWidget);
    await tapOn(t, find.text('Send'));
    expect(_sent().last['files'], ['r1']);
    await _settle(t);
  });

  testWidgets('A new email that was left comes back whole, from the same address', (t) async {
    await openApp(t, '/admin/mail', over: _mail());
    openHref(t.element(find.byType(MailPage)), '/admin/mail/new?box=prints');
    await t.pumpAndSettle();
    await tapOn(t, find.text('Add copies'));
    await t.enterText(_field('Hidden copy to'), 'boss@b.com');
    await t.enterText(_field('Subject'), 'Later');
    await t.pumpAndSettle();
    shellNav.currentState!.pop();
    await t.pumpAndSettle();
    openHref(t.element(find.byType(MailPage)), '/admin/mail/new?box=info');
    await t.pumpAndSettle();
    expect(find.text('prints@zulhacogroup.com'), findsOneWidget);
    expect(find.text('boss@b.com'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
  });

  testWidgets('Done leaves the conversation', (t) async {
    await openApp(t, '/admin/mail', over: _mail(unread: false));
    await tapOn(t, find.text('500 flyers'));
    await tapOn(t, find.text('Done').last);
    expect(_sent().last['action'], 'done');
    expect(find.byType(MailThreadPage), findsNothing);
    await _settle(t);
  });

  testWidgets('One in the bin can come back', (t) async {
    await openApp(t, '/admin/mail/prints/a1', over: _mail(unread: false, place: 'bin'));
    await t.drag(find.byType(ListView).last, const Offset(0, -600));
    await t.pumpAndSettle();
    expect(find.text('Delete'), findsNothing);
    await tapOn(t, find.text('Move to inbox'));
    expect(_sent().last['action'], 'inbox');
    await _settle(t);
  });

  for (final href in ['/admin/mail', '/admin/mail/prints/a1', '/admin/mail/new']) {
    testWidgets('$href with big text and in the dark', (t) async {
      await openApp(t, href, scale: 1.6, b: Brightness.dark, over: _mail());
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Someone with no address is told so', (t) async {
    await openApp(t, '/admin/mail', over: {'/api/app/mail': {'boxes': [], 'items': [], 'views': [], 'unread': 0}});
    expect(find.text('No address yet'), findsOneWidget);
    expect(find.byTooltip('New email'), findsNothing);
  });

  testWidgets('An email shows as designed, and its links open outside', (t) async {
    final web = FakeWeb.install(height: 420);
    final over = _mail(unread: false);
    final m = ((over['/api/app/mail/thread'] as Map)['messages'] as List).first as Map;
    m['design'] = {'html': '<b>Hi</b>', 'head': '<head pictures>', 'held': '<head held>', 'fold': '<fold>'};
    await openApp(t, '/admin/mail/prints/a1', over: over);
    expect(web.pages, ['<head held><fold><b>Hi</b>']);
    expect(find.textContaining('How much?'), findsNothing); // the words are in the design
    await tapOn(t, find.text('Show pictures'));
    await tapOn(t, find.text('Show earlier messages'));
    expect(web.pages.last, '<head pictures><b>Hi</b>');
    expect(find.text('See the whole email'), findsNothing);
    expect(await web.asks('https://bank.example/verify'), 'prevent');
    expect(await web.asks('javascript:alert(1)'), 'prevent');
    expect(await web.asks('data:text/html,<script>x()</script>'), 'prevent');
    expect(await web.asks('about:blank'), 'navigate');
    web.says(9000);
    await t.pumpAndSettle();
    expect(t.getSize(find.byKey(FakeWeb.view)).height, 1200); // 3,600 dots
    await tapOn(t, find.text('See the whole email'));
    expect(find.byTooltip('Close'), findsOneWidget);
    await _settle(t);
  });

  testWidgets('A director connects their own inbox with a code', (t) async {
    final over = _mail();
    (over['/api/app/mail'] as Map)['claims'] = [{'id': 'thesalihutahir', 'address': 'thesalihutahir@zulhacogroup.com'}];
    await openApp(t, '/admin/mail', over: over);
    await tapOn(t, find.text('thesalihutahir@'));
    expect(_sent().last, {'action': 'claim', 'box': 'thesalihutahir'});
    await t.enterText(_field('Code'), '123456');
    await t.pumpAndSettle();
    await tapOn(t, find.text('Connect'));
    expect(_sent().last, {'action': 'claimed', 'code': '123456'});
    expect(find.text('Type the code'), findsNothing);
    await _settle(t);
  });

  testWidgets('The menu shows how many emails are not read', (t) async {
    final me = Map<String, dynamic>.from(flowData['/api/app/me'] as Map);
    me['sections'] = [...me['sections'] as List, {'id': 'mail', 'label': 'Email', 'icon': 'mail', 'href': '/admin/mail'}];
    await openApp(t, '/admin', over: {'/api/app/me': me, '/api/admin/inbox': {'unread': 0, 'counts': {'mail': 3}}});
    await t.tap(find.byTooltip('Menu').hitTestable().first);
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const ValueKey('side:mail')), matching: find.text('3')), findsOneWidget);
  });
}
