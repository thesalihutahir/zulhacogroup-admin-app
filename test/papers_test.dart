import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zulhaco_admin/core/api.dart';
import 'package:zulhaco_admin/main.dart';
import 'package:zulhaco_admin/ui/paper_buttons.dart';

/// Papers come from the website as finished PDFs; the app only saves, prints or shares them.
void main() {
  final asked = <Uri>[], printing = <MethodCall>[];
  var refuse = false;

  Future<void> show(WidgetTester t, Widget Function(BuildContext) body) async {
    asked.clear();
    printing.clear();
    final api = Api(client: MockClient((r) async {
      asked.add(r.url);
      return refuse
          ? http.Response(jsonEncode({'error': 'You do not have access to this paper.'}), 403)
          : http.Response.bytes(utf8.encode('%PDF-1.7'), 200,
              headers: {'content-type': 'application/pdf', 'content-disposition': 'inline; filename="Zulhaco-Prints_Slip_RCT-2026-0001.pdf"'});
    }));
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('net.nfet.printing'), (c) async {
      printing.add(c);
      return 1;
    });
    await t.pumpWidget(ApiScope(api: api, child: MaterialApp(home: Scaffold(body: Builder(builder: body)))));
  }

  testWidgets('Share hands over the website’s own file, by its own name', (t) async {
    refuse = false;
    await show(t, (_) => const PaperButtons(href: '/api/papers/invoice/INV-2026-0001?view=receipt', slip: '/api/papers/invoice/INV-2026-0001?view=slip'));
    expect(find.text('Print slip'), findsOneWidget);
    await t.runAsync(() async {
      await t.tap(find.text('Share'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await t.pumpAndSettle();
    expect('${asked.single.path}?${asked.single.query}', '/api/papers/invoice/INV-2026-0001?view=receipt');
    expect(printing.single.method, 'sharePdf');
    expect((printing.single.arguments as Map)['name'], 'Zulhaco-Prints_Slip_RCT-2026-0001.pdf');
  });

  testWidgets('A paper you may not open says so, and nothing is shared', (t) async {
    refuse = true;
    await show(t, (_) => const PaperButtons(href: '/api/papers/list/owed'));
    await t.runAsync(() async {
      await t.tap(find.text('Share'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('You do not have access to this paper.'), findsOneWidget);
    expect(printing, isEmpty);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('The sheets list the ways, with a spreadsheet where there is one', (t) async {
    refuse = false;
    await show(
        t,
        (c) => Column(children: [
              paperRound(c, title: 'Transactions', href: '/api/papers/list/transactions?kind=&q=', csv: '/api/admin/transactions?kind=&q='),
              TextButton(onPressed: () => receiptSheet(c, 'INV-2026-0001'), child: const Text('Take')),
            ]));
    await t.tap(find.byTooltip('Save or print'));
    await t.pumpAndSettle();
    for (final x in ['Download', 'Print', 'Share', 'Spreadsheet']) {
      expect(find.text(x), findsOneWidget);
    }
    await t.tap(find.byTooltip('Close'));
    await t.pumpAndSettle();
    await t.tap(find.text('Take'));
    await t.pumpAndSettle();
    expect(find.text('Slip'), findsOneWidget);
    expect(find.text('Full receipt'), findsOneWidget);
  });
}
