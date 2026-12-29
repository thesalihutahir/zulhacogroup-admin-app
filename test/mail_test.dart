import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zulhaco_admin/screens/mail.dart';
import 'package:zulhaco_admin/screens/mail_address.dart';
import 'package:zulhaco_admin/screens/mail_editor.dart';
import 'package:zulhaco_admin/screens/mail_parts.dart';
import 'package:zulhaco_admin/screens/mail_thread.dart';
import 'package:zulhaco_admin/screens/mail_write.dart';
import 'package:zulhaco_admin/screens/router.dart';
import 'package:zulhaco_admin/ui/forms.dart';

import 'fake_web.dart';
import 'flow_fixtures.dart';
import 'open_app.dart';

const _send = 'POST /api/admin/mail', _keep = 'POST /api/admin/mail/draft';
Map _item(String id, String who, String subject, {bool unread = false, Map more = const {}}) => {
      'id': id, 'box': 'prints', 'boxLabel': 'prints@', 'who': who, 'email': 'musa@client.com', 'subject': subject, 'preview': 'Good morning. How much?',
      'replied': false, 'unread': unread, 'files': true, 'star': false, 'at': 1798480000000, 'when': '28 Dec 2026', 'open': false, 'helper': null, 'answered': '',
      'href': '/admin/mail/prints/$id', ...more,
    };

/// The website's one address for lists, the first page and writing: every shape in one answer.
Map<String, Object> _mail({String sender = 'no', String place = 'inbox', bool unread = true, Map? draft, Map? threadDraft, Map? company}) => {
      '/api/app/mail': {
        'mine': {'address': 'sani@zulhacogroup.com', 'unread': 2, 'items': [{'who': 'Paper Shop', 'subject': 'New prices', 'at': 1798480000000}]},
        'company': {
          'open': 1,
          'unread': 1,
          'boxes': [
            {'id': 'info', 'label': 'info@', 'address': 'info@zulhacogroup.com', 'about': 'General questions', 'unread': 0},
            {'id': 'prints', 'label': 'prints@', 'address': 'prints@zulhacogroup.com', 'about': 'Printing', 'unread': 1},
          ],
        },
        'claims': <Map>[],
        'noOwn': false,
        'views': [
          for (final (id, l) in [('inbox', 'Inbox'), ('open', 'Unanswered'), ('starred', 'Starred'), ('sent', 'Sent'), ('done', 'Done'), ('bin', 'Bin')]) {'id': id, 'label': l},
        ],
        'counts': {'inbox': 1},
        'boxes': [
          {'id': 'info', 'label': 'info@', 'address': 'info@zulhacogroup.com', 'unread': 0},
          {'id': 'prints', 'label': 'prints@', 'address': 'prints@zulhacogroup.com', 'unread': 1},
        ],
        'items': [
          _item('a1', 'Musa Ali', '500 flyers', unread: unread, more: {'open': true}),
          _item('a2', 'Amina Bello', 'The banner', more: {'helper': {'name': 'Sani Umar', 'me': false}}),
        ],
        'next': null,
        'senders': [
          for (final b in ['sani', 'prints'])
            {'id': b, 'address': '$b@zulhacogroup.com', 'company': b == 'prints', 'division': 'prints', 'card': {'name': 'Sani Umar', 'role': 'Front Desk', 'email': '$b@zulhacogroup.com'}},
        ],
        'draft': draft,
      },
      '/api/app/mail/thread': {
        'id': 'a1',
        'box': {'id': 'prints', 'label': 'prints@', 'address': 'prints@zulhacogroup.com'},
        'subject': '500 flyers',
        'unread': unread,
        'star': false,
        'place': place,
        'until': null,
        'who': {'name': 'Musa Ali', 'email': 'musa@client.com'},
        'company': company,
        'helpers': [{'uid': 'u1', 'name': 'Sani Umar'}, {'uid': 'u2', 'name': 'Hauwa Idris'}],
        'customer': {'known': true, 'title': 'Musa Ali is a customer', 'say': '2 jobs', 'action': 'Open', 'href': '/admin/customers/c1'},
        'draft': threadDraft,
        'reply': {'to': ['musa@client.com'], 'cc': ['shop@client.com']},
        'messages': [
          {'id': 'm1', 'mine': false, 'from': 'Musa Ali', 'email': 'musa@client.com', 'by': '', 'to': ['prints@zulhacogroup.com'], 'cc': ['shop@client.com'], 'bcc': [], 'when': '28 Dec 2026, 20:58', 'text': 'Good morning.\nHow much? See https://client.com/logo.', 'quote': 'An older message', 'designed': true, 'sender': sender, 'note': null, 'files': [
            {'name': 'logo.pdf', 'size': 20480, 'picture': false, 'url': '/api/admin/mail/file?n=0', 'view': null},
          ]},
        ],
      },
      '/api/admin/mail': {
        'people': [{'name': 'Hauwa Idris', 'email': 'hauwa@client.com', 'kind': 'Customer'}],
        'answers': [{'id': 'r1', 'title': 'Prices', 'text': 'Our prices', 'html': '<p>Our prices</p>'}],
      },
      _send: {'ok': true, 'id': 'a1', 'kept': true, 'moved': 1, 'when': 'tomorrow, 8:00 AM', 'draft': 'd9', 'subject': 'Hello', 'from': 'Sani Umar', 'head': '<head>', 'html': '<p>As sent</p>'},
      _keep: {'draft': {'id': 'd1', 'files': <Map>[]}},
      'POST /api/admin/mail/upload': {'url': 'https://storage/x', 'contentType': 'application/pdf', 'receipt': 'r1', 'key': 'k1'},
    };
