import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';

/// Ready answers (Answers.jsx): short texts everyone who answers email can use. Gives back the one chosen.
/// [keep]: what is written now, to keep as a new one.
Future<Map?> answersSheet(BuildContext context, {String keep = ''}) => showZSheet<Map>(context, title: 'Ready answers', body: (_) => _Answers(keep));

class _Answers extends StatefulWidget {
  const _Answers(this.keep);
  final String keep;
  @override
  State<_Answers> createState() => _AnswersState();
}

class _AnswersState extends State<_Answers> {
  List<Map>? _list;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    List<Map>? got;
    await act(context, () async => got = List<Map>.from((await ApiScope.read(context).get('/api/admin/mail', {'answers': '1'}) as Map)['answers'] ?? const []));
    if (mounted) setState(() => _list = got ?? _list ?? const []);
  }

  Future<void> _run(Map<String, dynamic> body) async {
    if (await act(context, () => ApiScope.read(context).post('/api/admin/mail', body)) && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context), l = _list;
    if (l == null) return const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (l.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text('None yet. Write an answer you give often, then keep it here for everyone.', style: T.base.copyWith(color: c.muted)),
        ),
      for (final a in l)
        Row(children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(13),
              onTap: () => Navigator.of(context).pop(a),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${a['title']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: c.fg)),
                  Text('${a['text']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.sm.copyWith(fontSize: 13, color: c.muted)),
                ]),
              ),
            ),
          ),
          RoundButton('trash', label: 'Delete ${a['title']}', onTap: () async {
            final ok = await confirmSheet(context, title: 'Delete “${a['title']}”?', message: 'It goes for everyone.', confirmLabel: 'Delete', danger: true);
            if (ok && mounted) await _run({'action': 'dropAnswer', 'id': a['id']});
          }),
        ]),
      if (widget.keep.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: ZButton('Keep what I wrote', icon: 'plus', size: 'sm', variant: BtnVariant.soft, onPressed: () async {
            final title = await promptSheet(context, title: 'Keep as a ready answer', label: 'Short name', confirmLabel: 'Keep');
            if (title != null && title.trim().isNotEmpty && mounted) await _run({'action': 'saveAnswer', 'title': title.trim(), 'html': widget.keep});
          }),
        ),
    ]);
  }
}
