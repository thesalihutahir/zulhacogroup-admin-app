import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/config.dart';
import 'links.dart';
import 'web.dart';

/// Scan a Zulhaco QR code: a job label, a collection code (/v/o/…), or a document check (/v/r|c|p/…).
/// Only codes that point at our own website are opened; anything else is shown as text.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});
  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _c = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _done = false;

  Future<void> _onDetect(BarcodeCapture cap) async {
    if (_done) return;
    final raw = cap.barcodes.firstOrNull?.rawValue;
    if (raw == null) return;
    _done = true;
    await _c.stop();
    if (!mounted) return;
    final u = Uri.tryParse(raw);
    final ours = u != null && u.host == Uri.parse(siteUrl).host && (u.scheme == 'https' || u.scheme == 'http');
    if (ours) {
      final path = u.hasQuery ? '${u.path}?${u.query}' : u.path;
      final nav = Navigator.of(context);
      if (u.path.startsWith('/admin/')) {
        nav.pop();
        await openAdminLink(nav.context, path);
      } else {
        nav.pushReplacement(MaterialPageRoute(builder: (_) => WebPage(path: path, title: 'Scanned code')));
      }
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Not a Zulhaco code'),
        content: SelectableText(raw),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ),
    );
    _done = false;
    await _c.start();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Scan a code'), actions: [
          IconButton(tooltip: 'Torch', icon: const Icon(Icons.flashlight_on_outlined), onPressed: () => _c.toggleTorch()),
        ]),
        body: Stack(children: [
          MobileScanner(controller: _c, onDetect: _onDetect),
          Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(border: Border.all(color: Colors.white, width: 3), borderRadius: BorderRadius.circular(20)),
            ),
          ),
          const Positioned(
            left: 24,
            right: 24,
            bottom: 40,
            child: Text('Point the camera at a job label, collection code or document QR code.',
                textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w500)),
          ),
        ]),
      );
}
