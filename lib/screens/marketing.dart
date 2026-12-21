import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'page.dart';
import 'router.dart';

/// The Marketing hub (/admin/marketing and its tabs). One page with the website's tabs;
/// each tab loads GET /api/app/marketing/{view}, and changes post to /api/admin/marketing/*, as on the website.
class MarketingPage extends StatefulWidget {
  const MarketingPage({super.key, this.view = 'overview'});
  final String view;
  @override
  State<MarketingPage> createState() => _MarketingPageState();
}

const _titles = {
  'overview': ('Marketing', 'Where leads come from and what is working.'),
  'campaigns': ('Campaigns', 'Give each post, flyer or message its own link, then see what it brought in.'),
  'testimonials': ('Customer feedback', 'Only feedback you approve appears on the website.'),
  'calendar': ('Content calendar', 'Posts and campaigns by date.'),
  'seo': ('SEO health', 'Published items that would look weak in search results or when shared.'),
  'broadcasts': ('Broadcasts', 'News and offers, sent only to customers who agreed to receive them.'),
};

class _MarketingPageState extends State<MarketingPage> {
  late String _view = _titles.containsKey(widget.view) ? widget.view : 'overview';
  final _pages = <String, GlobalKey<DataPageState>>{};
  GlobalKey<DataPageState> get _page => _pages.putIfAbsent(_view, GlobalKey<DataPageState>.new);
  bool _busy = false;

  @override
  void didUpdateWidget(MarketingPage old) {
    super.didUpdateWidget(old);
    if (old.view != widget.view && _titles.containsKey(widget.view)) _view = widget.view;
  }

  String get _path => _view == 'overview' ? '/admin/marketing' : '/admin/marketing/$_view';

