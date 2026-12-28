// Saving, printing and sharing a paper (components/docs/PaperButtons.jsx). Every paper is a PDF the website draws
// (GET /api/papers/<kind>/<id>), so the file is the same one the website gives.
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../core/widgets.dart';
import '../main.dart';
import '../screens/books.dart' show saveDownload;
import 'forms.dart';
import 'kit.dart';
import 'rows.dart';

enum PaperWay { save, print, share }

Future<void> usePaper(BuildContext context, PaperWay way, String href) async {
  final u = Uri.parse(href), api = ApiScope.read(context);
  await act(context, () async {
    final f = await api.download(u.path, u.queryParameters.isEmpty ? null : u.queryParameters);
    switch (way) {
      case PaperWay.save:
        await FilePicker.saveFile(fileName: f.name, bytes: f.bytes, mimeType: 'application/pdf');
      case PaperWay.print:
        await Printing.layoutPdf(onLayout: (_) async => f.bytes, name: f.name.replaceAll('.pdf', ''));
      case PaperWay.share:
        await Printing.sharePdf(bytes: f.bytes, filename: f.name);
    }
  });
}

/// Download, Print and Share for one paper. [slip]: the same payment on the counter's roll printer.
class PaperButtons extends StatefulWidget {
  const PaperButtons({super.key, required this.href, this.slip, this.printLabel = 'Print'});
  final String href, printLabel;
  final String? slip;
  @override
  State<PaperButtons> createState() => _PaperButtonsState();
}

class _PaperButtonsState extends State<PaperButtons> {
  String _busy = '';

  Widget _btn(String icon, String label, PaperWay way, {String? to, BtnVariant look = BtnVariant.outline}) => ZButton(
        label,
        size: 'sm',
        icon: icon,
        variant: look,
        loading: _busy == label,
        onPressed: _busy.isNotEmpty
            ? null
            : () async {
                setState(() => _busy = label);
                await usePaper(context, way, to ?? widget.href);
                if (mounted) setState(() => _busy = '');
              },
      );

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      _btn('download', 'Download', PaperWay.save, look: BtnVariant.primary),
      _btn('printer', widget.printLabel, PaperWay.print),
      if (widget.slip != null) _btn('receipt', 'Print slip', PaperWay.print, to: widget.slip),
      _btn('send', 'Share', PaperWay.share),
    ],
  );
}

/// The choices for one paper, from the bottom of the screen. [csv]: the same rows for a spreadsheet.
Future<void> paperSheet(BuildContext context, {required String title, required String href, String? csv}) => _sheet(context, title, [
      ('download', 'Download', 'Saves a PDF on this phone', (c) => usePaper(c, PaperWay.save, href)),
      ('printer', 'Print', 'Opens the print screen', (c) => usePaper(c, PaperWay.print, href)),
      ('send', 'Share', 'WhatsApp, email and others', (c) => usePaper(c, PaperWay.share, href)),
      if (csv != null) ('file', 'Spreadsheet', 'The same rows, for Excel', (c) => saveDownload(c, csv)),
    ]);

/// A payment just taken: the counter slip or the full receipt, straight to the printer.
Future<void> receiptSheet(BuildContext context, String invoiceNumber) {
  final paper = '/api/papers/invoice/${Uri.encodeComponent(invoiceNumber)}';
  return _sheet(context, 'Print the receipt', [
    ('receipt', 'Slip', 'For the small roll printer', (c) => usePaper(c, PaperWay.print, '$paper?view=slip')),
    ('file', 'Full receipt', 'Half a page (A5)', (c) => usePaper(c, PaperWay.print, '$paper?view=receipt')),
  ]);
}

Future<void> _sheet(BuildContext context, String title, List<(String, String, String, Future<void> Function(BuildContext))> ways) {
  var busy = '';
  return showZSheet<void>(
    context,
    title: title,
    body: (_) => StatefulBuilder(
      builder: (ctx, set) => Items(children: [
        for (final (icon, name, sub, run) in ways)
          Item(
            icon: icon,
            title: busy == name ? 'Preparing…' : name,
            sub: sub,
            onTap: () async {
              if (busy.isNotEmpty) return;
              set(() => busy = name);
              await run(ctx);
              if (ctx.mounted) set(() => busy = '');
            },
          ),
      ]),
    ),
  );
}

/// The round button in a page's header that opens [paperSheet].
RoundButton paperRound(BuildContext context,
        {required String title, required String href, String? csv, String icon = 'download', String label = 'Save or print', bool filled = true}) =>
    RoundButton(icon, label: label, filled: filled, onTap: () => paperSheet(context, title: title, href: href, csv: csv));
