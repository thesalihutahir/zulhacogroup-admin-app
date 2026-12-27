import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/format.dart';
import '../core/sound.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/rows.dart';
import 'page.dart';
import 'router.dart';
import 'scan.dart' show scanTarget;
import 'take_payment.dart';

/// Whether [text] can be a code we made (lib/core/counter.js readCode): a link behind a QR code, "ZG-PR-2026-0004 ·
/// K7M4 PX2R", or the 8 letters and numbers alone. Returns the kind of link ('o' order, 'r' receipt, '' typed).
String? readCode(String text) {
  final t = text.trim();
  final m = RegExp(r'/v/([orcp])/([^/?#]+)/([A-Za-z0-9]{8})(?:[/?#]|$)').firstMatch(t);
  if (m != null) return m.group(1);
  if (RegExp(r'^(ZG-[A-Z]{2}-\d{4}-\d+)[\s·.,:-]+([A-Z0-9]{4})\s*([A-Z0-9]{4})$').hasMatch(t.toUpperCase())) return 'o';
  return RegExp(r'^[A-Z2-9]{8}$').hasMatch(t.toUpperCase().replaceAll(RegExp(r'[\s-]'), '')) ? '' : null;
}

/// /admin/scan (HandOver.jsx): hand a finished job over: scan the code, type it, or check the phone number when there
/// is no code. [code]: look this one up at once. [job]: open "No code" with this job chosen.
/// Data: GET /api/app/handover, POST /api/admin/handover, POST /api/admin/orders/{id} close.
class HandOverPage extends StatefulWidget {
  const HandOverPage({super.key, this.code, this.job});
  final String? code, job;
  @override
  State<HandOverPage> createState() => _HandOverPageState();
}

class _HandOverPageState extends State<HandOverPage> {
  final _page = GlobalKey<DataPageState>();
  late String _tab = (widget.job ?? '').isNotEmpty ? 'none' : ((widget.code ?? '').isNotEmpty ? 'type' : 'scan');
  late final _code = TextEditingController(text: widget.code ?? '');
  final _phone = TextEditingController();
  String _reason = '', _how = 'scan', _error = '', _last = '';
  bool _busy = false, _started = false;
  Map? _job, _done;

  @override
  void initState() {
    super.initState();
    if (_code.text.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _find(_code.text, 'code'));
  }

