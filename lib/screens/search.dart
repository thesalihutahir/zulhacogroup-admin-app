import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../ui/kit.dart';
import 'router.dart';

/// Quick search, as the website's (CommandPalette): pages from the person's menu, plus requests,
/// orders, invoices, customers, people and tasks from /api/admin/search.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _q = TextEditingController();
  Timer? _t;
  List<Map> _remote = [];
  bool _busy = false;

  @override
  void dispose() {
    _t?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _changed(String v) {
    _t?.cancel();
    setState(() {});
    if (v.trim().length < 2) {
      setState(() {
        _remote = [];
        _busy = false;
      });
      return;
    }
    setState(() => _busy = true);
    _t = Timer(const Duration(milliseconds: 320), () async {
      try {
        final r = await ApiScope.read(context).get('/api/admin/search', {'q': v.trim()});
        if (mounted && _q.text == v) setState(() => _remote = List<Map>.from(r['results'] ?? []));
      } catch (_) {
        if (mounted) setState(() => _remote = []);
      }
      if (mounted) setState(() => _busy = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final q = _q.text.trim().toLowerCase();
    final menu = List<Map>.from(ApiScope.of(context).me?['menu'] ?? []);
    final pages = menu
        .where((i) => q.isEmpty || '${i['label']}'.toLowerCase().contains(q))
        .take(6)
        .map((i) => {'type': 'Go to', 'title': i['label'], 'subtitle': i['section'], 'href': i['href'], 'icon': i['icon']});
    final all = [..._remote, ...pages];
    return Scaffold(
      backgroundColor: c.card,
      body: SafeArea(
        child: Column(children: [
          Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
            child: Row(children: [
              ZIcon('search', size: 20, color: c.muted),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _q,
                  autofocus: true,
                  onChanged: _changed,
                  style: T.base.copyWith(fontSize: 16, color: c.fg),
                  decoration: InputDecoration(
                    hintText: 'Search requests, orders, invoices, people…',
                    hintStyle: T.base.copyWith(fontSize: 16, color: c.muted),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(foregroundColor: c.muted, textStyle: T.sm),
                child: const Text('Close'),
              ),
            ]),
          ),
          Expanded(
            child: all.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      _busy ? 'Searching…' : (q.length < 2 ? 'Type at least two letters.' : 'Nothing found.'),
                      textAlign: TextAlign.center,
                      style: T.base.copyWith(color: c.muted),
                    ),
                  )
                : ListView(padding: const EdgeInsets.all(8), children: [
                    for (final r in all)
                      InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          Navigator.of(context).pop();
                          openHref(context, '${r['href']}');
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          child: Row(children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(12)),
                              alignment: Alignment.center,
                              child: r['icon'] != null
                                  ? ZIcon('${r['icon']}', size: 18, color: c.fg)
                                  : Text('${r['type']}', style: TextStyle(fontSize: 11, color: c.muted)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${r['title'] ?? ''}', overflow: TextOverflow.ellipsis, style: T.base.copyWith(color: c.fg)),
                                if ((r['subtitle'] ?? '') != '')
                                  Text('${r['subtitle']}', overflow: TextOverflow.ellipsis, style: T.sm.copyWith(color: c.muted)),
                              ]),
                            ),
                            const SizedBox(width: 8),
                            Text('${r['type'] ?? ''}', style: T.xs.copyWith(color: c.muted)),
                          ]),
                        ),
                      ),
                    if (_busy) Padding(padding: const EdgeInsets.all(8), child: Text('Searching…', textAlign: TextAlign.center, style: T.xs.copyWith(color: c.muted))),
                  ]),
          ),
        ]),
      ),
    );
  }
}