  Future<void> _post(String what, Map<String, dynamic> body, String done) async {
    setState(() => _busy = true);
    final ok = await act(context, () => ApiScope.read(context).post('/api/admin/marketing/$what', body), done: done);
    if (mounted) setState(() => _busy = false);
    if (ok) await _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => DataPage(
    key: _page,
    path: _path,
    load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/marketing/$_view') as Map),
    builder: (context, d, _) {
      final (title, sub) = _titles[_view]!;
      final tabs = List<Map>.from(d['tabs'] ?? const []);
      return [
        PageTitle(
          title,
          sub: sub,
          action: _view == 'calendar'
              ? ZButton('New post', size: 'sm', icon: 'plus', onPressed: () => openHref(context, '/admin/content/posts/new'))
              : null,
        ),
        Segmented(
          items: [for (final t in tabs) ('${t['id']}', '${t['label']}')],
          current: _view,
          onChanged: (id) => id == _view ? null : setState(() => _view = id),
        ),
        ...switch (_view) {
          'campaigns' => _campaigns(context, d),
          'testimonials' => _feedback(context, d),
          'calendar' => [MonthCalendar(items: List<Map>.from(d['items'] ?? const []))],
          'seo' => _seo(context, d),
          'broadcasts' => _broadcasts(context, d),
          _ => _overview(context, d),
        },
      ];
    },
  );

  // ───────────── Overview ─────────────

  List<Widget> _overview(BuildContext context, Map d) {
    final c = C.of(context);
    final sources = List<Map>.from(d['sources'] ?? const []);
    final campaigns = List<Map>.from(d['campaigns'] ?? const []);
    return [
      FigureRows(
        rows: 99,
        items: [
          for (final s in List<Map>.from(d['stats'] ?? const []))
            Figure(
              label: '${s['label']}',
              value: '${s['value']}',
              icon: '${s['icon'] ?? 'chart'}',
              hint: s['hint'] as String?,
              tone: '${s['tone'] ?? ''}'.isEmpty ? null : '${s['tone']}',
            ),
        ],
      ),
      Panel(
        title: 'Lead sources (30 days)',
        child: BarList(rows: [for (final x in sources) ('${x['key']}', '${x['requests']}')], empty: 'No requests yet.'),
      ),
      Panel(
        title: 'Source performance',
        child: DataCards<Map>(
          rows: sources,
          empty: const EmptyState(icon: 'chart', title: 'No data yet'),
          columns: [
            (label: 'Source', cell: (x) => Text('${x['key']}')),
            (label: 'Requests', cell: (x) => Text('${x['requests']}')),
            (label: 'Won', cell: (x) => Text('${x['won']}')),
            (label: 'Order value', cell: (x) => Text('${x['valueText']}')),
          ],
        ),
      ),
      Panel(
        title: 'Campaigns',
        child: campaigns.isEmpty
            ? Text('No campaigns yet. Create one under Campaigns to get a trackable link.', style: T.sm.copyWith(color: c.muted))
            : DataCards<Map>(
                rows: campaigns,
                columns: [
                  (label: 'Campaign', cell: (x) => Text('${x['name']}')),
                  (label: 'Channel', cell: (x) => Text('${x['channel']}')),
                  (label: 'Requests', cell: (x) => Text('${x['requests']}')),
                  (label: 'Won', cell: (x) => Text('${x['won']}')),
                  (label: 'Order value', cell: (x) => Text('${x['valueText']}')),
                ],
              ),
      ),
    ];
  }

  // ───────────── Campaigns ─────────────

  List<Widget> _campaigns(BuildContext context, Map d) {
    final list = List<Map>.from(d['campaigns'] ?? const []);
    final divs = List<Map>.from(d['divisions'] ?? const []);
    final canEdit = d['canEdit'] == true;
    return [
      if (canEdit)
        Align(
          alignment: Alignment.centerRight,
          child: ZButton('New campaign', size: 'sm', icon: 'plus', onPressed: () => _editCampaign(divs, null)),
        ),
      if (list.isEmpty)
        const EmptyState(
          icon: 'megaphone',
          title: 'No campaigns yet',
          body: 'Create a campaign to get a trackable link for a post, flyer or message.',
        )
      else
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, x) in list.indexed) ...[
              if (i > 0) const SizedBox(height: 16),
              World(
                division: '${x['division']}',
                child: Builder(builder: (context) => _campaignCard(context, x, divs, canEdit)),
              ),
            ],
          ],
        ),
    ];
  }

  Widget _campaignCard(BuildContext context, Map x, List<Map> divs, bool canEdit) {
    final c = C.of(context);
    final starts = '${x['startsAt'] ?? ''}', ends = '${x['endsAt'] ?? ''}';
    Widget box(String v, String label, TextStyle big) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: c.panel.withValues(alpha: .6), borderRadius: BorderRadius.circular(16)),
        child: Column(
          children: [
            Text(
              v,
              textAlign: TextAlign.center,
              style: big.copyWith(color: c.ink),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: T.xs.copyWith(color: c.muted),
            ),
          ],
        ),
      ),
    );
    return ZCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 32,
                      height: 4,
                      decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(99)),
                    ),
                    const SizedBox(height: 8),
                    Text('${x['name']}', style: T.lg.copyWith(color: c.ink)),
                    Text(
                      '${x['channel']} · code ${x['code']}${starts.isEmpty ? '' : ' · $starts${ends.isEmpty ? '' : ' to $ends'}'}',
                      style: T.sm.copyWith(color: c.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              x['active'] == true ? const StatusPill('Active', tone: 'success') : const StatusPill('Ended'),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              box('${x['requests']}', 'Requests', T.x2),
              const SizedBox(width: 8),
              box('${x['won']}', 'Won', T.x2),
              const SizedBox(width: 8),
              box('${x['valueText']}', 'Order value', T.lg),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ZButton(
                'Copy link',
                size: 'sm',
                variant: BtnVariant.soft,
                icon: 'file',
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: '${x['link']}'));
                  toast(context, 'Campaign link copied.');
                },
              ),
              ZButton('Flyer QR code', size: 'sm', variant: BtnVariant.soft, icon: 'qr', onPressed: () => _flyerQr(x)),
              if (canEdit) ZButton('Edit', size: 'sm', variant: BtnVariant.outline, onPressed: () => _editCampaign(divs, x)),
            ],
          ),
        ],
      ),
    );
  }

  /// The flyer QR code (SVG, made on the server), saved where the person chooses.
  Future<void> _flyerQr(Map x) async {
    final api = ApiScope.read(context);
    Uri? saved;
    final ok = await act(context, () async {
      final r = Map.from(await api.get('/api/app/marketing/campaigns', {'qr': '${x['code']}'}) as Map);
      saved = await FilePicker.saveFile(fileName: '${r['fileName']}', bytes: utf8.encode('${r['svg']}'), mimeType: 'image/svg+xml');
    });
    if (ok && saved != null && mounted) toast(context, 'QR code saved. Put it on the flyer.');
  }

  Future<void> _editCampaign(List<Map> divs, Map? x) async {
    final isNew = x == null;
    final f = <String, dynamic>{
      'isNew': isNew,
      'name': x?['name'] ?? '',
      'code': x?['code'] ?? '',
      'division': x?['division'] ?? (divs.isEmpty ? 'group' : '${divs.first['slug']}'),
      'channel': x?['channel'] ?? 'WhatsApp',
      'startsAt': x?['startsAt'] ?? '',
      'endsAt': x?['endsAt'] ?? '',
      'notes': x?['notes'] ?? '',
      'active': x?['active'] ?? true,
    };
    final name = TextEditingController(text: '${f['name']}');
    final code = TextEditingController(text: '${f['code']}');
    final notes = TextEditingController(text: '${f['notes']}');
    final busy = ValueNotifier(false);
    Map<String, dynamic> body() => {...f, 'name': name.text, 'code': code.text, 'notes': notes.text};
    Future<void> run(BuildContext ctx, Map<String, dynamic> b, String done) async {
      busy.value = true;
      final ok = await act(ctx, () => ApiScope.read(ctx).post('/api/admin/marketing/campaigns', b), done: done);
      busy.value = false;
      if (ok && ctx.mounted) Navigator.of(ctx).pop(true);
    }

    final saved = await showZDrawer<bool>(
      context,
      title: isNew ? 'New campaign' : 'Edit campaign',
      body: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Field(
              label: 'Campaign name',
              required: true,
              child: ZInput(controller: name, onChanged: (v) => isNew ? code.text = slugify(v, 30) : null),
            ),
            const SizedBox(height: 16),
            Field(
              label: 'Code',
              hint: 'Used in the tracking link. Cannot be changed later.',
              child: ZInput(
                controller: code,
                enabled: isNew,
                onChanged: (v) {
                  final s = slugify(v, 30);
                  if (s != v) {
                    code.value = TextEditingValue(
                      text: s,
                      selection: TextSelection.collapsed(offset: s.length),
                    );
                  }
                },
              ),
            ),
            const SizedBox(height: 16),
            Field(
              label: 'Division',
              child: ZSelect(
                value: '${f['division']}',
                title: 'Division',
                options: [for (final d in divs) (value: '${d['slug']}', label: '${d['name']}'), (value: 'group', label: 'Group')],
                onChanged: (v) => set(() => f['division'] = v),
              ),
            ),
            const SizedBox(height: 16),
            Field(
              label: 'Channel',
              child: ZSelect(
                value: '${f['channel']}',
                title: 'Channel',
                options: [for (final ch in _channels) (value: ch, label: ch)],
                onChanged: (v) => set(() => f['channel'] = v),
              ),
            ),
            const SizedBox(height: 16),
            Field(
              label: 'Starts',
              child: ZDatePicker(value: '${f['startsAt']}', onChanged: (v) => set(() => f['startsAt'] = v)),
            ),
            const SizedBox(height: 16),
            Field(
              label: 'Ends',
              child: ZDatePicker(value: '${f['endsAt']}', onChanged: (v) => set(() => f['endsAt'] = v)),
            ),
            const SizedBox(height: 16),
            Field(
              label: 'Notes',
              child: ZInput(controller: notes, lines: 3),
            ),
            const SizedBox(height: 16),
            ZSwitch(
              value: f['active'] == true,
              label: f['active'] == true ? 'Active' : 'Ended',
              onChanged: (v) => set(() => f['active'] = v),
            ),
          ],
        ),
      ),
      footer: (ctx) => [
        if (!isNew)
          ZButton(
            'Delete',
            size: 'sm',
            variant: BtnVariant.danger,
            onPressed: () async {
              if (await confirmSheet(
                    ctx,
                    title: 'Delete “${name.text}”?',
                    message: 'Past requests keep their source. This only removes the campaign.',
                    confirmLabel: 'Delete',
                    danger: true,
                  ) &&
                  ctx.mounted) {
                await run(ctx, {'action': 'delete', 'code': code.text}, 'Campaign deleted.');
              }
            },
          ),
        ZButton('Cancel', size: 'sm', variant: BtnVariant.outline, onPressed: () => Navigator.of(ctx).pop()),
        ListenableBuilder(
          listenable: busy,
          builder: (_, _) => ZButton(
            'Save',
            size: 'sm',
            loading: busy.value,
            onPressed: () {
              final b = body();
              run(ctx, {
                ...b,
                'startsAt': '${b['startsAt']}'.isEmpty ? null : b['startsAt'],
                'endsAt': '${b['endsAt']}'.isEmpty ? null : b['endsAt'],
              }, 'Campaign saved.');
            },
          ),
        ),
      ],
    );
    _disposeLater([name, code, notes, busy]);
    if (saved == true) _page.currentState?.reload();
  }

  // ───────────── Feedback ─────────────

  List<Widget> _feedback(BuildContext context, Map d) {
    final items = List<Map>.from(d['items'] ?? const []);
    final names = Map.from(d['divisionNames'] ?? const {});
    final canEdit = d['canEdit'] == true;
    final pending = items.where((t) => t['status'] == 'pending').toList();
    final rest = items.where((t) => t['status'] != 'pending').toList();
    Widget heading(String t) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        t,
        style: T.lg.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.48, height: 1.1, color: C.of(context).fg),
      ),
    );
    Widget list(List<Map> l, List<Widget> Function(Map t) actions) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, t) in l.indexed) ...[
          if (i > 0) const SizedBox(height: 16),
          World(
            division: '${t['division']}',
            child: Builder(builder: (context) => _feedbackCard(context, t, names, canEdit ? actions(t) : null)),
          ),
        ],
      ],
    );
    return [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading('Waiting for review (${pending.length})'),
          if (pending.isEmpty)
            const EmptyState(icon: 'star', title: 'Nothing to review', body: 'Customers can leave feedback once their order is complete.')
          else
            list(
              pending,
              (t) => [
                ZButton(
                  'Approve',
                  size: 'sm',
                  icon: 'check',
                  onPressed: _busy
                      ? null
                      : () => _post('testimonials', {'id': t['id'], 'action': 'approve'}, 'Approved. It now shows on the website.'),
                ),
                ZButton(
                  'Reject',
                  size: 'sm',
                  variant: BtnVariant.outline,
                  onPressed: _busy ? null : () => _post('testimonials', {'id': t['id'], 'action': 'reject'}, 'Rejected.'),
                ),
              ],
            ),
          if (rest.isNotEmpty) ...[
            const SizedBox(height: 32),
            heading('Reviewed'),
            list(
              rest,
              (t) => [
                if (t['status'] == 'rejected')
                  ZButton(
                    'Approve instead',
                    size: 'sm',
                    variant: BtnVariant.soft,
                    onPressed: _busy ? null : () => _post('testimonials', {'id': t['id'], 'action': 'approve'}, 'Approved.'),
                  ),
                if (t['status'] == 'approved')
                  ZButton(
                    'Remove from site',
                    size: 'sm',
                    variant: BtnVariant.soft,
                    onPressed: _busy ? null : () => _post('testimonials', {'id': t['id'], 'action': 'reject'}, 'Removed from the website.'),
                  ),
                ZButton(
                  'Delete',
                  size: 'sm',
                  variant: BtnVariant.ghost,
                  onPressed: _busy
                      ? null
                      : () async {
                          if (await confirmSheet(
                            context,
                            title: 'Delete this feedback?',
                            message: 'This cannot be undone.',
                            confirmLabel: 'Delete',
                            danger: true,
                          )) {
                            await _post('testimonials', {'id': t['id'], 'action': 'delete'}, 'Deleted.');
                          }
                        },
                ),
              ],
            ),
          ],
        ],
      ),
    ];
  }

  Widget _feedbackCard(BuildContext context, Map t, Map names, List<Widget>? actions) {
    final c = C.of(context);
    final status = '${t['status']}';
    final rating = (t['rating'] as num?)?.toInt() ?? 0;
    return ZCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  label: '$rating out of 5',
                  child: Row(
                    children: [
                      for (var n = 0; n < rating; n++)
                        Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: ZIcon('star', size: 18, color: c.primary),
                        ),
                    ],
                  ),
                ),
              ),
              StatusPill(status, tone: status == 'approved' ? 'success' : (status == 'rejected' ? 'danger' : 'warning')),
            ],
          ),
          const SizedBox(height: 12),
          Text('“${t['text']}”', style: T.lg.copyWith(color: c.ink)),
          const SizedBox(height: 12),
          Text(
            '${'${t['name'] ?? ''}'.isEmpty ? 'Name hidden' : t['name']} · ${names[t['division']] ?? t['division']} · ${t['ref']}',
            style: T.sm.copyWith(color: c.muted),
          ),
          if (actions != null) ...[const SizedBox(height: 12), Wrap(spacing: 8, runSpacing: 8, children: actions)],
        ],
      ),
    );
  }

  // ───────────── SEO ─────────────

  List<Widget> _seo(BuildContext context, Map d) {
    final c = C.of(context);
    final issues = List<Map>.from(d['issues'] ?? const []);
    if (issues.isEmpty) {
      return [const EmptyState(icon: 'check', title: 'No issues found', body: 'Published content has summaries, descriptions and images.')];
    }
    return [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (n, i) in issues.indexed) ...[
            if (n > 0) const SizedBox(height: 12),
            ZCard(
              radius: 16,
              padding: const EdgeInsets.all(16),
              onTap: () => openHref(context, '${i['href']}'),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${i['title']}', style: T.base.copyWith(color: c.fg)),
                        Text(
                          '${i['issue']}',
                          style: T.sm.copyWith(color: c.muted, height: 22 / 12.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  StatusPill('${i['label']}', tone: 'warning', dot: false),
                ],
              ),
            ),
          ],
        ],
      ),
    ];
  }

  // ───────────── Broadcasts ─────────────

  List<Widget> _broadcasts(BuildContext context, Map d) {
    final c = C.of(context);
    final items = List<Map>.from(d['items'] ?? const []);
    final audience = (d['audience'] as num?)?.toInt() ?? 0;
    return [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          Text('$audience customer${audience == 1 ? '' : 's'} agreed to receive news and offers.', style: T.base.copyWith(color: c.muted)),
          ZButton('New broadcast', size: 'sm', icon: 'plus', onPressed: () => _editBroadcast(null)),
        ],
      ),
      if (items.isEmpty)
        const EmptyState(icon: 'mail', title: 'No broadcasts yet', body: 'Write a message to customers who agreed to hear from you.')
      else
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, b) in items.indexed) ...[if (i > 0) const SizedBox(height: 12), _broadcastCard(context, b, audience)],
          ],
        ),
    ];
  }

  Widget _broadcastCard(BuildContext context, Map b, int audience) {
    final c = C.of(context);
    final status = '${b['status']}';
    final sentAt = b['sentAt'];
    final line = status == 'sent'
        ? 'Sent to ${b['sent']} · ${sentAt is num ? webDate(sentAt.toInt()) : fmtIsoDate('${sentAt ?? ''}')}'
        : status == 'sending'
        ? 'Sending: ${b['sent']} of ${b['total']}'
        : 'Draft';
    return ZCard(
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${b['subject']}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: T.lg.copyWith(color: c.fg),
              ),
              Text(line, style: T.sm.copyWith(color: c.muted)),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusPill(status, tone: status == 'sent' ? 'success' : (status == 'sending' ? 'warning' : 'neutral')),
              if (status == 'draft') ...[
                ZButton('Edit', size: 'sm', variant: BtnVariant.outline, onPressed: () => _editBroadcast(b)),
                ZButton(
                  'Delete',
                  size: 'sm',
                  variant: BtnVariant.ghost,
                  onPressed: () async {
                    if (await confirmSheet(context, title: 'Delete this draft?', confirmLabel: 'Delete', danger: true)) {
                      await _post('broadcasts', {'action': 'delete', 'id': b['id']}, 'Draft deleted.');
                    }
                  },
                ),
              ],
              if (status != 'sent') ...[
                ZButton(
                  status == 'sending' ? 'Send next batch' : 'Send',
                  size: 'sm',
                  icon: 'mail',
                  onPressed: _busy || audience == 0
                      ? null
                      : () async {
                          if (await confirmSheet(
                            context,
                            title: status == 'sending' ? 'Send the next batch?' : 'Send to $audience people?',
                            message:
                                '“${b['subject']}” goes to people who agreed to receive news and offers. Emails go out in batches of 40.',
                            confirmLabel: 'Send',
                          )) {
                            await _post('broadcasts', {'action': 'send', 'id': b['id']}, 'Sent.');
                          }
                        },
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _editBroadcast(Map? b) async {
    final subject = TextEditingController(text: '${b?['subject'] ?? ''}');
    final body = TextEditingController(text: '${b?['body'] ?? ''}');
    final busy = ValueNotifier(false);
    final saved = await showZDrawer<bool>(
      context,
      title: b == null ? 'New broadcast' : 'Edit draft',
      body: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Field(
            label: 'Subject',
            required: true,
            child: ZInput(controller: subject),
          ),
          const SizedBox(height: 16),
          Field(
            label: 'Message',
            required: true,
            hint: 'Blank lines make new paragraphs. An unsubscribe link is added automatically.',
            child: ZInput(controller: body, lines: 10),
          ),
        ],
      ),
      footer: (ctx) => [
        ZButton('Cancel', size: 'sm', variant: BtnVariant.outline, onPressed: () => Navigator.of(ctx).pop()),
        ListenableBuilder(
          listenable: busy,
          builder: (_, _) => ZButton(
            'Save draft',
            size: 'sm',
            loading: busy.value,
            onPressed: () async {
              busy.value = true;
              final ok = await act(
                ctx,
                () => ApiScope.read(
                  ctx,
                ).post('/api/admin/marketing/broadcasts', {'action': 'save', 'id': b?['id'], 'subject': subject.text, 'body': body.text}),
                done: 'Draft saved.',
              );
              busy.value = false;
              if (ok && ctx.mounted) Navigator.of(ctx).pop(true);
            },
          ),
        ),
      ],
    );
    _disposeLater([subject, body, busy]);
    if (saved == true) _page.currentState?.reload();
  }
}

