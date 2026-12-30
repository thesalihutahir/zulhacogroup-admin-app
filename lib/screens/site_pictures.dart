import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import '../ui/kit.dart';
import '../ui/pictures.dart';
import 'page.dart';

/// /admin/settings/pictures: the photos of finished work on the public home pages (SitePictures.jsx). Tap one to
/// replace it.
class SitePicturesPage extends StatefulWidget {
  const SitePicturesPage({super.key});
  @override
  State<SitePicturesPage> createState() => _SitePicturesPageState();
}

class _SitePicturesPageState extends State<SitePicturesPage> {
  String _busy = '';

  Future<void> _save(String id, String? url, Future<void> Function() reload) async {
    final api = ApiScope.read(context);
    if (await act(context, () => api.post('/api/admin/site-pictures', {'id': id, 'url': url}), done: 'The website shows it now.')) await reload();
  }

  Future<void> _replace(String id, Future<void> Function() reload) async {
    final f = await FilePicker.pickFile(type: FileType.image);
    if (f == null || !mounted) return;
    setState(() => _busy = id);
    String? url;
    await sendPictures(context, 'site', [f], (u) => url = u);
    if (url != null && mounted) await _save(id, url, reload);
    if (mounted) setState(() => _busy = '');
  }

  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/settings/pictures',
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/site-pictures') as Map),
        builder: (context, d, reload) {
          final c = C.of(context);
          Widget tile(int i, Map x) => ZCard(
                padding: const EdgeInsets.all(10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  AspectRatio(
                    aspectRatio: 4 / 3,
                    child: Semantics(
                      button: true,
                      label: 'Replace picture ${i + 1}: ${x['alt']}',
                      excludeSemantics: true,
                      child: GestureDetector(
                        onTap: _busy.isEmpty ? () => _replace('${x['id']}', reload) : null,
                        child: Stack(fit: StackFit.expand, children: [
                          WebPicture('${x['src']}'),
                          if (_busy == x['id'])
                            ColoredBox(color: c.page.withValues(alpha: .7), child: Center(child: CircularProgressIndicator(color: c.primary))),
                        ]),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(i == 0 ? 'Picture 1, the large one' : 'Picture ${i + 1}', style: T.sm.copyWith(fontSize: 13, color: c.muted)),
                  if (x['own'] == true) ...[
                    const SizedBox(height: 8),
                    ZButton('Put the first one back',
                        size: 'sm', variant: BtnVariant.ghost, onPressed: _busy.isEmpty ? () => _save('${x['id']}', null, reload) : null),
                  ],
                ]),
              );
          return [
            const PageHeader(
                title: 'Home page pictures', sub: 'Tap a picture to replace it. Never use one that shows a phone number or a private person’s name.'),
            for (final p in List<Map>.from(d['pages'] ?? const [])) ...[
              Text('${p['title']}', style: T.section.copyWith(fontSize: 17, color: c.fg)),
              for (final (r, _) in List.filled((List.from(p['pictures']).length + 1) ~/ 2, 0).indexed)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (var i = r * 2; i < r * 2 + 2; i++) ...[
                    if (i.isOdd) const SizedBox(width: 12),
                    Expanded(child: i < List.from(p['pictures']).length ? tile(i, List<Map>.from(p['pictures'])[i]) : const SizedBox()),
                  ],
                ]),
            ],
          ];
        },
      );
}
