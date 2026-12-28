import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import '../ui/paper_buttons.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'page.dart';
import 'records.dart' show RecordForm, numOf, gapCol, mutedText;

/// /admin/inventory (InventoryView.jsx): stock items with moves, suppliers, and purchases with approval.
/// Data: GET /api/app/inventory (loadInventory, the same as the website page). Writes: POST /api/admin/inventory.
class InventoryPage extends StatefulWidget {
  const InventoryPage({super.key, this.tab});
  final String? tab; // ?tab=suppliers|purchases opens that tab
  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

const _pTone = {
  'pending_approval': 'warning',
  'approved': 'info',
  'ordered': 'primary',
  'received': 'success',
  'rejected': 'danger',
  'cancelled': 'neutral',
};
const _pLabel = {
  'pending_approval': 'Awaiting approval',
  'approved': 'Approved',
  'ordered': 'Ordered',
  'received': 'Received',
  'rejected': 'Rejected',
  'cancelled': 'Cancelled',
};
const _moveTypes = <Opt>[
  (value: 'in', label: 'Stock received (add)'),
  (value: 'out', label: 'Stock used (remove)'),
  (value: 'adjust', label: 'Stock count (set total)'),
];

String _qty(dynamic v) {
  final n = (v as num?) ?? 0;
  return n == n.truncate() ? '${n.truncate()}' : '$n';
}

class _InventoryPageState extends State<InventoryPage> {
  late String _tab = widget.tab ?? 'stock';
  String _q = '';

  @override
  Widget build(BuildContext context) => DataPage(
    path: '/admin/inventory',
    load: (ctx) async => Map<String, dynamic>.from(await ApiScope.read(ctx).get('/api/app/inventory') as Map),
    builder: (context, d, reload) {
      final stock = List<Map>.from(d['stock'] ?? const []);
      final suppliers = List<Map>.from(d['suppliers'] ?? const []);
      final purchases = List<Map>.from(d['purchases'] ?? const []);
      final x = _Inv(
        divisions: [for (final v in List<Map>.from(d['divisions'] ?? const [])) (value: '${v['slug']}', label: '${v['name']}')],
        stock: stock,
        suppliers: suppliers,
        canEdit: d['canEdit'] == true,
        canApprove: d['canApprove'] == true,
        reload: reload,
      );
      bool low(Map s) => ((s['reorderLevel'] as num?) ?? 0) > 0 && ((s['quantity'] as num?) ?? 0) <= (s['reorderLevel'] as num);
      return [
        PageTitle('Stock and suppliers',
            sub: 'Track materials, reorder before you run out, and approve purchases.',
            action: paperRound(context, title: 'Stock list', href: '/api/papers/list/stock')),
        Segmented(
          items: const [('stock', 'Stock'), ('suppliers', 'Suppliers'), ('purchases', 'Purchases')],
          badges: {'stock': stock.where(low).length, 'purchases': purchases.where((p) => p['status'] == 'pending_approval').length},
          current: _tab,
          onChanged: (t) => setState(() => _tab = t),
        ),
        switch (_tab) {
          'suppliers' => _suppliersTab(context, x),
          'purchases' => _purchasesTab(context, x, purchases),
          _ => _stockTab(context, x, low),
        },
      ];
    },
  );

