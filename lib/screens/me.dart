import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'page.dart';
import 'router.dart';

/// `h2` inside a card, as the website writes it (`!text-xl`, `!text-[1rem]`).
TextStyle _h2(BuildContext context, {double size = 18}) => (size == 18 ? T.xl : T.lg.copyWith(height: 1.1))
    .copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.03 * size, color: C.of(context).fg);

/// Label and value rows in a card with lines between (`dl.divide-y`).
class InfoRows extends StatelessWidget {
  const InfoRows(this.rows, {super.key, this.vPad = 14});
  final List<(String, String)> rows;
  final double vPad;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return ZCard(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(children: [
        for (var i = 0; i < rows.length; i++)
          Container(
            padding: EdgeInsets.symmetric(vertical: vPad),
            decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: c.line))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(rows[i].$1, style: T.sm.copyWith(color: c.muted)),
              const SizedBox(width: 16),
              Expanded(child: Text(rows[i].$2, textAlign: TextAlign.right, style: T.sm.copyWith(color: c.fg))),
            ]),
          ),
      ]),
    );
  }
}

/// /admin/me (MyProfile): picture, name, title, roles; employment details; your contact details.
/// Data: GET /api/app/me/profile. Saves with POST /api/admin/me; the picture goes to /api/me/avatar.
class MyProfilePage extends StatelessWidget {
  const MyProfilePage({super.key});
  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    return DataPage(
      path: '/admin/me',
      load: (_) async => Map<String, dynamic>.from(await api.get('/api/app/me/profile') as Map),
      builder: (context, d, reload) {
        final c = C.of(context);
        final me = Map<String, dynamic>.from(d['me'] ?? const {});
        final p = Map<String, dynamic>.from(d['profile'] ?? const {});
        String or(String? v) => (v ?? '').isEmpty ? 'Not set' : v!;
        return [
          const PageTitle('My profile'),
          ZCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AvatarPicker(name: '${me['name']}', src: me['photo'] as String?, uploaded: me['uploaded'] == true, onChanged: reload),
              const SizedBox(height: 16),
              Text('${me['name']}', style: T.xl.copyWith(color: c.fg)),
              Text('${me['title'] ?? ''}'.isEmpty ? 'No title set' : '${me['title']}', style: T.base.copyWith(color: c.muted, height: 1.5)),
              Text('${me['email'] ?? ''}', style: T.sm.copyWith(color: c.muted)),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [for (final r in (me['roles'] as List? ?? const [])) StatusPill('$r', dot: false)]),
            ]),
          ),
          InfoRows([
            ('Employed since', or(p['employmentDateLabel'])),
            ('Employment type', or(p['employmentType'])),
            ('Reports to', or(d['managerName'])),
          ]),
          _ContactDetails(profile: p),
        ];
      },
    );
  }
}

class _ContactDetails extends StatefulWidget {
  const _ContactDetails({required this.profile});
  final Map profile;
  @override
  State<_ContactDetails> createState() => _ContactDetailsState();
}

class _ContactDetailsState extends State<_ContactDetails> {
  late final phone = TextEditingController(text: '${widget.profile['phone'] ?? ''}');
  late final eName = TextEditingController(text: '${widget.profile['emergencyName'] ?? ''}');
  late final ePhone = TextEditingController(text: '${widget.profile['emergencyPhone'] ?? ''}');
  bool busy = false;
  @override
  void dispose() {
    phone.dispose();
    eName.dispose();
    ePhone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ZCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Your contact details', style: _h2(context, size: 16)),
          const SizedBox(height: 16),
          Field(label: 'Phone', child: ZInput(controller: phone, keyboard: TextInputType.phone)),
          const SizedBox(height: 16),
          Field(label: 'Emergency contact name', child: ZInput(controller: eName)),
          const SizedBox(height: 16),
          Field(label: 'Emergency contact phone', child: ZInput(controller: ePhone, keyboard: TextInputType.phone)),
          const SizedBox(height: 16),
          ZButton('Save details', loading: busy, onPressed: () async {
            setState(() => busy = true);
            await act(
                context,
                () => ApiScope.read(context)
                    .post('/api/admin/me', {'phone': phone.text, 'emergencyName': eName.text, 'emergencyPhone': ePhone.text}),
                done: 'Details saved.');
            if (mounted) setState(() => busy = false);
          }),
        ]),
      );
}

