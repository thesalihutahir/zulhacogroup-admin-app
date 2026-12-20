import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/widgets.dart';
import '../main.dart';
import 'web.dart';

/// The person's own tasks. Creating and assigning tasks stays on the website.
class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});
  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  bool _showDone = false;
  static const _labels = {'todo': 'To do', 'doing': 'Doing', 'done': 'Done'};

  @override
  Widget build(BuildContext context) {
    final api = ApiScope.read(context);
    return Scaffold(
      appBar: AppBar(title: const Text('My tasks'), actions: [
        if (api.can('tasks:assign'))
          IconButton(tooltip: 'All tasks on the website', icon: const Icon(Icons.open_in_browser),
              onPressed: () => openWeb(context, '/admin/tasks')),
      ]),
      body: Loader<List<Map>>(
        load: () async => List<Map>.from((await api.get('/api/app/tasks'))['items'] ?? []),
        builder: (context, all, reload) {
          final rows = all.where((t) => _showDone || t['status'] != 'done').toList();
          final today = lagos(DateTime.now().millisecondsSinceEpoch).toIso8601String().substring(0, 10);
          return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Show finished tasks'),
              value: _showDone,
              onChanged: (v) => setState(() => _showDone = v),
            ),
            if (rows.isEmpty) const Empty('No open tasks.', icon: Icons.task_alt),
            for (final t in rows) ...[
              CardTile(
                onTap: () => _open(context, t, reload),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                        child: Text(t['title'] ?? '',
                            style: TextStyle(
                                fontWeight: FontWeight.w600,
                                decoration: t['status'] == 'done' ? TextDecoration.lineThrough : null))),
                    Pill(_labels[t['status']] ?? humanize(t['status']), tone: taskTone(t['status'])),
                  ]),
                  if (t['dueDate'] != null) ...[
                    const SizedBox(height: 4),
                    Text('Due ${fmtIsoDate(t['dueDate'])}',
                        style: TextStyle(
                            fontSize: 12.5,
                            color: t['status'] != 'done' && (t['dueDate'] as String).compareTo(today) < 0
                                ? Theme.of(context).colorScheme.error
                                : Theme.of(context).colorScheme.onSurfaceVariant)),
                  ],
                ]),
              ),
              const SizedBox(height: 8),
            ],
          ]);
        },
      ),
    );
  }

  Future<void> _open(BuildContext context, Map t, Future<void> Function() reload) async {
    final api = ApiScope.read(context);
    final checklist = List<Map>.from(t['checklist'] ?? []).map(Map<String, dynamic>.from).toList();
    var status = t['status'] as String? ?? 'todo';
    final changed = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t['title'] ?? '', style: Theme.of(ctx).textTheme.titleMedium),
              if ((t['notes'] ?? '') != '') ...[const SizedBox(height: 6), Text(t['notes'])],
              const SizedBox(height: 14),
              SegmentedButton<String>(
                segments: [for (final e in _labels.entries) ButtonSegment(value: e.key, label: Text(e.value))],
                selected: {status},
                onSelectionChanged: (s) => set(() => status = s.first),
              ),
              if (checklist.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final c in checklist)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: c['done'] == true,
                    title: Text(c['text'] ?? ''),
                    onChanged: (v) => set(() => c['done'] = v ?? false),
                  ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    final ok = await act(
                        ctx,
                        () => api.post('/api/admin/tasks', {
                              'action': 'progress',
                              'id': t['id'],
                              'status': status,
                              if (checklist.isNotEmpty) 'checklist': checklist,
                            }));
                    if (ok && ctx.mounted) Navigator.pop(ctx, true);
                  },
                  child: const Text('Save'),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
    if (changed == true) reload();
  }
}