  Widget _stockTab(BuildContext context, _Inv x, bool Function(Map) low) {
    final c = C.of(context);
    final q = _q.toLowerCase();
    final shown = x.stock.where((s) => q.isEmpty || '${s['name']} ${s['sku']}'.toLowerCase().contains(q)).toList();
    return gapCol([
      Row(
        children: [
          Expanded(
            child: ZSearchField(hint: 'Search stock…', onChanged: (v) => setState(() => _q = v.trim())),
          ),
          if (x.canEdit) ...[const SizedBox(width: 12), ZButton('New item', icon: 'plus', size: 'sm', onPressed: () => _item(context, x, null))],
        ],
      ),
      DataCards<Map>(
        rows: shown,
        empty: const EmptyState(icon: 'box', title: 'No stock items', body: 'Add materials and supplies you want to track.'),
        columns: [
          (
            label: 'Item',
            cell: (s) {
              final sub = '${s['sku'] ?? ''}${'${s['location'] ?? ''}'.isNotEmpty ? ' · ${s['location']}' : ''}';
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${s['name']}'),
                  if (sub.isNotEmpty) Text(sub, style: T.xs.copyWith(color: c.muted)),
                ],
              );
            },
          ),
          (label: 'Division', cell: (s) => Text(x.divisionName(s['division']))),
          (
            label: 'On hand',
            cell: (s) => Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${_qty(s['quantity'])} ${s['unit'] ?? ''}'),
                if (low(s)) const StatusPill('Low', tone: 'warning', dot: false),
              ],
            ),
          ),
          (label: 'Unit cost', cell: (s) => Text(((s['unitCost'] as num?) ?? 0) != 0 ? naira(s['unitCost'] as num) : '–')),
          (label: 'Supplier', cell: (s) => Text(x.supplierName(s['supplierId']) ?? '–')),
          (
            label: '',
            cell: (s) => !x.canEdit
                ? const SizedBox.shrink()
                : Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ZButton('Move', size: 'sm', variant: BtnVariant.soft, onPressed: () => _move(context, x, s)),
                      ZButton('Edit', size: 'sm', variant: BtnVariant.ghost, onPressed: () => _item(context, x, s)),
                    ],
                  ),
          ),
        ],
      ),
    ], 16);
  }

  Widget _suppliersTab(BuildContext context, _Inv x) {
    final c = C.of(context);
    return gapCol([
      if (x.canEdit)
        Align(
          alignment: Alignment.centerRight,
          child: ZButton('New supplier', icon: 'plus', size: 'sm', onPressed: () => _supplier(context, x, null)),
        ),
      if (x.suppliers.isEmpty)
        const EmptyState(icon: 'truck', title: 'No suppliers yet')
      else
        gapCol([
          for (final s in x.suppliers)
            ZCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${s['name']}', style: T.lg.copyWith(color: c.ink)),
                        Text(
                          [s['contact'], s['phone'], s['email']].where((v) => '${v ?? ''}'.isNotEmpty).join(' · ').ifEmpty('No contact details'),
                          style: T.sm.copyWith(color: c.muted),
                        ),
                        if ('${s['address'] ?? ''}'.isNotEmpty) Text('${s['address']}', style: T.sm.copyWith(color: c.muted)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (s['active'] == false) const StatusPill('Inactive', dot: false),
                      if (s['active'] == false && x.canEdit) const SizedBox(height: 8),
                      if (x.canEdit) ZButton('Edit', size: 'sm', variant: BtnVariant.soft, onPressed: () => _supplier(context, x, s)),
                    ],
                  ),
                ],
              ),
            ),
        ], 12),
    ], 16);
  }

  Widget _purchasesTab(BuildContext context, _Inv x, List<Map> purchases) {
    final c = C.of(context);
    return gapCol([
      if (x.canEdit)
        Align(
          alignment: Alignment.centerRight,
          child: ZButton('New purchase', icon: 'plus', size: 'sm', onPressed: x.suppliers.isEmpty ? null : () => _purchase(context, x)),
        ),
      DataCards<Map>(
        rows: purchases,
        empty: const EmptyState(icon: 'receipt', title: 'No purchases yet'),
        columns: [
          (
            label: 'Purchase',
            cell: (p) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${p['number'] ?? ''}'),
                Text('${p['when'] ?? ''}', style: T.xs.copyWith(color: c.muted)),
              ],
            ),
          ),
          (label: 'Supplier', cell: (p) => Text('${p['supplierName'] ?? ''}')),
          (label: 'Division', cell: (p) => Text(x.divisionName(p['division']))),
          (label: 'Total', cell: (p) => Text(naira(p['total'] as num?))),
          (label: 'Status', cell: (p) => StatusPill(_pLabel['${p['status']}'] ?? '${p['status']}', tone: _pTone['${p['status']}'] ?? 'neutral')),
          (label: '', cell: (p) => _poActions(context, x, p)),
        ],
      ),
    ], 16);
  }

  Widget _poActions(BuildContext context, _Inv x, Map p) {
    final st = p['status'];
    final b = <Widget>[
      if (x.canApprove && st == 'pending_approval') ...[
        ZButton('Approve', size: 'sm', onPressed: () => x.call(context, {'action': 'purchase.approve', 'id': p['id']}, 'Purchase approved.')),
        ZButton(
          'Reject',
          size: 'sm',
          variant: BtnVariant.outline,
          onPressed: () => x.call(context, {'action': 'purchase.reject', 'id': p['id']}, 'Purchase rejected.'),
        ),
      ],
      if (x.canEdit && st == 'approved')
        ZButton(
          'Mark ordered',
          size: 'sm',
          variant: BtnVariant.soft,
          onPressed: () => x.call(context, {'action': 'purchase.ordered', 'id': p['id']}, 'Marked as ordered.'),
        ),
      if (x.canEdit && (st == 'approved' || st == 'ordered'))
        ZButton(
          'Receive',
          size: 'sm',
          onPressed: () => x.call(context, {'action': 'purchase.receive', 'id': p['id']}, 'Received and stock updated.'),
        ),
    ];
    return b.isEmpty ? const SizedBox.shrink() : Wrap(spacing: 8, runSpacing: 8, children: b);
  }

  // ───── drawers ─────

  Future<void> _item(BuildContext context, _Inv x, Map? s) async {
    final f = RecordForm({
      'name': s?['name'] ?? '',
      'sku': s?['sku'] ?? '',
      'unit': s?['unit'] ?? 'pcs',
      'division': s?['division'] ?? x.divisions.firstOrNull?.value ?? 'group',
      'supplierId': s?['supplierId'] ?? '',
      'reorderLevel': ((s?['reorderLevel'] as num?) ?? 0) != 0 ? _qty(s!['reorderLevel']) : '',
      'unitCost': ((s?['unitCost'] as num?) ?? 0) != 0 ? _qty(s!['unitCost']) : '',
      'location': s?['location'] ?? '',
    });
    final supplierOpts = <Opt>[(value: '', label: 'None'), for (final p in x.suppliers) (value: '${p['id']}', label: '${p['name']}')];
    await x.drawer(
      context,
      f: f,
      title: s?['id'] != null ? 'Edit stock item' : 'New stock item',
      submit: 'Save',
      ready: () => f.s('name').isNotEmpty,
      run: (ctx) => x.post(ctx, {
        'action': 'stock.save',
        'id': ?s?['id'],
        'item': {
          'name': f.s('name'),
          'sku': f.s('sku'),
          'division': f.v['division'],
          'unit': f.s('unit').isEmpty ? 'pcs' : f.s('unit'),
          'reorderLevel': f.n('reorderLevel'),
          'unitCost': f.n('unitCost'),
          'supplierId': '${f.v['supplierId']}'.isEmpty ? null : f.v['supplierId'],
          'location': f.s('location'),
          'notes': s?['notes'] ?? '',
        },
      }, 'Item saved.'),
      body: (ctx, set) => gapCol([
        Field(
          label: 'Name',
          required: true,
          child: ZInput(controller: f.t('name'), onChanged: (_) => set(() {})),
        ),
        Field(
          label: 'Code (SKU)',
          child: ZInput(controller: f.t('sku')),
        ),
        Field(
          label: 'Unit',
          child: ZInput(controller: f.t('unit')),
        ),
        Field(
          label: 'Division',
          child: ZSelect(value: '${f.v['division']}', title: 'Division', options: x.divisions, onChanged: (v) => set(() => f.v['division'] = v)),
        ),
        Field(
          label: 'Supplier',
          child: ZSelect(
            value: '${f.v['supplierId']}',
            title: 'Supplier',
            placeholder: 'None',
            options: supplierOpts,
            onChanged: (v) => set(() => f.v['supplierId'] = v),
          ),
        ),
        Field(
          label: 'Reorder level',
          hint: 'Warn when stock falls to this.',
          child: ZInput(controller: f.t('reorderLevel'), keyboard: const TextInputType.numberWithOptions(decimal: true)),
        ),
        Field(
          label: 'Unit cost (₦)',
          child: ZInput(controller: f.t('unitCost'), keyboard: const TextInputType.numberWithOptions(decimal: true)),
        ),
        Field(
          label: 'Location',
          child: ZInput(controller: f.t('location')),
        ),
      ]),
    );
  }

  Future<void> _move(BuildContext context, _Inv x, Map s) async {
    final f = RecordForm({'type': 'in', 'qty': '', 'reason': ''});
    await x.drawer(
      context,
      f: f,
      sheet: true,
      title: 'Move stock: ${s['name']}',
      submit: 'Save',
      run: (ctx) =>
          x.post(ctx, {'action': 'stock.move', 'id': s['id'], 'type': f.v['type'], 'qty': f.n('qty'), 'reason': f.s('reason')}, 'Stock updated.'),
      body: (ctx, set) => gapCol([
        mutedText(ctx, 'On hand: ${_qty(s['quantity'])} ${s['unit'] ?? ''}'),
        Field(
          label: 'What happened?',
          child: ZSelect(value: '${f.v['type']}', title: 'Type', options: _moveTypes, onChanged: (v) => set(() => f.v['type'] = v)),
        ),
        Field(
          label: f.v['type'] == 'adjust' ? 'Counted total' : 'Quantity',
          child: ZInput(controller: f.t('qty'), keyboard: const TextInputType.numberWithOptions(decimal: true)),
        ),
        Field(
          label: 'Reason or order reference',
          child: ZInput(controller: f.t('reason')),
        ),
      ]),
    );
  }

  Future<void> _supplier(BuildContext context, _Inv x, Map? s) async {
    final f = RecordForm({
      'name': s?['name'] ?? '',
      'contact': s?['contact'] ?? '',
      'phone': s?['phone'] ?? '',
      'email': s?['email'] ?? '',
      'address': s?['address'] ?? '',
      'notes': s?['notes'] ?? '',
      'active': s?['active'] != false,
    });
    await x.drawer(
      context,
      f: f,
      title: s?['id'] != null ? 'Edit supplier' : 'New supplier',
      submit: 'Save',
      ready: () => f.s('name').isNotEmpty,
      run: (ctx) => x.post(ctx, {
        'action': 'supplier.save',
        'id': ?s?['id'],
        'supplier': {
          for (final k in ['name', 'contact', 'phone', 'email', 'address', 'notes']) k: f.s(k),
          'active': f.v['active'] != false,
        },
      }, 'Supplier saved.'),
      body: (ctx, set) => gapCol([
        Field(
          label: 'Name',
          required: true,
          child: ZInput(controller: f.t('name'), onChanged: (_) => set(() {})),
        ),
        Field(
          label: 'Contact person',
          child: ZInput(controller: f.t('contact')),
        ),
        Field(
          label: 'Phone',
          child: ZInput(controller: f.t('phone'), keyboard: TextInputType.phone),
        ),
        Field(
          label: 'Email',
          child: ZInput(controller: f.t('email'), keyboard: TextInputType.emailAddress),
        ),
        Field(
          label: 'Address',
          child: ZInput(controller: f.t('address')),
        ),
        Field(
          label: 'Notes',
          child: ZInput(controller: f.t('notes'), lines: 2),
        ),
        ZSwitch(value: f.v['active'] != false, label: 'Active supplier', onChanged: (v) => set(() => f.v['active'] = v)),
      ]),
    );
  }

  Future<void> _purchase(BuildContext context, _Inv x) async {
    final c = C.of(context);
    final f = RecordForm({'supplierId': '${x.suppliers.first['id']}', 'division': x.divisions.firstOrNull?.value ?? 'group', 'notes': ''});
    final lines = <({TextEditingController name, TextEditingController qty, TextEditingController cost, List<String> stock})>[];
    void add() => lines.add((name: TextEditingController(), qty: TextEditingController(text: '1'), cost: TextEditingController(), stock: ['']));
    add();
    num total() => lines.fold<num>(0, (t, l) => t + numOf(l.qty.text) * numOf(l.cost.text));
    await x.drawer(
      context,
      f: f,
      title: 'New purchase',
      submit: 'Submit for approval',
      ready: () => lines.any((l) => l.name.text.trim().isNotEmpty),
      run: (ctx) => x.post(ctx, {
        'action': 'purchase.create',
        'purchase': {
          'supplierId': f.v['supplierId'],
          'division': f.v['division'],
          'notes': f.s('notes'),
          'items': [
            for (final l in lines)
              if (l.name.text.trim().isNotEmpty)
                {
                  'name': l.name.text.trim(),
                  'qty': numOf(l.qty.text),
                  'unitCost': numOf(l.cost.text),
                  'stockItemId': l.stock[0].isEmpty ? null : l.stock[0],
                },
          ],
        },
      }, 'Purchase submitted for approval.'),
      body: (ctx, set) {
        final stockOpts = <Opt>[
          (value: '', label: 'Not tracked in stock'),
          for (final s in x.stock)
            if (s['division'] == f.v['division'] || s['division'] == 'group') (value: '${s['id']}', label: '${s['name']}'),
        ];
        return gapCol([
          Field(
            label: 'Supplier',
            child: ZSelect(
              value: '${f.v['supplierId']}',
              title: 'Supplier',
              options: [for (final s in x.suppliers) (value: '${s['id']}', label: '${s['name']}')],
              onChanged: (v) => set(() => f.v['supplierId'] = v),
            ),
          ),
          Field(
            label: 'Division',
            child: ZSelect(value: '${f.v['division']}', title: 'Division', options: x.divisions, onChanged: (v) => set(() => f.v['division'] = v)),
          ),
          gapCol([
            for (final (i, l) in lines.indexed)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: c.panel.withValues(alpha: .5), borderRadius: BorderRadius.circular(16)),
                child: gapCol([
                  ZInput(controller: l.name, hint: 'Item', onChanged: (_) => set(() {})),
                  ZSelect(
                    value: l.stock[0],
                    title: 'Link to stock item',
                    placeholder: 'Not tracked in stock',
                    options: stockOpts,
                    onChanged: (v) => set(() {
                      l.stock[0] = v;
                      if (l.name.text.isEmpty) l.name.text = '${x.stock.where((s) => '${s['id']}' == v).firstOrNull?['name'] ?? ''}';
                    }),
                  ),
                  ZInput(
                    controller: l.qty,
                    hint: 'Qty',
                    keyboard: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => set(() {}),
                  ),
                  ZInput(
                    controller: l.cost,
                    hint: 'Unit ₦',
                    keyboard: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => set(() {}),
                  ),
                  ZButton(
                    '',
                    icon: 'trash',
                    size: 'sm',
                    block: true,
                    variant: BtnVariant.ghost,
                    onPressed: lines.length == 1
                        ? null
                        : () => set(() {
                            final r = lines.removeAt(i);
                            disposeLater([r.name, r.qty, r.cost]);
                          }),
                  ),
                ], 8),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: ZButton('Add a line', icon: 'plus', size: 'sm', variant: BtnVariant.soft, onPressed: () => set(add)),
            ),
          ], 12),
          Field(
            label: 'Notes',
            child: ZInput(controller: f.t('notes'), lines: 2),
          ),
          Text('Total ${naira(total())}', style: T.xl.copyWith(color: c.ink)),
        ]);
      },
    );
    disposeLater([
      for (final l in lines) ...[l.name, l.qty, l.cost],
    ]);
  }
}