/// AvatarPicker: the picture with Add/Change photo and Remove. The photo is cropped to a centred square and
/// shrunk to 256 x 256 on the phone first, as the website does in the browser.
class AvatarPicker extends StatefulWidget {
  const AvatarPicker({super.key, required this.name, this.src, this.uploaded = false, this.onChanged});
  final String name;
  final String? src;
  final bool uploaded;
  final Future<void> Function()? onChanged;
  @override
  State<AvatarPicker> createState() => _AvatarPickerState();
}

class _AvatarPickerState extends State<AvatarPicker> {
  bool busy = false;

  static Future<Uint8List> _shrink(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final img = (await codec.getNextFrame()).image;
    final side = img.width < img.height ? img.width : img.height;
    final rec = ui.PictureRecorder();
    Canvas(rec).drawImageRect(
      img,
      Rect.fromLTWH((img.width - side) / 2, (img.height - side) / 2, side.toDouble(), side.toDouble()),
      const Rect.fromLTWH(0, 0, 256, 256),
      Paint()..filterQuality = FilterQuality.high,
    );
    final out = await rec.endRecording().toImage(256, 256);
    final png = await out.toByteData(format: ui.ImageByteFormat.png);
    return png!.buffer.asUint8List();
  }

  Future<void> _pick() async {
    final f = await FilePicker.pickFile(type: FileType.image);
    if (f == null || !mounted) return;
    setState(() => busy = true);
    final api = ApiScope.read(context);
    final ok = await act(context, () async {
      final Uint8List small;
      try {
        small = await _shrink(await f.xFile.readAsBytes());
      } catch (_) {
        throw ApiError('That file is not a picture this device can read.');
      }
      await api.postBytes('/api/me/avatar', small, 'image/png');
      await api.refreshMe();
    }, done: 'Profile picture updated.');
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) await widget.onChanged?.call();
  }

  Future<void> _remove() async {
    setState(() => busy = true);
    final api = ApiScope.read(context);
    final ok = await act(context, () async {
      await api.delete('/api/me/avatar');
      await api.refreshMe();
    }, done: 'Picture removed.');
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) await widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) => Row(children: [
        Avatar(name: widget.name, src: widget.src, size: 72),
        const SizedBox(width: 16),
        Expanded(
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            ZButton(widget.src != null ? 'Change photo' : 'Add photo', icon: 'image', size: 'sm', variant: BtnVariant.soft, loading: busy, onPressed: _pick),
            if (widget.uploaded) ZButton('Remove', size: 'sm', variant: BtnVariant.ghost, onPressed: busy ? null : _remove),
          ]),
        ),
      ]);
}

