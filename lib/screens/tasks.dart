import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
import '../main.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import 'page.dart';

/// /admin/tasks, as on the website (TasksView): My tasks / All tasks, New task, search, Board or List,
/// and the task drawer (edit for people who assign, status and checklist for the person doing it).
/// Data: GET /api/app/tasks (same tasks, people and rights as the website page). Writes: POST /api/admin/tasks.
class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});
  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  String _tab = 'mine', _view = 'board', _q = '';
  final _page = GlobalKey<DataPageState>();

  Future<bool> _post(Map<String, dynamic> body, String done) =>
      act(context, () => ApiScope.read(context).post('/api/admin/tasks', body), done: done);

  Future<void> _progress(Map t, Map<String, dynamic> patch) async {
    if (await _post({'action': 'progress', 'id': t['id'], ...patch}, 'Updated.')) _page.currentState?.reload();
  }

  Future<void> _open(Map<String, dynamic> d, Map task, {bool isNew = false}) async {
    final key = GlobalKey<_TaskFormState>();
    final title = TextEditingController(text: '${task['title'] ?? ''}');
    final busy = ValueNotifier(false);
    final editable = d['canAssign'] == true && (isNew || task['canEdit'] == true);
    final changed = await showZDrawer<bool>(
      context,
      title: isNew ? 'New task' : 'Task',
      body: (ctx) => _TaskForm(key: key, d: d, task: task, isNew: isNew, editable: editable, title: title, busy: busy, post: _post),
      footer: (ctx) => [
        if (editable && !isNew) ZButton('Delete', size: 'sm', variant: BtnVariant.danger, onPressed: () => key.currentState?.remove()),
        ZButton(editable ? 'Cancel' : 'Close', size: 'sm', variant: BtnVariant.outline, onPressed: () => Navigator.of(ctx).pop(!editable)),
        if (editable)
          ListenableBuilder(
            listenable: Listenable.merge([title, busy]),
            builder: (_, _) => ZButton('Save',
                size: 'sm', loading: busy.value, onPressed: title.text.trim().length < 2 ? null : () => key.currentState?.save()),
          ),
      ],
    );
    title.dispose();
    busy.dispose();
    if (changed == true) _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.of(context);
    return DataPage(
      key: _page,
      path: '/admin/tasks',
      load: (_) async => Map<String, dynamic>.from(await api.get('/api/app/tasks') as Map),
      builder: (context, d, reload) {
        final all = List<Map>.from(d['items'] ?? const []);
        final mine = all.where((t) => t['mine'] == true).toList();
        final list = (_tab == 'mine' ? mine : all)
            .where((t) => _q.isEmpty || '${t['title']} ${t['assignedName'] ?? ''}'.toLowerCase().contains(_q.toLowerCase()))
            .toList();
        final canAssign = d['canAssign'] == true;
        final assignDivs = d['assignDivisions'] as List?;
        final divOpts = optsFrom(d['divisions']).where((o) => assignDivs == null || assignDivs.contains(o.value)).toList();
        return [
          PageTitle('Tasks', sub: 'Assign work, track due dates and tick off checklists.'),
          Row(children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Segmented(
                  fill: true,
                  items: [('mine', 'My tasks'), if (d['canViewAll'] == true) ('all', 'All tasks')],
                  badges: {'mine': mine.where((t) => t['status'] != 'done').length},
                  current: _tab,
                  onChanged: (v) => setState(() => _tab = v),
                ),
              ),
            ),
            if (canAssign) ...[
              const SizedBox(width: 12),
              ZButton('New task',
                  icon: 'plus',
                  size: 'sm',
                  onPressed: () => _open(d, {
                        'title': '',
                        'description': '',
                        'division': divOpts.isEmpty ? 'group' : divOpts.first.value,
                        'assignedTo': '',
                        'dueDate': '',
                        'priority': 'normal',
                        'checklist': <Map>[],
                      }, isNew: true)),
            ],
          ]),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ZSearchField(hint: 'Search tasks…', onChanged: (v) => setState(() => _q = v.trim())),
            const SizedBox(height: 12),
            Segmented(items: const [('board', 'Board'), ('list', 'List')], current: _view, onChanged: (v) => setState(() => _view = v)),
          ]),
          if (list.isEmpty)
            EmptyState(
                icon: 'task', title: 'No tasks here', body: _tab == 'mine' ? 'Tasks assigned to you will appear here.' : 'Nothing matches.')
          else if (_view == 'board')
            ZBoard(
              columns: _cols(d),
              items: [
                for (final t in list)
                  (
                    id: '${t['id']}',
                    col: '${t['status']}',
                    title: '${t['title']}',
                    subtitle: '${t['subtitle']}',
                    badge: t['badge'] is Map ? (tone: '${t['badge']['tone']}', text: '${t['badge']['text']}') : null,
                  )
              ],
              onMove: (it, to) => _progress(list.firstWhere((t) => t['id'] == it.id), {'status': to}),
              onOpen: (it) => _open(d, list.firstWhere((t) => t['id'] == it.id)),
            )
          else
            Column(children: [
              for (final t in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: ZCard(
                    padding: const EdgeInsets.all(16),
                    onTap: () => _open(d, t),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${t['title']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                          Text('${t['subtitle']}', style: T.sm.copyWith(color: C.of(context).muted)),
                        ]),
                      ),
                      const SizedBox(width: 12),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        if (t['overdue'] == true) ...[const StatusPill('Overdue', tone: 'danger'), const SizedBox(height: 4)],
                        StatusPill('${t['statusLabel']}', tone: '${t['statusTone']}'),
                      ]),
                    ]),
                  ),
                ),
            ]),
        ];
      },
    );
  }
}