/// What the tabs and drawers share.
class _Inv {
  const _Inv({
    required this.divisions,
    required this.stock,
    required this.suppliers,
    required this.canEdit,
    required this.canApprove,
    required this.reload,
  });
  final List<Opt> divisions;
  final List<Map> stock, suppliers;
  final bool canEdit, canApprove;
  final Future<void> Function() reload;

  String divisionName(dynamic slug) => divisions.where((d) => d.value == '$slug').firstOrNull?.label ?? 'Group';
  String? supplierName(dynamic id) => suppliers.where((s) => s['id'] == id).firstOrNull?['name']?.toString();

  /// POST /api/admin/inventory with a toast; true when it went through.
  Future<bool> post(BuildContext context, Map<String, dynamic> body, String done) =>
      act(context, () async => await ApiScope.read(context).post('/api/admin/inventory', body), done: done);

  /// A one-tap action from a list (approve, receive…), then reload.
  Future<void> call(BuildContext context, Map<String, dynamic> body, String done) async {
    if (await post(context, body, done)) await reload();
  }

  Future<void> drawer(
    BuildContext context, {
    required RecordForm f,
    required String title,
    required String submit,
    required Future<bool> Function(BuildContext ctx) run,
    required Widget Function(BuildContext ctx, StateSetter set) body,
    bool Function()? ready,
    bool sheet = false,
  }) async {
    final ok = await actionDrawer(context, title: title, body: body, submit: submit, ready: ready, run: run, sheet: sheet);
    f.dispose();
    if (ok) await reload();
  }
}

extension on String {
  String ifEmpty(String v) => isEmpty ? v : this;
}