/// /admin/me/pay (MyPay): totals, Export as CSV, payslips. Data: GET /api/app/me/pay (kobo).
class MyPayPage extends StatelessWidget {
  const MyPayPage({super.key});
  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    return DataPage(
      path: '/admin/me/pay',
      load: (_) async => Map<String, dynamic>.from(await api.get('/api/app/me/pay') as Map),
      builder: (context, d, _) {
        final c = C.of(context);
        final t = Map<String, dynamic>.from(d['totals'] ?? const {});
        final slips = List<Map>.from(d['slips'] ?? const []);
        String k(num? v) => naira((v ?? 0) / 100);
        Widget figure(String label, String value) => ZCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: T.sm.copyWith(color: c.muted)),
                Text(value, style: T.x3.copyWith(color: c.fg)),
              ]),
            );
        return [
          const PageTitle('My pay', sub: 'Your payslips and payment history. Only you and authorised payroll staff can see this.'),
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            figure('Paid this year (net)', k(t['ytd'] as num?)),
            const SizedBox(height: 16),
            figure('Paid in total (net)', k(t['total'] as num?)),
            const SizedBox(height: 16),
            figure('Payslips', '${t['count'] ?? 0}'),
          ]),
          if (slips.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: ZButton('Export as CSV', icon: 'download', size: 'sm', variant: BtnVariant.outline, onPressed: () => _csv(context, slips)),
            ),
          DataCards<Map>(
            rows: slips,
            empty: const EmptyState(
                icon: 'wallet', title: 'No payslips yet', body: 'Your payslips appear here once a pay run that includes you is approved.'),
            columns: [
              (label: 'Pay run', cell: (s) => LinkText('${s['label']}', onTap: () => openHref(context, '/admin/pay/${s['id']}'))),
              (label: 'Gross', cell: (s) => Text(k(s['gross'] as num?))),
              (label: 'Deductions', cell: (s) => Text(k(s['deductions'] as num?))),
              (label: 'Net pay', cell: (s) => Text(k(s['net'] as num?))),
              (label: 'Status', cell: (s) => StatusPill('${s['badge']?['text'] ?? ''}', tone: '${s['badge']?['tone'] ?? 'neutral'}')),
            ],
          ),
        ];
      },
    );
  }

  static String _esc(Object? v) {
    final s = '${v ?? ''}';
    return RegExp(r'[",\n\r]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;
  }

  Future<void> _csv(BuildContext context, List<Map> slips) async {
    final name = '${ApiScope.read(context).me?['name'] ?? 'staff'}';
    final rows = [
      ['Pay run', 'Status', 'Paid on', 'Gross (NGN)', 'Deductions (NGN)', 'Net (NGN)'],
      for (final s in slips)
        [
          s['label'],
          s['status'] == 'paid' ? 'Paid' : 'Approved',
          s['paidOn'] ?? '',
          ((s['gross'] as num? ?? 0) / 100).toStringAsFixed(2),
          ((s['deductions'] as num? ?? 0) / 100).toStringAsFixed(2),
          ((s['net'] as num? ?? 0) / 100).toStringAsFixed(2),
        ],
    ];
    final text = rows.map((r) => r.map(_esc).join(',')).join('\n');
    await act(context, () async {
      await FilePicker.saveFile(
        fileName: 'my-pay-${name.replaceAll(RegExp(r'\s+'), '-').toLowerCase()}.csv',
        bytes: utf8.encode(text),
        mimeType: 'text/csv',
      );
    });
  }
}

/// /admin/security (SecurityPanel): two-factor sign-in (set up, recovery codes, turn off) and Sign out everywhere.
/// Data: GET /api/app/security. Changes: POST /api/admin/security, as on the website.
class SecurityPage extends StatefulWidget {
  const SecurityPage({super.key});
  @override
  State<SecurityPage> createState() => _SecurityPageState();
}