Future<void> _settle(WidgetTester t) async {
  await t.pump(const Duration(seconds: 8));
  await t.pumpAndSettle();
}

Finder _field(String label) => find.descendant(of: find.widgetWithText(Field, label), matching: find.byType(TextField));
Finder _line(String label) => find.descendant(of: find.widgetWithText(MailLine, label), matching: find.byType(TextField));
List<Map> _sent() => [for (final p in posts) if (p.$1 == '/api/admin/mail') p.$2];
List<Map> _kept() => [for (final p in posts) if (p.$1 == '/api/admin/mail/draft') p.$2];

/// To the end of a long page: a list makes only what is near the screen.
Future<void> _down(WidgetTester t) async {
  final page = t.state<ScrollableState>(find.descendant(of: find.byType(MailThreadPage), matching: find.byType(Scrollable)).first).position;
  for (var i = 0; i < 3; i++) {
    page.jumpTo(page.maxScrollExtent); // it grows as more is made
    await t.pumpAndSettle();
  }
}

/// Past the ten seconds in which an email can be stopped.
Future<void> _wait(WidgetTester t) async {
  await t.pump(const Duration(seconds: 10));
  await _settle(t);
}

void main() {
  late FakeWeb web;
  setUp(() => web = FakeWeb.install(height: 420));

  testWidgets('Email opens with two inboxes, and each opens its own list', (t) async {
    await openApp(t, '/admin/mail', over: _mail());
    expect(find.text('My Inbox'), findsOneWidget);
    expect(find.text('Company Inbox'), findsOneWidget);
    expect(find.text('500 flyers'), findsNothing); // the emails are one page further
    expect(find.text('not read, 1 with nobody answering yet'), findsOneWidget);
    await tapOn(t, find.text('My Inbox'));
    expect(find.byType(MailListPage), findsOneWidget);
    expect(find.text('500 flyers'), findsOneWidget);
    expect(find.text('info@'), findsNothing); // one address: nothing to choose
    shellNav.currentState!.pop();
    await t.pumpAndSettle();
    await tapOn(t, find.text('Company Inbox'));
    expect(find.text('info@'), findsOneWidget);
    expect(find.text('Unanswered'), findsNWidgets(2)); // the folder, and the mark on the email
    expect(find.text('Sani is on it'), findsOneWidget);
  });

  testWidgets('Someone with only their own address sees no Company Inbox', (t) async {
    final over = _mail();
    (over['/api/app/mail'] as Map)['company'] = null;
    await openApp(t, '/admin/mail', over: over);
    expect(find.text('My Inbox'), findsOneWidget);
    expect(find.text('Company Inbox'), findsNothing);
  });

  testWidgets('Several emails are chosen and moved together', (t) async {
    await openApp(t, '/admin/mail/mine', over: _mail());
    await t.longPress(find.text('500 flyers'));
    await t.pumpAndSettle();
    expect(find.text('1 chosen'), findsOneWidget);
    await tapOn(t, find.text('The banner'));
    expect(find.text('2 chosen'), findsOneWidget);
    await tapOn(t, find.byTooltip('Done'));
    expect(_sent().single, {'action': 'done', 'items': [{'box': 'prints', 'id': 'a1'}, {'box': 'prints', 'id': 'a2'}]});
    expect(find.text('2 chosen'), findsNothing);
    await _settle(t);
    await t.longPress(find.text('500 flyers'));
    await t.pumpAndSettle();
    await tapOn(t, find.byTooltip('More'));
    await tapOn(t, find.text('Hide until later'));
    await tapOn(t, find.text('Tomorrow morning'));
    expect(_sent().last['action'], 'snooze');
    expect(_sent().last['until'], greaterThan(DateTime.now().millisecondsSinceEpoch));
    await _settle(t);
  });

  testWidgets('An email is opened, marked as read, and answered', (t) async {
    await openApp(t, '/admin/mail/mine', over: _mail());
    await tapOn(t, find.text('500 flyers'));
    expect(_sent(), [{'action': 'read', 'box': 'prints', 'id': 'a1'}]);
    expect(find.textContaining('could not confirm who sent this'), findsOneWidget);
    expect(find.text('Musa Ali is a customer'), findsOneWidget);
    expect(find.text('An older message'), findsNothing);
    await tapOn(t, find.text('Show earlier messages'));
    expect(find.text('An older message'), findsOneWidget);
    await tapOn(t, find.text('Reply'));
    expect(find.text('musa@client.com'), findsOneWidget);
    expect(find.text('Copy to'), findsNothing);
    expect(find.text('Front Desk'), findsOneWidget); // the card under every email
    await tapOn(t, find.text('Send'));
    expect(find.text('Write a message first.'), findsOneWidget);
    web.types('<p>45,000 naira.</p>');
    await _settle(t);
    final first = _kept().last;
    expect((first['box'], first['thread'], first['to'], first['html']), ('prints', 'a1', 'musa@client.com', '<p>45,000 naira.</p>'));
    await tapOn(t, find.text('Send'));
    expect(_kept().last['draft'], 'd1'); // the same draft, not a second one
    expect(_sent().last, {'action': 'queue', 'draft': 'd1'});
    expect(find.byType(ComposePage), findsNothing);
    expect(find.textContaining('Sending to musa@client.com in'), findsOneWidget);
    await _wait(t);
    expect(_sent().last, {'action': 'sendNow', 'draft': 'd1'});
    expect(find.textContaining('Sending to'), findsNothing);
  });

  testWidgets('Undo stops an email before it goes and opens it again', (t) async {
    await openApp(t, '/admin/mail/new?to=a@b.com', over: _mail());
    await t.enterText(_line('Subject'), 'Hello');
    web.types('<p>Hi</p>');
    await tapOn(t, find.text('Send'));
    await tapOn(t, find.text('Undo'));
    expect(_sent().last, {'action': 'stop', 'draft': 'd1'});
    expect(find.byType(ComposePage), findsOneWidget);
    await _wait(t);
    expect(_sent().where((m) => m['action'] == 'sendNow'), isEmpty);
  });

  testWidgets('Leaving the app sends what is waiting at once', (t) async {
    await openApp(t, '/admin/mail/new?to=a@b.com', over: _mail());
    await t.enterText(_line('Subject'), 'Hello');
    web.types('<p>Hi</p>');
    await tapOn(t, find.text('Send'));
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pump();
    expect(_sent().last, {'action': 'sendNow', 'draft': 'd1'});
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await _wait(t);
  });

  testWidgets('An email is sent later, at the time chosen', (t) async {
    await openApp(t, '/admin/mail/new?to=a@b.com', over: _mail());
    await t.enterText(_line('Subject'), 'Hello');
    web.types('<p>Hi</p>');
    await tapOn(t, find.byTooltip('Send later'));
    await tapOn(t, find.text('Tomorrow morning'));
    expect(_sent().last['action'], 'queue');
    expect(_sent().last['at'], laterTimes().firstWhere((x) => x.label == 'Tomorrow morning').at);
    expect(find.text('It will be sent tomorrow, 8:00 AM.'), findsOneWidget);
    await _settle(t);
  });

  testWidgets('One that waits for its time can be looked at and stopped', (t) async {
    final draft = {'id': 'd1', 'box': 'prints', 'thread': null, 'to': 'a@b.com', 'cc': '', 'bcc': '', 'subject': 'Later', 'html': '<p>Hi</p>', 'files': [], 'sendMs': 1798480000000, 'sendWhen': 'tomorrow, 8:00 AM'};
    final over = _mail(draft: draft);
    await openApp(t, '/admin/mail/new?draft=d1', over: over);
    expect(find.text('It will be sent tomorrow, 8:00 AM'), findsOneWidget);
    expect(web.pages.last, '<head><p>As sent</p>');
    (over['/api/app/mail'] as Map)['draft'] = {...draft, 'sendMs': null};
    await tapOn(t, find.text('Stop and change it'));
    expect(_sent().last, {'action': 'stop', 'draft': 'd1'});
    expect(find.text('a@b.com'), findsOneWidget);
    expect(find.text('Send'), findsOneWidget);
  });

  testWidgets('Reply to all copies the others, a refusal is shown, and what was typed is kept', (t) async {
    await openApp(t, '/admin/mail/prints/a1', over: {..._mail(sender: 'yes', unread: false), _send: (400, {'error': 'That address refused an earlier email.'})});
    expect(posts.where((p) => p.$1 == '/api/admin/mail'), isEmpty);
    expect(find.textContaining('could not confirm'), findsNothing);
    await tapOn(t, find.byTooltip('More'));
    await tapOn(t, find.text('Reply to all'));
    expect(find.text('Copy to'), findsOneWidget);
    expect(find.text('shop@client.com'), findsOneWidget);
    web.types('<p>Half written</p>');
    await tapOn(t, find.text('Send'));
    expect(find.text('That address refused an earlier email.'), findsOneWidget);
    await _settle(t);
    web.types('<p>Half written, more</p>');
    await tapOn(t, find.byTooltip('Close'));
    await _settle(t);
    expect(_kept().last['html'], '<p>Half written, more</p>'); // leaving keeps the last words
  });

  testWidgets('An answer begun before goes on where it was', (t) async {
    final d = {'id': 'd7', 'box': 'prints', 'thread': 'a1', 'to': 'Musa Ali <musa@client.com>', 'cc': '', 'bcc': '', 'subject': '', 'html': '<p>Half</p>', 'files': []};
    await openApp(t, '/admin/mail/prints/a1', over: _mail(unread: false, threadDraft: {'id': 'd7'}, draft: d));
    await _down(t);
    await tapOn(t, find.text('You began an answer'));
    expect(web.pages.last, contains(r'\u003cp>Half\u003c/p>'));
    expect(find.text('Musa Ali'), findsOneWidget);
    await tapOn(t, find.text('Delete'));
    await tapOn(t, find.text('Delete').last);
    expect(_sent().last, {'action': 'drop', 'draft': 'd7'});
    expect(find.byType(ComposePage), findsNothing);
    await _settle(t);
  });

  testWidgets('A new email needs a person and a subject, and carries its files', (t) async {
    await openApp(t, '/admin/mail/new?scope=company', over: _mail());
    expect(find.text('prints@zulhacogroup.com'), findsNWidgets(2)); // a shared address first: From, and on the card
    await tapOn(t, find.text('Send'));
    expect(find.text('Add who it is for.'), findsOneWidget);
    await _settle(t);
    await t.enterText(_line('To'), 'hau');
    await _settle(t);
    await tapOn(t, find.text('hauwa@client.com'));
    expect(find.text('Hauwa Idris'), findsOneWidget);
    await t.enterText(_line('To'), 'wrong@');
    await tapOn(t, find.text('Send'));
    expect(find.text('This address does not look right: wrong@'), findsOneWidget);
    await tapOn(t, find.bySemanticsLabel('Remove wrong@'));
    await t.enterText(_line('Subject'), 'Hello');
    final was = (pickMailFiles, pickMailPictures); // the phone's own pickers
    addTearDown(() {
      pickMailFiles = was.$1;
      pickMailPictures = was.$2;
    });
    pickMailFiles = () async => [
          MailFile('quote.pdf', 4, () async => Uint8List.fromList([1, 2, 3, 4])),
          MailFile('film.mp4', 20 * 1048576, () async => Uint8List(0)),
        ];
    pickMailPictures = () async => [MailFile('photo.jpg', 4, () async => Uint8List.fromList([0xff, 0xd8, 0xff, 1]))];
    await tapOn(t, find.byTooltip('Attach files'));
    expect(find.text('quote.pdf'), findsOneWidget);
    expect(find.text('film.mp4'), findsNothing);
    expect(find.textContaining('up to 15 MB'), findsOneWidget);
    await tapOn(t, find.byTooltip('Picture'));
    expect(find.text('photo.jpg'), findsNothing); // it is in the words
    expect(web.scripts.last, startsWith('Z.picture("k1", "data:image/jpeg;base64,'));
    expect(posts.lastWhere((p) => p.$1.endsWith('/upload')).$2['contentType'], 'image/jpeg');
    await _settle(t); // the last message is gone from the top
    await tapOn(t, find.text('Send'));
    expect(_kept().last['to'], 'Hauwa Idris <hauwa@client.com>');
    expect(_kept().last['files'], [{'key': 'k1', 'receipt': 'r1'}, {'key': 'k1', 'receipt': 'r1'}]);
    await _wait(t);
  });

  testWidgets('The tools change the words, and a ready answer goes in', (t) async {
    await openApp(t, '/admin/mail/new', over: _mail());
    await tapOn(t, find.byTooltip('Bold'));
    expect(web.scripts.last, 'Z.run("bold", null)');
    await tapOn(t, find.byTooltip('Link'));
    await t.enterText(_field('Web address'), 'zulhacogroup.com');
    await t.pumpAndSettle();
    await tapOn(t, find.text('Add'));
    expect(web.scripts.last, 'Z.link("https://zulhacogroup.com", "zulhacogroup.com")');
    await tapOn(t, find.byTooltip('Ready answers'));
    await tapOn(t, find.text('Our prices'));
    expect(web.scripts.last, contains('Our prices'));
    expect(web.scripts.last, isNot(contains('<')));
    web.types('<p>Hi</p>');
    await tapOn(t, find.text('See how it looks'));
    expect(web.pages.last, '<head><p>As sent</p>');
    await tapOn(t, find.text('Dark'));
    expect(web.pages.last, contains('background:#1c1c1c'));
    await _settle(t);
  });

  testWidgets('A company email: taking it, giving it, notes, and a ready answer', (t) async {
    await openApp(t, '/admin/mail/prints/a1', over: _mail(unread: false, company: {'open': true, 'helper': null, 'notes': [{'id': 'n1', 'name': 'Hauwa', 'text': 'He pays late', 'mine': false, 'when': '9:00 AM'}]}));
    expect(find.text('Nobody is answering this yet'), findsOneWidget);
    await tapOn(t, find.text('Take it'));
    expect(_sent().last, {'action': 'assign', 'box': 'prints', 'id': 'a1'});
    await _settle(t);
    await tapOn(t, find.byTooltip('Give it to someone'));
    await tapOn(t, find.text('Hauwa Idris'));
    expect(_sent().last['uid'], 'u2');
    await _settle(t); // the message at the top is gone
    await _down(t);
    expect(find.textContaining('He pays late'), findsOneWidget);
    await tapOn(t, find.text('Add'));
    await t.enterText(_field('Your note'), 'Ask for a deposit');
    await t.pumpAndSettle();
    await tapOn(t, find.text('Add').last);
    expect(_sent().last, {'action': 'note', 'box': 'prints', 'id': 'a1', 'text': 'Ask for a deposit'});
    await _settle(t);
    await tapOn(t, find.byTooltip('Ready answers'));
    await tapOn(t, find.text('Our prices'));
    expect(find.byType(ComposePage), findsOneWidget);
    expect(web.scripts.last, contains('Our prices'));
  });

  testWidgets('An email is passed on, starred, hidden and blocked', (t) async {
    await openApp(t, '/admin/mail/prints/a1', over: _mail(unread: false));
    await tapOn(t, find.byTooltip('Star'));
    expect(_sent().last['action'], 'star');
    expect(find.byTooltip('Remove the star'), findsOneWidget);
    await tapOn(t, find.text('Forward'));
    expect(_sent().last, {'action': 'forward', 'box': 'prints', 'id': 'a1', 'msg': 'm1'});
    expect(find.byType(ComposePage), findsOneWidget);
    await tapOn(t, find.byTooltip('Close'));
    await _settle(t);
    await tapOn(t, find.byTooltip('More'));
    await tapOn(t, find.text('Block this sender'));
    expect(find.text('Block Musa Ali?'), findsOneWidget);
    await tapOn(t, find.text('Block'));
    expect(_sent().last['action'], 'block');
    expect(find.byType(MailThreadPage), findsNothing);
    await _settle(t);
  });

  testWidgets('Done leaves the conversation', (t) async {
    await openApp(t, '/admin/mail/mine', over: _mail(unread: false));
    await tapOn(t, find.text('500 flyers'));
    await tapOn(t, find.byTooltip('Done').last);
    expect(_sent().last['action'], 'done');
    expect(find.byType(MailThreadPage), findsNothing);
    await _settle(t);
  });

  testWidgets('One in the bin can come back', (t) async {
    await openApp(t, '/admin/mail/prints/a1', over: _mail(unread: false, place: 'bin'));
    expect(find.byTooltip('Delete'), findsNothing);
    await tapOn(t, find.byTooltip('Move to inbox'));
    expect(_sent().last['action'], 'inbox');
    await _settle(t);
  });

  test('What the writing page and the printed page are made of', () {
    final p = editorPage('</script><script>x()', '--fg:#000');
    expect('</script>'.allMatches(p), hasLength(1));
    expect(p, contains("default-src 'none'"));
    expect(safeLink('javascript:alert(1)'), isNull);
    expect(safeLink('sani@zulhacogroup.com'), 'mailto:sani@zulhacogroup.com');
    final page = printPage(jsonDecode(jsonEncode(_mail()['/api/app/mail/thread'])) as Map);
    expect(page, contains('<h1>500 flyers</h1>'));
    expect(page, contains('Files: logo.pdf'));
    expect((nameIn('Amina <A@b.com>'), emailIn('Amina <A@b.com>'), goodAddress('a@b')), ('Amina', 'a@b.com', false));
    expect(splitTo('a@b.com; c@d.com'), ['a@b.com', 'c@d.com']);
    const noon = 1798542000000; // Tuesday 29 Dec 2026, noon in Lagos
    expect(laterTimes(noon).map((x) => x.label), ['This evening', 'Tomorrow morning', 'Monday morning']);
    expect(laterTimes(noon)[1].at, lagosTime('2026-12-30', '08:00'));
    expect([dayLabel(noon, now: noon), dayLabel(noon - 86400000, now: noon), dayLabel(noon - 40 * 86400000, now: noon)], ['Today', 'Yesterday', 'November 2026']);
  });

  for (final href in ['/admin/mail', '/admin/mail/company', '/admin/mail/prints/a1', '/admin/mail/new?to=a@b.com']) {
    testWidgets('$href with big text and in the dark', (t) async {
      await openApp(t, href, scale: 1.6, b: Brightness.dark, over: _mail(company: {'open': true, 'helper': null, 'notes': []}));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Someone with no address is told so', (t) async {
    await openApp(t, '/admin/mail', over: {'/api/app/mail': {'mine': null, 'company': null, 'claims': [], 'noOwn': true}});
    expect(find.text('No address yet'), findsOneWidget);
    expect(find.byTooltip('New email'), findsNothing);
  });

  testWidgets('An email shows as designed, and its links open outside', (t) async {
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
