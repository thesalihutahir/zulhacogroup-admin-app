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
import '../ui/rows.dart';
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
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .45),
                child: Text(rows[i].$1, style: T.sm.copyWith(color: c.muted)),
              ),
              const SizedBox(width: 16),
              Expanded(child: Text(rows[i].$2, textAlign: TextAlign.right, style: T.sm.copyWith(color: c.fg))),
            ]),
          ),
      ]),
    );
  }
}

/// /admin/me, My Profile: who you are, to read, with "Edit my info"; then your pay, and your password and second step.
/// Data: GET /api/app/me/profile, /api/app/me/pay and /api/app/security. Saves with POST /api/admin/me.
class MyProfilePage extends StatelessWidget {
  const MyProfilePage({super.key});
  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    return DataPage(
      path: '/admin/me',
      gap: 0,
      load: (_) async {
        // No payslips part while payroll is switched off, or for the technical account. If pay does not load, the rest still shows.
        final pay = api.me?['employee'] == false
            ? Future<dynamic>.value()
            : api.get('/api/app/me/pay').then<dynamic>((v) => v, onError: (Object e) => e is ApiError && e.status == 403 ? null : 'failed');
        final [profile, slips, security] = await Future.wait<dynamic>([api.get('/api/app/me/profile'), pay, api.get('/api/app/security')]);
        return {...profile as Map, 'pay': slips, 'security': security};
      },
      builder: (context, d, reload) => [
        const PageHeader(title: 'My Profile'),
        _MyInfo(d: d, onChanged: reload),
        if (d['pay'] is Map) PayPart(d['pay'] as Map),
        if (d['pay'] == 'failed') ...[
          const Head('My pay'),
          ZCard(child: Text('Your pay did not load. Pull down to try again.', style: T.sm)),
        ],
        const Head('Password and second step'),
        SecurityPart(d: d['security'] as Map? ?? const {}, onChanged: reload, email: '${(d['me'] as Map?)?['email'] ?? ''}'),
      ],
    );
  }
}

/// Your details: to read first. "Edit my info" turns the photo and the contact details into a form.
class _MyInfo extends StatefulWidget {
  const _MyInfo({required this.d, required this.onChanged});
  final Map d;
  final Future<void> Function() onChanged;
  @override
  State<_MyInfo> createState() => _MyInfoState();
}

class _MyInfoState extends State<_MyInfo> {
  final phone = TextEditingController(), eName = TextEditingController(), ePhone = TextEditingController();
  bool editing = false, busy = false;
  Map get p => widget.d['profile'] as Map? ?? const {};

  @override
  void dispose() {
    phone.dispose();
    eName.dispose();
    ePhone.dispose();
    super.dispose();
  }

  void _edit() => setState(() {
        phone.text = '${p['phone'] ?? ''}';
        eName.text = '${p['emergencyName'] ?? ''}';
        ePhone.text = '${p['emergencyPhone'] ?? ''}';
        editing = true;
      });

  Future<void> _save() async {
    setState(() => busy = true);
    final ok = await act(
        context,
        () => ApiScope.read(context)
            .post('/api/admin/me', {'phone': phone.text, 'emergencyName': eName.text, 'emergencyPhone': ePhone.text}),
        done: 'Details saved.');
    if (ok) await widget.onChanged();
    if (mounted) setState(() => (busy = false, editing = editing && !ok));
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context), me = widget.d['me'] as Map? ?? const {};
    final title = '${me['title'] ?? ''}';
    String or(Object? v) => '${v ?? ''}'.isEmpty ? 'Not added' : '$v';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ZCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (editing)
            AvatarPicker(name: '${me['name']}', src: me['photo'] as String?, uploaded: me['uploaded'] == true, onChanged: widget.onChanged)
          else
            Row(children: [
              Avatar(name: '${me['name']}', src: me['photo'] as String?, size: 72),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${me['name']}', style: T.xl.copyWith(height: 1.2, fontWeight: FontWeight.w600, letterSpacing: -.36, color: c.fg)),
                  if (title.isNotEmpty) Text(title, style: T.base.copyWith(color: c.muted)),
                  for (final line in '${me['companyEmail'] ?? ''}'.isEmpty
                      ? ['${me['email'] ?? ''}']
                      : ['${me['companyEmail']}', 'Signs in with ${me['email'] ?? ''}'])
                    Text(line, style: T.sm.copyWith(color: c.muted)),
                ]),
              ),
            ]),
          const SizedBox(height: 16),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final r in (me['roles'] as List? ?? const [])) StatusPill('$r', dot: false)]),
          if (!editing) ...[
            const SizedBox(height: 16),
            ZButton('Edit my info', icon: 'edit', size: 'sm', variant: BtnVariant.soft, onPressed: _edit),
          ],
        ]),
      ),
      const SizedBox(height: 12),
      if (editing)
        ZCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Field(label: 'Phone', child: ZInput(controller: phone, keyboard: TextInputType.phone)),
            const SizedBox(height: 16),
            Field(label: 'Emergency contact name', child: ZInput(controller: eName)),
            const SizedBox(height: 16),
            Field(label: 'Emergency contact phone', child: ZInput(controller: ePhone, keyboard: TextInputType.phone)),
            const SizedBox(height: 16),
            Wrap(spacing: 10, runSpacing: 8, children: [
              ZButton('Save', loading: busy, onPressed: _save),
              ZButton('Cancel', variant: BtnVariant.ghost, onPressed: busy ? null : () => setState(() => editing = false)),
            ]),
          ]),
        )
      else
        InfoRows([
          ('Phone', or(p['phone'])),
          ('Emergency contact', or([p['emergencyName'], p['emergencyPhone']].where((v) => '${v ?? ''}'.isNotEmpty).join(', '))),
          ('Employed since', or(p['employmentDateLabel'])),
          ('Employment type', or(p['employmentType'])),
          ('Reports to', or(widget.d['managerName'])),
        ]),
    ]);
  }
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