class _SecurityPageState extends State<SecurityPage> {
  final _page = GlobalKey<DataPageState>();
  Map? setup;
  List<String>? codes;
  final code = TextEditingController(), off = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    code.dispose();
    off.dispose();
    super.dispose();
  }

  Future<Map?> _post(Map<String, dynamic> body, String done) async {
    Map? r;
    setState(() => busy = true);
    await act(context, () async {
      r = await ApiScope.read(context).post('/api/admin/security', body, idempotent: false) as Map?;
    }, done: done);
    if (mounted) setState(() => busy = false);
    return r;
  }

  String _group(String s) => [for (var i = 0; i < s.length; i += 4) s.substring(i, i + 4 > s.length ? s.length : i + 4)].join(' ');
  String _digits(TextEditingController t) => t.text.replaceAll(RegExp(r'\s'), '');

  void _copy(String t, String msg) {
    Clipboard.setData(ClipboardData(text: t));
    toast(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    return DataPage(
      key: _page,
      path: '/admin/security',
      load: (_) async => Map<String, dynamic>.from(await api.get('/api/app/security') as Map),
      builder: (context, d, reload) {
        final c = C.of(context);
        final enabled = d['enabled'] == true, policy = d['policy'] == true;
        final muted = T.base.copyWith(color: c.muted, height: 1.5);
        final left = (d['recoveryLeft'] as num?) ?? 0;
        final codeInput = ZInput(controller: code, keyboard: TextInputType.number, onChanged: (_) => setState(() {}));
        return [
          const PageTitle('Security'),
          if (d['forced'] == true)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: toneColorsOf(context, 'warning').$1, borderRadius: BorderRadius.circular(16)),
              child: Text('Your role requires two-factor sign-in. Set it up now to continue.',
                  style: T.base.copyWith(color: toneColorsOf(context, 'warning').$2, height: 1.5)),
            ),
          ZCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Two-factor sign-in', style: _h2(context)),
              const SizedBox(height: 16),
              Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                StatusPill(enabled ? 'On' : 'Off', tone: enabled ? 'success' : 'warning'),
                if (enabled)
                  Text('Since ${d['enrolledOn']} · $left recovery code${left == 1 ? '' : 's'} left', style: T.sm.copyWith(color: c.muted)),
              ]),
              const SizedBox(height: 16),
              Text(
                  'After your password, you enter a 6-digit code from an authenticator app (such as Google Authenticator, '
                  'Microsoft Authenticator or Authy). This protects the account even if the password is stolen.',
                  style: muted),
              if (!enabled && setup == null && codes == null) ...[
                const SizedBox(height: 16),
                ZButton('Set up two-factor sign-in', icon: 'shield', loading: busy, onPressed: () async {
                  final r = await _post({'action': 'totp.start'}, 'Add it to your authenticator app, then enter the 6-digit code.');
                  if (r != null) setState(() => setup = r);
                }),
              ],
              if (setup != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: c.panel.withValues(alpha: .6), borderRadius: BorderRadius.circular(16)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('1. On your phone, tap Open authenticator app, or add a new account in your app and choose “Enter a setup key”.',
                        style: T.sm.copyWith(color: c.fg)),
                    const SizedBox(height: 8),
                    Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Text('2. Setup key: ', style: T.sm.copyWith(color: c.fg)),
                      GestureDetector(
                        onTap: () => _copy('${setup!['secret']}', 'Setup key copied.'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration:
                              BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(8), border: Border.all(color: c.line)),
                          child: Text(_group('${setup!['secret']}'),
                              style: T.sm.copyWith(fontFamily: 'monospace', letterSpacing: 1.5, color: c.fg)),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    Text('3. Enter the 6-digit code the app shows.', style: T.sm.copyWith(color: c.fg)),
                    const SizedBox(height: 16),
                    ZButton('Open authenticator app',
                        icon: 'phone', variant: BtnVariant.outline, onPressed: () => openExternal('${setup!['uri']}').ignore()),
                    const SizedBox(height: 16),
                    Field(label: '6-digit code', child: codeInput),
                    const SizedBox(height: 12),
                    ZButton('Turn on', loading: busy, onPressed: _digits(code).length != 6 ? null : () async {
                      final r = await _post({'action': 'totp.confirm', 'code': _digits(code)}, 'Two-factor sign-in is on.');
                      if (r == null || !mounted) return;
                      setState(() {
                        codes = List<String>.from(r['recoveryCodes'] ?? const []);
                        setup = null;
                        code.clear();
                      });
                      await ApiScope.read(this.context).adoptSession(r);
                    }),
                  ]),
                ),
              ],
              if (codes != null) ...[
                const SizedBox(height: 16),
                _RecoveryCodes(codes: codes!, onCopy: () => _copy(codes!.join('\n'), 'Recovery codes copied.'), onDone: () {
                  setState(() => codes = null);
                  reload();
                }),
              ],
              if (enabled && codes == null) ...[
                const SizedBox(height: 16),
                Divider(height: 1, color: c.line),
                const SizedBox(height: 16),
                Field(
                  label: 'To turn it off or make new recovery codes, enter a current code',
                  hint: policy ? 'Your role requires two-factor, so it cannot be turned off.' : null,
                  child: ZInput(controller: off, keyboard: TextInputType.number, onChanged: (_) => setState(() {})),
                ),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  ZButton('New recovery codes',
                      size: 'sm',
                      variant: BtnVariant.outline,
                      onPressed: busy || _digits(off).length != 6
                          ? null
                          : () async {
                              final r = await _post({'action': 'recovery.regenerate', 'code': _digits(off)}, 'New recovery codes created.');
                              if (r?['recoveryCodes'] is List) {
                                setState(() {
                                  codes = List<String>.from(r!['recoveryCodes']);
                                  off.clear();
                                });
                              }
                            }),
                  if (!policy)
                    ZButton('Turn off',
                        size: 'sm',
                        variant: BtnVariant.danger,
                        onPressed: busy || _digits(off).length != 6
                            ? null
                            : () async {
                                final r = await _post({'action': 'totp.disable', 'code': _digits(off)}, 'Two-factor sign-in is off.');
                                if (r != null) {
                                  off.clear();
                                  await reload();
                                }
                              }),
                ]),
              ],
            ]),
          ),
          ZCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Devices', style: _h2(context)),
              const SizedBox(height: 16),
              Text(
                  'Lost a laptop or phone, or signed in on a shared computer? Sign out everywhere. '
                  'You will need to sign in again on this device too.',
                  style: muted),
              const SizedBox(height: 16),
              ZButton('Sign out everywhere', icon: 'logout', variant: BtnVariant.outline, loading: busy, onPressed: () async {
                if (!await confirmSheet(context,
                    title: 'Sign out of every device?', message: 'All your active sessions end now.', confirmLabel: 'Sign out everywhere')) {
                  return;
                }
                if (!context.mounted) return;
                final api = ApiScope.read(context);
                try {
                  await api.post('/api/admin/security', {'action': 'sessions.revoke'}, idempotent: false);
                } on ApiError catch (_) {} // the session may already be gone: sign out here either way
                await api.signOut();
              }),
            ]),
          ),
        ];
      },
    );
  }
}

