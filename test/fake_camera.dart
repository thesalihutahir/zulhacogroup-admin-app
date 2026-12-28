import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// A camera that shows a plain dark picture, so the Hand over page can be drawn without a phone.
/// [show] puts a code in front of it. [refuse]: it does not start, for this reason.
class FakeCamera extends MobileScannerPlatform {
  FakeCamera({this.refuse, this.view = const SizedBox.expand()});
  MobileScannerErrorCode? refuse;
  final Widget view;
  final _codes = StreamController<BarcodeCapture?>.broadcast();

  void show(String text, {Rect at = const Rect.fromLTWH(150, 150, 100, 100)}) => _codes.add(BarcodeCapture(
      size: const Size(400, 400),
      barcodes: [Barcode(rawValue: text, format: BarcodeFormat.qrCode, size: at.size, corners: [at.topLeft, at.topRight, at.bottomRight, at.bottomLeft])]));

  @override
  Stream<BarcodeCapture?> get barcodesStream => _codes.stream;
  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();
  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();
  @override
  Widget buildCameraView() => view;
  @override
  Future<MobileScannerViewAttributes> start(StartOptions startOptions) async {
    if (refuse != null) throw MobileScannerException(errorCode: refuse!);
    return const MobileScannerViewAttributes(cameraDirection: CameraFacing.back, currentTorchMode: TorchState.off, size: Size(400, 400));
  }
  @override
  Future<void> stop() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> updateScanWindow(Rect? window) async {}
  @override
  Future<void> dispose() async {}
}