  @override
  void dispose() {
    _code.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _find(String text, String how) async {
    setState(() => (_busy = true, _error = ''));
    try {
      final r = await ApiScope.read(context).post('/api/admin/handover', {'code': text}, idempotent: false);
      Sound.play('scan');
      if (mounted) setState(() => (_how = how, _job = Map.from(r['job'] as Map)));
    } catch (e) {
      Sound.play('error');
      if (mounted) setState(() => _error = '$e');
    }
    if (mounted) setState(() => _busy = false);
  }

  void _seen(String text) {
    // The same code stays in view for a while: it is looked up once.
    if (_busy || _job != null || text == _last) return;
    _last = text;
    final kind = readCode(text);
    if (kind == 'o' || kind == 'r') {
      _find(text, 'scan');
      return;
    }
    final page = scanTarget(text); // job labels and other codes on our own pages open their page
    if (page != null) {
      openHref(context, page);
    } else {
      setState(() => _error = 'That code is not one of ours.');
    }
  }

  Future<void> _close(Map<String, dynamic> body) async {
    final job = _job!;
    setState(() => (_busy = true, _error = ''));
    try {
      final r = await ApiScope.read(context).post('/api/admin/orders/${job['orderId']}', {'action': 'close', ...body});
      Sound.play('success');
      if (mounted) {
        setState(() => _done = {
              ...job,
              'owed': r['owed'],
              'at': DateTime.now().millisecondsSinceEpoch,
              'checked': body['how'] == 'phone' ? 'Phone number' : 'Collection code',
            });
      }
    } catch (e) {
      Sound.play('error');
      if (mounted) setState(() => _error = '$e');
    }
    if (mounted) setState(() => _busy = false);
  }

  void _reset([String? tab]) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _tab = tab ?? _tab;
      _job = _done = null;
      _error = _last = _reason = '';
      _code.clear();
      _phone.clear();
    });
  }

  Future<void> _pay() async {
    final job = _job!;
    if (!await takePayment(context, job) || !mounted) return;
    if (_tab == 'none') {
      _reset();
      await _page.currentState?.reload();
    } else {
      await _find(job['receipt'] != null ? '/v/r/${job['receipt']}/${job['code']}' : '/v/o/${job['ref']}/${job['code']}', _how);
    }
  }

  num get _owed => (_job?['owed'] as num?) ?? 0;

  @override
  Widget build(BuildContext context) => DataPage(
        key: _page,
        path: '/admin/scan',
        load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/handover') as Map),
        builder: (context, d, _) {
          final ready = List<Map>.from(d['ready'] ?? const []);
          if (!_started) {
            _started = true;
            if (_tab == 'none') _job = ready.where((x) => x['id'] == widget.job).firstOrNull;
          }
          if (_done != null) return _finished(d);
          final c = C.of(context), job = _job;
          return [
            const PageHeader(title: 'Hand over'),
            Choice(
              onCard: true,
              label: 'How will you check?',
              value: _tab,
              onChanged: _reset,
              options: const [(value: 'scan', label: 'Scan'), (value: 'type', label: 'Type code'), (value: 'none', label: 'No code')],
            ),
            if (_tab == 'scan' && job == null) _ScanBox(onCode: _seen, busy: _busy, onType: () => _reset('type')),
            if (_tab == 'type' && job == null) _typeCode(context),
            if (_tab == 'none') ..._noCode(context, ready, List.from(d['reasons'] ?? const []), d['canPay'] == true),
            if (_error.isNotEmpty) ErrorBox(_error),
            if (job != null && _tab != 'none') ...[
              ZCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('${job['name']}', style: T.lg.copyWith(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -.2, color: c.fg)),
                  Text('${'${job['what'] ?? ''}'.isEmpty ? '' : '${job['what']}. '}Code matches.', style: T.base.copyWith(color: c.muted)),
                  const SizedBox(height: 14),
                  MoneyLines(owesRows(job)),
                ]),
              ),
              if (job['state'] != 'ready') ...[
                Hint(job['state'] == 'done' ? 'This job was already handed over.' : 'This job is not marked Ready yet, so it cannot be handed over.'),
                ZButton('Open the job', block: true, variant: BtnVariant.outline, onPressed: () => openHref(context, '/admin/jobs/${job['id']}')),
              ] else if (_owed > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                      'If ${_first(job)} collects without paying, the ${naira(_owed)} stays on ${_first(job)}’s balance.',
                      style: T.base.copyWith(fontSize: 13.5, height: 1.4, color: c.muted)),
                ),
            ],
          ];
        },
        foot: (context, d, _) {
          if (_done != null) {
            return FootBar([
              ZButton('Next one', block: true, variant: BtnVariant.outline, onPressed: () {
                _reset('scan');
                _page.currentState?.reload();
              }),
              ZButton('Back to jobs', block: true, onPressed: () => openHref(context, '/admin/jobs', tab: true)),
            ]);
          }
          final job = _job;
          if (job == null || (_tab != 'none' && job['state'] != 'ready') || (_tab == 'none' && '${job['phoneEnd'] ?? ''}'.isEmpty)) return null;
          final pay = _owed > 0 && d['canPay'] == true;
          final ok = _tab != 'none' || (_ends(job) && _reason.isNotEmpty);
          return FootBar([
            ZButton('Hand over',
                block: true,
                variant: pay ? BtnVariant.outline : BtnVariant.primary,
                loading: _busy,
                onPressed: !ok
                    ? null
                    : () => _close(_tab == 'none'
                        ? {'how': 'phone', 'phone': _phone.text, 'reason': _reason}
                        : {'how': _how, 'code': job['code'], 'receipt': job['receipt']})),
            if (pay) ZButton('Take ${naira(_owed)}', block: true, onPressed: _busy ? null : _pay),
          ]);
        },
      );

  static String _first(Map job) => '${job['name'] ?? ''}'.split(' ').first;
  String get _digits => _phone.text.replaceAll(RegExp(r'\D'), '');
  bool _ends(Map job) => _digits.length >= 10 && _digits.endsWith('${job['phoneEnd']}');

  List<Widget> _finished(Map d) {
    final done = _done!, owed = (done['owed'] as num?) ?? 0;
    return [
      PageHeader(close: true, onBack: () => openHref(context, '/admin/jobs', tab: true)),
      const SizedBox(height: 2),
      DoneMark('Handed over', [done['name'], done['what']].where((x) => '${x ?? ''}'.isNotEmpty).join(', '), icon: 'check'),
      const SizedBox(height: 4),
      ZCard(
        child: MoneyLines([
          ('Handed over by', '${'${d['me'] ?? ''}'.split(' ').first}, ${fmtWhen(done['at'] as int)}', false),
          ('Checked with', '${done['checked']}', false),
          ('Still owed', owed > 0 ? naira(owed) : 'Nothing', owed > 0),
        ]),
      ),
      if (owed > 0) Hint('The balance is now under ${done['name']}’s name and on the Owed to us list.'),
    ];
  }

  Widget _typeCode(BuildContext context) {
    final c = C.of(context), ok = readCode(_code.text) != null;
    return SoftFields(
      child: ZCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Field(
            label: 'Collection code',
            hint: 'The 8 letters and numbers on the receipt or in the customer’s account.',
            child: TextField(
              controller: _code,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              onChanged: (_) => setState(() => _error = ''),
              onSubmitted: (_) => ok ? _find(_code.text, 'code') : null,
              style: T.title.copyWith(fontSize: 24, height: 1.25, letterSpacing: 1.9, color: c.fg),
              decoration: zInputDecoration(context, hint: 'K7M4 PX2R'),
            ),
          ),
          const SizedBox(height: 16),
          ZButton('Find the job', block: true, loading: _busy, onPressed: ok ? () => _find(_code.text, 'code') : null),
        ]),
      ),
    );
  }

  List<Widget> _noCode(BuildContext context, List<Map> ready, List reasons, bool canPay) {
    final c = C.of(context), job = _job;
    if (ready.isEmpty) {
      return [
        ZCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('No job is ready to collect.', style: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: c.fg)),
            const SizedBox(height: 4),
            Text('A job shows here once production marks it Ready.', style: T.base.copyWith(color: c.muted)),
          ]),
        ),
      ];
    }
    final end = '${job?['phoneEnd'] ?? ''}';
    const gap = SizedBox(height: 16);
    return [
      SoftFields(
        child: ZCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Field(
              label: 'Customer or job',
              child: ZSelect(
                value: '${job?['id'] ?? ''}',
                title: 'Customer or job',
                placeholder: 'Choose the job',
                options: [for (final x in ready) (value: '${x['id']}', label: [x['name'], x['what']].where((v) => '${v ?? ''}'.isNotEmpty).join(', '))],
                hints: {for (final x in ready) '${x['id']}': '${x['ref'] ?? ''}'},
                onChanged: (v) => setState(() {
                  _job = ready.firstWhere((x) => x['id'] == v);
                  _phone.clear();
                  _error = '';
                }),
              ),
            ),
            if (job != null && end.isEmpty) ...[
              gap,
              Text('There is no phone number on this job, so it needs its code. Open the job to see the receipt.',
                  style: T.base.copyWith(color: toneColorsOf(context, 'warning').$2)),
            ],
            if (job != null && end.isNotEmpty) ...[
              gap,
              Field(
                label: 'Number they gave',
                hint: 'Ask for the full number. It must end in $end.',
                error: _digits.length >= 10 && !_ends(job) ? 'That does not match. The number on the job ends in $end.' : null,
                child: ZInput(controller: _phone, keyboard: TextInputType.phone, onChanged: (_) => setState(() {})),
              ),
              gap,
              Field(
                label: 'Why is there no code?',
                child: ZSelect(
                  value: _reason,
                  title: 'Why is there no code?',
                  placeholder: 'Choose a reason',
                  options: [for (final x in reasons) (value: '$x', label: '$x')],
                  onChanged: (v) => setState(() => _reason = v),
                ),
              ),
              gap,
              MoneyLines(owesRows(job)),
            ],
          ]),
        ),
      ),
      if (job != null && end.isNotEmpty) const Hint('Your name, the time and the reason are saved with this job.', icon: 'shield'),
    ];
  }
}

