import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../core/widgets.dart';
import 'kit.dart';

/// PrintButton.jsx: Print opens the phone's print screen; Download saves the A4 PDF with a clear file name.
/// [build] makes the PDF (lib/ui/doc_pdf.dart) the moment it is needed.
class PrintButtons extends StatefulWidget {
  const PrintButtons({super.key, required this.build, required this.fileName, this.label = 'Print', this.download = true});
  final Future<Uint8List> Function() build;
  final String fileName;
  final String label;
  final bool download;
  @override
  State<PrintButtons> createState() => _PrintButtonsState();
}

class _PrintButtonsState extends State<PrintButtons> {
  bool _busy = false;

  Future<void> _print() async {
    final ok = await act(context, () async {
      final bytes = await widget.build();
      await Printing.layoutPdf(onLayout: (_) async => bytes, name: widget.fileName.replaceAll('.pdf', ''));
    });
    if (!ok && mounted) toast(context, 'Printing did not start. Try Download PDF instead.', error: true);
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    await act(context, () async {
      final bytes = await widget.build();
      await FilePicker.saveFile(fileName: widget.fileName, bytes: bytes, mimeType: 'application/pdf');
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      ZButton(widget.label, size: 'sm', icon: 'printer', variant: BtnVariant.outline, onPressed: _print),
      if (widget.download)
        ZButton(_busy ? 'Preparing…' : 'Download PDF', size: 'sm', icon: 'download', loading: _busy, onPressed: _busy ? null : _save),
    ],
  );
}
