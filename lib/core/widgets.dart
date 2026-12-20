import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'theme.dart';

class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, this.tone});
  final String label;
  final String? tone;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = toneColors(tone, Theme.of(context).brightness);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: fg)),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.action});
  final String text;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Row(children: [
          Expanded(child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
          ?action,
        ]),
      );
}

class Empty extends StatelessWidget {
  const Empty(this.text, {super.key, this.icon = Icons.inbox_outlined});
  final String text;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
        child: Column(children: [
          Icon(icon, size: 36, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(height: 10),
          Text(text, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ]),
      );
}

class ErrorRetry extends StatelessWidget {
  const ErrorRetry(this.error, this.retry, {super.key});
  final Object error;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.cloud_off_outlined, size: 36, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(height: 10),
          Text(error is ApiError ? error.toString() : 'Something went wrong.', textAlign: TextAlign.center),
          const SizedBox(height: 14),
          OutlinedButton(onPressed: retry, child: const Text('Try again')),
        ]),
      );
}

/// Loads data once, shows a spinner, an error with "Try again", or the content; pull down to refresh.
class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder});
  final Future<T> Function() load;
  final Widget Function(BuildContext, T, Future<void> Function() reload) builder;
  @override
  State<Loader<T>> createState() => LoaderState<T>();
}

class LoaderState<T> extends State<Loader<T>> {
  T? _data;
  Object? _err;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    setState(() => _busy = _data == null);
    try {
      final d = await widget.load();
      if (mounted) setState(() { _data = d; _err = null; _busy = false; });
    } catch (e) {
      if (mounted) setState(() { _err = e; _busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_busy) return const Center(child: CircularProgressIndicator());
    if (_data == null) return Center(child: ErrorRetry(_err ?? 'Error', reload));
    return RefreshIndicator(onRefresh: reload, child: widget.builder(context, _data as T, reload));
  }
}

void toast(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? Z.errorSolid : null,
      behavior: SnackBarBehavior.floating,
    ));
}

/// Runs a write, shows the website's message on failure, and returns whether it worked.
Future<bool> act(BuildContext context, Future<void> Function() fn, {String? done}) async {
  try {
    await fn();
    if (done != null && context.mounted) toast(context, done);
    return true;
  } catch (e) {
    if (context.mounted) toast(context, e.toString(), error: true);
    return false;
  }
}

Future<void> callNumber(String phone) => launchUrl(Uri(scheme: 'tel', path: phone));

/// Opens WhatsApp with a Nigerian number written either way (0803…, +234803…, 234803…).
Future<void> whatsapp(String phone, [String? text]) {
  var d = phone.replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('0') && d.length == 11) d = '234${d.substring(1)}';
  final q = text == null ? '' : '?text=${Uri.encodeComponent(text)}';
  return launchUrl(Uri.parse('https://wa.me/$d$q'), mode: LaunchMode.externalApplication);
}

class CardTile extends StatelessWidget {
  const CardTile({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(14)});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      );
}

/// A list row for a request or an order: reference + status, name, and a line of detail.
class JobRow extends StatelessWidget {
  const JobRow({super.key, required this.ref, required this.title, required this.sub, required this.status,
      required this.tone, this.trailing, this.onTap});
  final String ref, title, sub, status, tone;
  final String? trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return CardTile(
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(ref, style: TextStyle(fontSize: 12.5, color: muted, fontWeight: FontWeight.w500)),
          const Spacer(),
          Pill(status, tone: tone),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
              child: Text(title.isEmpty ? 'No name' : title,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis)),
          if (trailing != null) Text(trailing!, style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
        if (sub.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(sub, style: TextStyle(fontSize: 12.5, color: muted), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ]),
    );
  }
}

class KV extends StatelessWidget {
  const KV(this.k, this.v, {super.key});
  final String k, v;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 120,
              child: Text(k, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13))),
          Expanded(child: SelectableText(v)),
        ]),
      );
}

/// Ask for an optional note before a change, e.g. a status move. Returns null when cancelled.
Future<String?> askNote(BuildContext context, String title, {String hint = 'Note (optional)', bool required = false}) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, maxLines: 4, minLines: 2, decoration: InputDecoration(hintText: hint)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
            onPressed: () {
              if (required && c.text.trim().length < 2) return;
              Navigator.pop(ctx, c.text.trim());
            },
            child: const Text('Save')),
      ],
    ),
  );
}

/// Opens a link in the phone's browser.
Future<void> openExternal(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
