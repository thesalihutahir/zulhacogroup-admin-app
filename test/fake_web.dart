import 'package:flutter/widgets.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

/// Stands in for Android's web view: remembers the pages it was given and answers with a height.
class FakeWeb extends WebViewPlatform {
  FakeWeb(this.height);
  static const view = ValueKey('web');
  static FakeWeb install({required int height}) => WebViewPlatform.instance = FakeWeb(height);
  final int height;
  final pages = <String>[];
  late _Controller _c;
  late NavigationRequestCallback _ask;

  Future<String> asks(String url) async => (await _ask(NavigationRequest(url: url, isMainFrame: true))).name;
  void says(int h) => _c.channel?.onMessageReceived(JavaScriptMessage(message: '$h'));

  @override
  PlatformWebViewController createPlatformWebViewController(PlatformWebViewControllerCreationParams params) => _c = _Controller(params, this);
  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(PlatformNavigationDelegateCreationParams params) => _Delegate(params, this);
  @override
  PlatformWebViewWidget createPlatformWebViewWidget(PlatformWebViewWidgetCreationParams params) => _View(params);
}

class _Controller extends PlatformWebViewController {
  _Controller(super.params, this.web) : super.implementation();
  final FakeWeb web;
  JavaScriptChannelParams? channel;
  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {}
  @override
  Future<void> setBackgroundColor(Color color) async {}
  @override
  Future<void> enableZoom(bool enabled) async {}
  @override
  Future<void> setPlatformNavigationDelegate(PlatformNavigationDelegate handler) async {}
  @override
  Future<void> addJavaScriptChannel(JavaScriptChannelParams p) async => channel = p;
  @override
  Future<void> runJavaScript(String script) async {}
  @override
  Future<void> loadHtmlString(String html, {String? baseUrl}) async {
    web.pages.add(html);
    WidgetsBinding.instance.addPostFrameCallback((_) => channel?.onMessageReceived(JavaScriptMessage(message: '${web.height}')));
  }
}

class _Delegate extends PlatformNavigationDelegate {
  _Delegate(super.params, this.web) : super.implementation();
  final FakeWeb web;
  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback f) async => web._ask = f;
  @override
  Future<void> setOnPageStarted(PageEventCallback f) async {}
  @override
  Future<void> setOnPageFinished(PageEventCallback f) async {}
  @override
  Future<void> setOnProgress(ProgressCallback f) async {}
  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback f) async {}
}

class _View extends PlatformWebViewWidget {
  _View(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const SizedBox.expand(key: FakeWeb.view);
}