/// /admin/me/pay: the pay part of My Profile alone, for the notification about a new payslip.
class MyPayPage extends StatelessWidget {
  const MyPayPage({super.key});
  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/me/pay',
        gap: 0,
        load: (context) async => Map<String, dynamic>.from(await ApiScope.read(context).get('/api/app/me/pay') as Map),
        builder: (context, d, _) => [const PageHeader(), PayPart(d)],
      );
}

/// My pay (MyPay): what was paid this year, then each payslip. Amounts are kobo.
class PayPart extends StatelessWidget {
  const PayPart(this.d, {super.key});
  final Map d;
  @override
  Widget build(BuildContext context) {
    final t = d['totals'] as Map? ?? const {}, slips = List<Map>.from(d['slips'] ?? const []);
    String k(Object? v) => naira((v as num? ?? 0) / 100);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Head('My pay', link: slips.isEmpty ? null : 'Export', onLink: () => _csv(context, slips)),
      if (slips.isEmpty)
        ZCard(child: Text('Your payslips show here once a pay run that includes you is approved.', style: T.base.copyWith(color: C.of(context).muted)))
      else
        Items(children: [
          Item(icon: 'wallet', title: 'Paid this year', sub: '${k(t['total'])} in total', value: k(t['ytd'])),
          for (final s in slips)
            Item(
              icon: 'receipt',
              title: '${s['label']}',
              sub: '${k(s['gross'])} less ${k(s['deductions'])}',
              value: k(s['net']),
              status: '${s['badge']?['text'] ?? ''}',
              statusTone: '${s['badge']?['tone'] ?? 'neutral'}',
              onTap: () => openHref(context, '/admin/pay/${s['id']}'),
            ),
        ]),
    ]);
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

/// /admin/security: the password and second step alone, where a page sends someone to turn it on.
class SecurityPage extends StatelessWidget {
  const SecurityPage({super.key});
  @override
  Widget build(BuildContext context) => DataPage(
        path: '/admin/security',
        load: (context) async => Map<String, dynamic>.from(await ApiScope.read(context).get('/api/app/security') as Map),
        builder: (context, d, reload) => [
          const PageHeader(title: 'Password and second step'),
          if (d['forced'] == true)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: toneColorsOf(context, 'warning').$1, borderRadius: BorderRadius.circular(16)),
              child: Text('Your role requires two-factor sign-in. Set it up now to continue.',
                  style: T.base.copyWith(color: toneColorsOf(context, 'warning').$2, height: 1.5)),
            ),
          SecurityPart(d: d, onChanged: reload, email: '${ApiScope.read(context).me?['email'] ?? ''}'),
        ],
      );
}

/// SecurityPanel: change the password, the second sign-in step (set up, recovery codes, turn off) and Sign out
/// everywhere. Changes: POST /api/admin/security, as on the website.
class SecurityPart extends StatefulWidget {
  const SecurityPart({super.key, required this.d, required this.onChanged, this.email = ''});
  final Map d;
  final Future<void> Function() onChanged;
  final String email;
  @override
  State<SecurityPart> createState() => _SecurityPartState();
}

class _SecurityPartState extends State<SecurityPart> {
  Map? setup;
  List<String>? codes;
  final code = TextEditingController(), off = TextEditingController();
  bool busy = false, manage = false, sent = false;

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
    final d = widget.d, reload = widget.onChanged;
    final c = C.of(context);
    final enabled = d['enabled'] == true, policy = d['policy'] == true;
    final muted = T.base.copyWith(color: c.muted, height: 1.5);
    final left = (d['recoveryLeft'] as num?) ?? 0;
    final codeInput = ZInput(controller: code, keyboard: TextInputType.number, onChanged: (_) => setState(() {}));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (widget.email.isNotEmpty && d['forced'] != true) ...[
            ZCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Password', style: _h2(context, size: 16)),
                const SizedBox(height: 8),
                Text(sent ? 'We sent a link to ${widget.email} to set a new password.' : 'You sign in with your email and password.', style: muted),
                if (!sent) ...[
                  const SizedBox(height: 12),
                  ZButton('Change password', size: 'sm', variant: BtnVariant.soft, loading: busy, onPressed: () async {
                    setState(() => busy = true);
                    final ok = await act(context, () => ApiScope.read(context).sendPasswordReset(widget.email));
                    if (mounted) setState(() => (busy = false, sent = ok));
                  }),
                ],
              ]),
            ),
            const SizedBox(height: 12),
          ],
          ZCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Second step', style: _h2(context, size: 16)),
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
              if (enabled && codes == null && !manage) ...[
                const SizedBox(height: 16),
                ZButton(policy ? 'New recovery codes' : 'Change or turn off', size: 'sm', variant: BtnVariant.soft, onPressed: () => setState(() => manage = true)),
              ],
              if (enabled && codes == null && manage) ...[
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
                                  manage = false;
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
                                  manage = false;
                                  await reload();
                                }
                              }),
                  ZButton('Cancel', size: 'sm', variant: BtnVariant.ghost, onPressed: () => setState(() {
                        manage = false;
                        off.clear();
                      })),
                ]),
              ],
            ]),
          ),
          const SizedBox(height: 12),
          ZCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Devices', style: _h2(context, size: 16)),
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
    ]);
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