/// Controllers of a drawer are freed once its closing slide has finished, not while it still shows them.
void _disposeLater(List<ChangeNotifier> l) => Future.delayed(const Duration(milliseconds: 400), () {
  for (final x in l) {
    x.dispose();
  }
});

const _channels = ['WhatsApp', 'Instagram', 'Facebook', 'TikTok', 'Email', 'Flyer or print', 'Event', 'Other'];

/// lib/format.js slugify, cut to [max] characters.
String slugify(String s, [int max = 80]) {
  var out = s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  if (out.length > max) out = out.substring(0, max);
  return out;
}

/// BarList (dashboards/widgets.jsx): label and number rows with a line between them.
class BarList extends StatelessWidget {
  const BarList({super.key, required this.rows, this.empty = 'Nothing yet.'});
  final List<(String, String)> rows;
  final String empty;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    if (rows.isEmpty) return Text(empty, style: T.sm.copyWith(color: c.muted));
    return Column(
      children: [
        for (final (i, (label, value)) in rows.indexed)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              border: i == 0 ? null : Border(top: BorderSide(color: c.line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.base.copyWith(color: c.fg),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  value,
                  style: T.base.copyWith(fontWeight: FontWeight.w500, fontFeatures: T.tabular, color: c.fg),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// MonthCalendar (marketing/MonthCalendar.jsx): a month grid with dots for posts and campaigns; a day opens its list.
class MonthCalendar extends StatefulWidget {
  const MonthCalendar({super.key, required this.items, this.now, this.legend = const [('Posts', 'post'), ('Campaigns', 'campaign')]});
  final List<Map> items; // {id, date "YYYY-MM-DD", label, href, tone, badge, kind}
  final List<(String, String)> legend; // (label, kind); kind 'campaign' draws the warning dot
  final DateTime? now;
  @override
  State<MonthCalendar> createState() => _MonthCalendarState();
}

class _MonthCalendarState extends State<MonthCalendar> {
  late DateTime _m = DateTime((widget.now ?? DateTime.now()).year, (widget.now ?? DateTime.now()).month);

  String _key(int d) => '${_m.year}-${'${_m.month}'.padLeft(2, '0')}-${'$d'.padLeft(2, '0')}';
  List<Map> _on(int d) => widget.items.where((i) => i['date'] == _key(d)).toList();

  void _open(int d) {
    final list = _on(d);
    showZDrawer<void>(
      context,
      title: '$d ${_monthNames[_m.month - 1]}',
      body: (ctx) {
        final c = C.of(ctx);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (n, i) in list.indexed) ...[
              if (n > 0) const SizedBox(height: 12),
              Material(
                color: c.panel.withValues(alpha: .6),
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    Navigator.of(ctx).pop();
                    openHref(context, '${i['href']}');
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text('${i['label']}', style: T.base.copyWith(color: c.fg)),
                        ),
                        const SizedBox(width: 12),
                        StatusPill('${i['badge']}', tone: '${i['tone']}', dot: false),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final lead = (_m.weekday + 6) % 7; // Monday first
    final days = DateTime(_m.year, _m.month + 1, 0).day;
    Widget arrow(String icon, String label, int step) => Semantics(
      button: true,
      label: label,
      child: InkResponse(
        onTap: () => setState(() => _m = DateTime(_m.year, _m.month + step)),
        radius: 20,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(child: ZIcon(icon, size: 20, color: c.fg)),
        ),
      ),
    );
    final cells = <Widget>[for (var i = 0; i < lead; i++) const SizedBox.shrink(), for (var d = 1; d <= days; d++) _day(c, d)];
    return ZCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              arrow('left', 'Previous month', -1),
              Expanded(
                child: Text(
                  '${_monthNames[_m.month - 1]} ${_m.year}',
                  textAlign: TextAlign.center,
                  style: T.lg.copyWith(color: c.fg),
                ),
              ),
              arrow('right', 'Next month', 1),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (final (i, w) in ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'].indexed) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      w,
                      textAlign: TextAlign.center,
                      style: T.xs.copyWith(color: c.muted),
                    ),
                  ),
                ),
              ],
            ],
          ),
          for (var r = 0; r < cells.length; r += 7) ...[
            if (r > 0) const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var k = r; k < r + 7; k++) ...[
                  if (k > r) const SizedBox(width: 4),
                  Expanded(child: k < cells.length ? cells[k] : const SizedBox.shrink()),
                ],
              ],
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              for (final (i, l) in widget.legend.indexed) ...[
                if (i > 0) const SizedBox(width: 16),
                _legend(c, l.$2 == 'campaign' ? c.warningSolid : c.primary, l.$1),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _legend(C c, Color dot, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(label, style: T.xs.copyWith(color: c.muted)),
    ],
  );

  Widget _day(C c, int d) {
    final l = _on(d);
    final has = l.isNotEmpty;
    return Material(
      color: has ? c.panel.withValues(alpha: .7) : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: has ? () => _open(d) : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Column(
              children: [
                Text('$d', style: T.sm.copyWith(color: c.fg)),
                const SizedBox(height: 4),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 2,
                  runSpacing: 2,
                  children: [
                    for (final i in l.take(4))
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: i['kind'] == 'campaign' ? c.warningSolid : c.primary, shape: BoxShape.circle),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