/// The task drawer's body. Pops `true` after a change was saved.
class _TaskForm extends StatefulWidget {
  const _TaskForm(
      {super.key,
      required this.d,
      required this.task,
      required this.isNew,
      required this.editable,
      required this.title,
      required this.busy,
      required this.post});
  final Map<String, dynamic> d;
  final Map task;
  final bool isNew, editable;
  final TextEditingController title;
  final ValueNotifier<bool> busy;
  final Future<bool> Function(Map<String, dynamic> body, String done) post;
  @override
  State<_TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<_TaskForm> {
  late final Map<String, dynamic> f = {
    ...Map<String, dynamic>.from(widget.task),
    'checklist': [for (final c in (widget.task['checklist'] as List? ?? const [])) Map<String, dynamic>.from(c as Map)],
  };
  late final _desc = TextEditingController(text: '${f['description'] ?? ''}');
  final Map<String, TextEditingController> _items = {};

  bool get _editable => widget.editable;
  List get _checklist => f['checklist'] as List;
  String _id() => List.generate(8, (_) => 'abcdefghijklmnopqrstuvwxyz0123456789'[Random().nextInt(36)]).join();
  TextEditingController _ctl(Map c) => _items.putIfAbsent('${c['id']}', () => TextEditingController(text: '${c['text'] ?? ''}'));

  @override
  void dispose() {
    _desc.dispose();
    for (final c in _items.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    widget.busy.value = true;
    final ok = await widget.post({
      'action': widget.isNew ? 'create' : 'update',
      if (!widget.isNew) 'id': widget.task['id'],
      'prevAssignee': widget.task['assignedTo'],
      'task': {
        'title': widget.title.text.trim(),
        'description': _desc.text,
        'division': f['division'],
        'assignedTo': (f['assignedTo'] ?? '') == '' ? null : f['assignedTo'],
        'dueDate': (f['dueDate'] ?? '') == '' ? null : f['dueDate'],
        'priority': f['priority'],
        'checklist': [for (final c in _checklist) {...c, 'text': _ctl(c).text}],
        'related': f['related'],
      },
    }, 'Task saved.');
    widget.busy.value = false;
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  Future<void> remove() async {
    if (!await confirmSheet(context, title: 'Delete this task?', message: 'This cannot be undone.', confirmLabel: 'Delete', danger: true)) {
      return;
    }
    if (await widget.post({'action': 'delete', 'id': widget.task['id']}, 'Task deleted.') && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _progress(Map<String, dynamic> patch) async {
    await widget.post({'action': 'progress', 'id': widget.task['id'], ...patch}, 'Updated.');
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final d = widget.d;
    final muted = T.base.copyWith(color: c.muted, height: 1.5);
    if (!_editable) {
      final pri = {for (final o in optsFrom(d['priorities'])) o.value: o.label};
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${f['title']}', style: T.xl.copyWith(fontWeight: FontWeight.w600, color: c.fg)),
        const SizedBox(height: 4),
        Text('${f['description'] ?? ''}'.isEmpty ? 'No details.' : '${f['description']}', style: muted),
        const SizedBox(height: 8),
        Text(
            '${(f['assignedName'] ?? '') == '' ? 'Unassigned' : f['assignedName']}'
            '${(f['dueDate'] ?? '') == '' ? '' : ' · due ${f['dueDate']}'} · ${pri[f['priority']] ?? f['priority']} priority',
            style: T.sm.copyWith(color: c.muted)),
        const SizedBox(height: 20),
        Field(
          label: 'Status',
          child: ZSelect(
            title: 'Status',
            value: '${f['status']}',
            options: _cols(d),
            onChanged: (v) {
              setState(() => f['status'] = v);
              _progress({'status': v});
            },
          ),
        ),
        if (_checklist.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('Checklist', style: T.sm.copyWith(color: c.muted)),
          const SizedBox(height: 8),
          for (var i = 0; i < _checklist.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ZCheckbox(
                value: _checklist[i]['done'] == true,
                label: '${_checklist[i]['text']}',
                onChanged: (v) {
                  setState(() => _checklist[i]['done'] = v);
                  _progress({'checklist': _checklist});
                },
              ),
            ),
        ],
      ]);
    }
    final assignDivs = d['assignDivisions'] as List?;
    final divOpts = optsFrom(d['divisions']).where((o) => assignDivs == null || assignDivs.contains(o.value)).toList();
    // Only people who take tasks in the task's division.
    bool takes(Map s) {
      final divs = s['divs'] as List?;
      return divs == null || (f['division'] == 'group' ? divs.isNotEmpty : divs.contains(f['division']));
    }

    final staff = List<Map>.from(d['staff'] ?? const []);
    final staffOpts = [
      (value: '', label: 'Unassigned'),
      for (final s in staff)
        if (takes(s) || s['uid'] == f['assignedTo']) (value: '${s['uid']}', label: '${s['name']}'),
    ];
    const gap = SizedBox(height: 20);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Field(label: 'Title', required: true, child: ZInput(controller: widget.title)),
      gap,
      Field(label: 'Details', child: ZInput(controller: _desc, lines: 3)),
      gap,
      Field(
          label: 'Division',
          child: ZSelect(title: 'Division', value: '${f['division']}', options: divOpts, onChanged: (v) => setState(() => f['division'] = v))),
      const SizedBox(height: 16),
      Field(
          label: 'Assigned to',
          child: ZSelect(
              title: 'Assigned to', value: '${f['assignedTo'] ?? ''}', options: staffOpts, onChanged: (v) => setState(() => f['assignedTo'] = v))),
      const SizedBox(height: 16),
      Field(label: 'Due date', child: ZDatePicker(value: '${f['dueDate'] ?? ''}', onChanged: (v) => setState(() => f['dueDate'] = v))),
      const SizedBox(height: 16),
      Field(
          label: 'Priority',
          child: ZSelect(
              title: 'Priority', value: '${f['priority']}', options: optsFrom(d['priorities']), onChanged: (v) => setState(() => f['priority'] = v))),
      if (f['related'] is Map) ...[
        gap,
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: c.panel.withValues(alpha: .6), borderRadius: BorderRadius.circular(12)),
          child: Text('Linked to ${f['related']['type']} ${f['related']['ref']}', style: T.sm.copyWith(color: c.muted)),
        ),
      ],
      gap,
      Text('Checklist', style: T.sm.copyWith(color: c.muted)),
      const SizedBox(height: 8),
      for (var i = 0; i < _checklist.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            ZCheckbox(value: _checklist[i]['done'] == true, onChanged: (v) => setState(() => _checklist[i]['done'] = v)),
            const SizedBox(width: 8),
            Expanded(child: ZInput(controller: _ctl(_checklist[i]), hint: 'Checklist item')),
            RoundButton('close', label: 'Remove', onTap: () => setState(() => _checklist.removeAt(i))),
          ]),
        ),
      ZButton('Add item',
          icon: 'plus',
          size: 'sm',
          variant: BtnVariant.soft,
          onPressed: () => setState(() => _checklist.add(<String, dynamic>{'id': _id(), 'text': '', 'done': false}))),
    ]);
  }
}

/// Board columns arrive as {id, label}.
List<Opt> _cols(Map d) => [for (final c in (d['columns'] as List? ?? const [])) (value: '${c['id']}', label: '${c['label']}')];