/// The camera in a dark box with a white frame. It opens by itself, and says so in words when it cannot.
class _ScanBox extends StatefulWidget {
  const _ScanBox({required this.onCode, required this.busy, required this.onType});
  final ValueChanged<String> onCode;
  final bool busy;
  final VoidCallback onType;
  @override
  State<_ScanBox> createState() => _ScanBoxState();
}

class _ScanBoxState extends State<_ScanBox> {
  final _cam = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _denied = false;

  @override
  void dispose() {
    _cam.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final line = T.base.copyWith(fontSize: 13.5, color: Colors.white.withValues(alpha: .85));
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        height: 262,
        color: c.menu,
        child: _denied
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('The camera is blocked. Allow it in the phone settings, or type the code.', textAlign: TextAlign.center, style: line),
                    const SizedBox(height: 16),
                    ZButton('Type the code', onPressed: widget.onType),
                  ]),
                ),
              )
            : Stack(alignment: Alignment.center, children: [
                Positioned.fill(
                  child: MobileScanner(
                    controller: _cam,
                    onDetect: (cap) {
                      final raw = cap.barcodes.firstOrNull?.rawValue;
                      if (raw != null) widget.onCode(raw);
                    },
                    placeholderBuilder: (_) => const SizedBox.shrink(),
                    errorBuilder: (context, e) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) setState(() => _denied = true);
                      });
                      return const SizedBox.shrink();
                    },
                  ),
                ),
                IgnorePointer(
                  child: Container(
                    width: 168,
                    height: 168,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(26), border: Border.all(color: Colors.white, width: 3)),
                  ),
                ),
                Positioned(bottom: 14, child: Text(widget.busy ? 'Checking the code' : 'Point at the code on the receipt', style: line)),
              ]),
      ),
    );
  }
}
