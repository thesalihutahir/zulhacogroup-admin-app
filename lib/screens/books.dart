import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import '../ui/doc.dart';
import '../ui/forms.dart';
import '../ui/doc_pdf.dart';
import '../ui/print_buttons.dart';
import '../ui/kit.dart';
import 'page.dart';

/// Saves a file the website offers as a download (an href such as "/api/admin/books?month=…") to the phone.
Future<void> saveDownload(BuildContext context, String href) async {
  final u = Uri.parse(href);
  final api = ApiScope.read(context);
  await act(context, () async {
    final f = await api.download(u.path, u.queryParameters.isEmpty ? null : u.queryParameters);
    await FilePicker.saveFile(fileName: f.name, bytes: f.bytes, mimeType: f.type);
  });
}

/// /admin/finance/books: one month's books for the Group or a division, as a document, with CSV downloads.
/// Data: GET /api/app/finance/books (loadBooksPage + booksBlocks, the same as the website page).
class BooksPage extends StatefulWidget {
  const BooksPage({super.key, this.query = const {}});
  final Map<String, String> query;
  @override
  State<BooksPage> createState() => _BooksPageState();
}

class _BooksPageState extends State<BooksPage> {
  final _page = GlobalKey<DataPageState>();
  late Map<String, String> _q = {for (final k in ['month', 'scope']) if (widget.query[k] != null) k: widget.query[k]!};
  bool _busy = false;

  void _go(String k, String v) {
    setState(() => _q = {..._q, k: v});
    _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/finance/books',
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/finance/books', _q) as Map),
        builder: (context, d, reload) {
          final c = C.of(context);
          return [
            const PageTitle('Monthly books',
                sub: 'Every book the company keeps, made from the ledger. They are prepared automatically on the last day of each '
                    'month at 11:30 pm and can be downloaded at any time.'),
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ZSelect(value: '${d['scope']}', title: 'Division', options: optsFrom(d['scopes']), onChanged: (v) => _go('scope', v)),
              const SizedBox(height: 12),
              ZSelect(value: '${d['month']}', title: 'Month', options: optsFrom(d['months']), onChanged: (v) => _go('month', v)),
              if (d['canPrepare'] == true) ...[
                const SizedBox(height: 12),
                ZButton(d['prepared'] == true ? 'Prepare again' : 'Prepare now',
                    size: 'sm',
                    variant: BtnVariant.soft,
                    loading: _busy,
                    onPressed: () async {
                      setState(() => _busy = true);
                      final ok = await act(context, () => ApiScope.read(context).post('/api/admin/books', {'month': d['month']}),
                          done: 'Books prepared.');
                      if (mounted) setState(() => _busy = false);
                      if (ok) await reload();
                    }),
              ],
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: PrintButtons(
                  fileName: '${Map.from(d['sheet'] ?? const {})['fileName'] ?? 'Books.pdf'}',
                  build: () => buildDocPdf(Map.from(d['sheet'] ?? const {}), booksParts(List<Map>.from(d['blocks'] ?? const []))),
                ),
              ),
            ]),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final b in List<Map>.from(d['badges'] ?? const [])) StatusPill('${b['label']}', tone: '${b['tone']}'),
            ]),
            ZCard(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Download as spreadsheets', style: T.base.copyWith(fontWeight: FontWeight.w500, color: c.ink)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final x in List<Map>.from(d['downloads'] ?? const []))
                    Material(
                      color: c.tint,
                      shape: const StadiumBorder(),
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () => saveDownload(context, '${x['href']}'),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          child: Text('${x['label']}', style: T.sm.copyWith(color: c.ink)),
                        ),
                      ),
                    ),
                ]),
              ]),
            ),
            if (d['check'] != null)
              Text.rich(
                TextSpan(style: T.sm.copyWith(color: c.muted), children: [
                  const TextSpan(text: 'Check code for this frozen copy: '),
                  TextSpan(text: '${d['check']}', style: TextStyle(fontWeight: FontWeight.w700, color: c.fg)),
                  const TextSpan(text: '. A printed copy with the same code matches these books.'),
                ]),
              ),
            DocSheet(sheet: Map.from(d['sheet'] ?? const {}), children: [
              for (final b in List<Map>.from(d['blocks'] ?? const [])) DocBlock(b),
            ]),
          ];
        },
      );
}

/// One block of a document made of display blocks (lib/core/books-view.js): cards, a section of parts, or a label.
class DocBlock extends StatelessWidget {
  const DocBlock(this.b, {super.key});
  final Map b;
  @override
  Widget build(BuildContext context) {
    final k = DocScope.of(context).colors;
    final base = TextStyle(fontFamily: 'Inter', fontSize: 13, height: 1.5, color: k.deep, fontFeatures: T.tabular);
    Widget label(String t) => Text(t, style: base.copyWith(fontSize: 12, fontWeight: FontWeight.w600));
    Widget table(Map p) => DocTable(
          columns: [for (final x in List.from(p['columns'] ?? const [])) '$x'],
          rows: [
            for (final r in List<List>.from(p['rows'] ?? const [])) [for (final x in r) '$x'],
          ],
          empty: '${p['empty'] ?? 'None'}',
        );
    Widget part(Map p) => switch ('${p['kind']}') {
          'soft' => Text('${p['text']}', style: base.copyWith(color: k.muted)),
          'meta' => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final m in List<List>.from(p['items'] ?? const [])) ...[Text('${m[0]}', style: base), Text('${m[1]}', style: base)],
            ]),
          _ when p['label'] != null => Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(padding: const EdgeInsets.only(bottom: 4), child: label('${p['label']}')),
                table(p),
              ]),
            ),
          _ => table(p),
        };
    return switch ('${b['kind']}') {
      'cards' => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, x) in List<Map>.from(b['items'] ?? const []).indexed) ...[
            if (i > 0) const SizedBox(height: 12),
            DocCard(
              label: '${x['label']}',
              child: Text('${x['value']}', style: base.copyWith(fontSize: 18, height: 24 / 18, fontWeight: FontWeight.w600)),
            ),
          ],
        ]),
      'label' => label('${b['text']}'),
      _ => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DocHeading('${b['heading']}'),
          for (final p in List<Map>.from(b['parts'] ?? const [])) part(p),
        ]),
    };
  }
}
