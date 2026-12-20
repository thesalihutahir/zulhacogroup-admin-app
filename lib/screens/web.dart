import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/config.dart';
import '../main.dart';

/// A page of the web admin inside the app, signed in with the app's own session (set as the website's cookie).
/// Used for every module that has no native screen yet: quotes, invoices, finance, people, settings, and so on.
class WebPage extends StatefulWidget {
  const WebPage({super.key, required this.path, this.title});
  final String path;
  final String? title;
  @override
  State<WebPage> createState() => _WebPageState();
}

class _WebPageState extends State<WebPage> {
  late final WebViewController _c;
  final _host = Uri.parse(siteUrl).host;
  int _progress = 0;
  String? _title;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (p) => mounted ? setState(() => _progress = p) : null,
        onPageFinished: (_) async {
          final t = await _c.getTitle();
          if (mounted) setState(() => _title = t?.replaceAll(RegExp(r'\s*[|·–-]\s*Zulhaco.*$'), ''));
        },
        onNavigationRequest: _route,
      ));
    _open();
  }

  Future<void> _open() async {
    final token = ApiScope.read(context).token;
    if (token != null) {
      await WebViewCookieManager()
          .setCookie(WebViewCookie(name: 'zg_session', value: token, domain: _host, path: '/'));
    }
    await _c.loadRequest(Uri.parse(siteUrl).resolve(widget.path));
    if (mounted) setState(() => _ready = true);
  }

  /// Stay on the website; hand phone numbers, WhatsApp, email and other sites to the phone's own apps.
  NavigationDecision _route(NavigationRequest r) {
    final u = Uri.tryParse(r.url);
    if (u == null) return NavigationDecision.prevent;
    if ((u.scheme == 'https' || u.scheme == 'http') && u.host == _host) {
      if (u.path == '/admin/login') {
        // The website asked for a new sign-in: the app's session has ended.
        ApiScope.read(context).signOut();
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
        return NavigationDecision.prevent;
      }
      return NavigationDecision.navigate;
    }
    if (u.scheme == 'about' || u.scheme == 'data' || u.scheme == 'blob') return NavigationDecision.navigate;
    launchUrl(u, mode: LaunchMode.externalApplication);
    return NavigationDecision.prevent;
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          if (await _c.canGoBack()) {
            await _c.goBack();
          } else if (context.mounted) {
            Navigator.of(context).pop();
          }
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(_title?.isNotEmpty == true ? _title! : (widget.title ?? ''), overflow: TextOverflow.ellipsis),
            actions: [IconButton(tooltip: 'Reload', icon: const Icon(Icons.refresh), onPressed: () => _c.reload())],
            bottom: _progress < 100
                ? PreferredSize(
                    preferredSize: const Size.fromHeight(2),
                    child: LinearProgressIndicator(value: _progress / 100, minHeight: 2))
                : null,
          ),
          body: _ready ? WebViewWidget(controller: _c) : const Center(child: CircularProgressIndicator()),
        ),
      );
}

void openWeb(BuildContext context, String path, {String? title}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => WebPage(path: path, title: title)));
