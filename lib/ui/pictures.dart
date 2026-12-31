import 'dart:math';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import 'kit.dart';

// Pictures for the website: sample pictures of a product (Prices) and the home pages' photos. As PicturePicker.jsx.

Uint8List _jpeg((Uint8List, int, int) p) => img.encodeJpg(
    img.Image.fromBytes(width: p.$2, height: p.$3, bytes: p.$1.buffer, numChannels: 4, order: img.ChannelOrder.rgba),
    quality: 82);

/// A light JPEG, at most 1400 px on its longer side, so the website opens fast on a phone (lib/shrink-picture.js).
Future<Uint8List> shrinkPicture(Uint8List bytes, {int side = 1400}) async {
  final whole = (await (await ui.instantiateImageCodec(bytes)).getNextFrame()).image;
  final k = min(1.0, side / max(whole.width, whole.height));
  final w = max(1, (whole.width * k).round()), h = max(1, (whole.height * k).round());
  final area = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), rec = ui.PictureRecorder();
  Canvas(rec)
    ..drawRect(area, Paint()..color = const Color(0xFFFFFFFF)) // a see-through logo keeps a clean background
    ..drawImageRect(whole, Rect.fromLTWH(0, 0, whole.width.toDouble(), whole.height.toDouble()), area, Paint()..filterQuality = FilterQuality.medium);
  final small = await rec.endRecording().toImage(w, h);
  whole.dispose();
  final raw = (await small.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  small.dispose();
  return compute(_jpeg, (raw.buffer.asUint8List(), w, h));
}

/// Sends chosen pictures to the website's public [folder] one after another, and gives each address to [onSent].
Future<void> sendPictures(BuildContext context, String folder, List<PlatformFile> files, void Function(String url) onSent) async {
  final api = ApiScope.read(context);
  for (final f in files) {
    try {
      final small = await shrinkPicture(await f.xFile.readAsBytes());
      final dot = f.name.lastIndexOf('.');
      onSent(await api.uploadContentImage(folder,
          name: '${dot > 0 ? f.name.substring(0, dot) : f.name}.jpg', size: small.length, bytes: Stream.value(small), contentType: 'image/jpeg'));
    } catch (_) {
      if (context.mounted) toast(context, '${f.name} did not upload. Check your network and try again.', error: true);
    }
  }
}

/// A square picture from the website.
class WebPicture extends StatelessWidget {
  const WebPicture(this.src, {super.key, this.radius = 16});
  final String src;
  final double radius;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: ColoredBox(
          color: C.of(context).panel,
          child: Image.network(src, fit: BoxFit.cover, width: double.infinity, height: double.infinity, errorBuilder: (_, _, _) => const SizedBox.expand()),
        ),
      );
}

/// Up to [max] pictures in a row of squares, with one square to add more. The first is the main one; tap another to
/// make it first.
class PicturePicker extends StatefulWidget {
  const PicturePicker({super.key, required this.label, this.hint, required this.folder, this.max = 4, this.cover, required this.value, required this.onChanged, this.onBusy});
  final String label, folder;
  final String? hint;
  final String? cover; // a word on the first picture, such as "Cover"
  final int max;
  final List<String> value;
  final ValueChanged<List<String>> onChanged;
  final ValueChanged<bool>? onBusy;
  @override
  State<PicturePicker> createState() => _PicturePickerState();
}

class _PicturePickerState extends State<PicturePicker> {
  int _sending = 0;

  Future<void> _add() async {
    final chosen = await FilePicker.pickFiles(type: FileType.image);
    if (!mounted) return;
    final files = chosen.take(widget.max - widget.value.length).toList();
    if (files.isEmpty) return;
    var all = [...widget.value];
    widget.onBusy?.call(true);
    setState(() => _sending = files.length);
    for (final f in files) {
      if (!mounted) return;
      await sendPictures(context, widget.folder, [f], (url) {
        // One removed meanwhile stays removed.
        all = [...widget.value, url].take(widget.max).toList();
        if (mounted) widget.onChanged(all);
      });
      if (mounted) setState(() => _sending--);
    }
    if (mounted) widget.onBusy?.call(false);
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context), v = widget.value;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.label, style: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w500, color: c.fg)),
      if (widget.hint != null) Text(widget.hint!, style: T.sm.copyWith(fontSize: 13, color: c.muted)),
      const SizedBox(height: 8),
      GridView.count(
        crossAxisCount: 3,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final (i, u) in v.indexed)
            Stack(children: [
              Positioned.fill(
                top: 8,
                right: 8,
                child: Semantics(
                  button: i > 0,
                  label: i > 0 ? 'Make picture ${i + 1} the first' : 'First picture',
                  child: GestureDetector(onTap: i == 0 ? null : () => widget.onChanged([u, ...v.where((x) => x != u)]), child: WebPicture(u)),
                ),
              ),
              if (widget.cover != null && i == 0)
                Positioned(
                  left: 6,
                  bottom: 6,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: c.band, borderRadius: BorderRadius.circular(999)),
                      child: Text(widget.cover!, style: T.sm.copyWith(fontSize: 12, fontWeight: FontWeight.w600, color: c.onBand)),
                    ),
                  ),
                ),
              Positioned(
                right: 0,
                top: 0,
                child: Semantics(
                  button: true,
                  label: 'Remove picture ${i + 1}',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => widget.onChanged([for (final x in v) if (x != u) x]),
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: Align(
                        alignment: Alignment.topRight,
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(color: c.fg, shape: BoxShape.circle),
                          alignment: Alignment.center,
                          child: ZIcon('close', size: 13, color: c.page),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          for (var i = 0; i < _sending; i++)
            Padding(
              padding: const EdgeInsets.only(top: 8, right: 8),
              child: DecoratedBox(
                decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(16)),
                child: Center(child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: c.primary))),
              ),
            ),
          if (v.length + _sending < widget.max)
            Padding(
              padding: const EdgeInsets.only(top: 8, right: 8),
              child: Semantics(
                button: true,
                label: 'Add a picture',
                excludeSemantics: true,
                child: Material(
                  color: Colors.transparent,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: c.line, width: 1.5)),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: _add,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        ZIcon('image', size: 22, color: c.link),
                        Text('Add', style: T.sm.copyWith(fontSize: 13, fontWeight: FontWeight.w500, color: c.fg)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ]);
  }
}