class _RecoveryCodes extends StatelessWidget {
  const _RecoveryCodes({required this.codes, required this.onCopy, required this.onDone});
  final List<String> codes;
  final VoidCallback onCopy, onDone;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = toneColorsOf(context, 'success');
    final mono = T.lg.copyWith(fontFamily: 'monospace', color: fg);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(
            TextSpan(children: const [
              TextSpan(text: 'Save your recovery codes now.'),
              TextSpan(text: ' They are shown only once. Each works one time if you lose your phone.'),
            ]),
            style: T.base.copyWith(color: fg, height: 1.5)),
        const SizedBox(height: 12),
        Wrap(runSpacing: 8, children: [
          for (final c in codes) FractionallySizedBox(widthFactor: .5, child: Text(c, style: mono)),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ZButton('Copy', size: 'sm', variant: BtnVariant.outline, onPressed: onCopy),
          ZButton('Download', icon: 'download', size: 'sm', variant: BtnVariant.outline, onPressed: () {
            final text = 'Zulhaco Group recovery codes\nEach code works once. Keep them somewhere safe.\n\n${codes.join('\n')}\n';
            act(context, () => FilePicker.saveFile(fileName: 'zulhaco-recovery-codes.txt', bytes: utf8.encode(text), mimeType: 'text/plain'));
          }),
          ZButton('I have saved them', size: 'sm', onPressed: onDone),
        ]),
      ]),
    );
  }
}
