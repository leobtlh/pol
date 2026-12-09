import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'home.dart';
import 'thread.dart';

enum _Filter { recurring, open, closed }

/// Onglet Tâches : liste ; sur grand écran, liste et fil côte à côte.
class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key, required this.state, required this.onCall});

  final PolState state;
  final VoidCallback onCall;

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  _Filter _filter = _Filter.open;
  int? _selected;

  List<PolTask> get _visible => switch (_filter) {
        _Filter.recurring => const [],
        _Filter.open => widget.state.tasks.where((t) => t.isOpen).toList(),
        _Filter.closed => widget.state.tasks.where((t) => !t.isOpen).toList(),
      };

  void _open(PolTask task) {
    if (isWide(context)) return setState(() => _selected = task.id);
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(task.title)),
        body: SafeArea(child: ThreadView(state: widget.state, taskId: task.id, showHeader: false)),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final tasks = _visible;
    final selected = _selected ?? (tasks.isEmpty ? null : tasks.first.id);
    final list = _TaskList(
      tasks: tasks,
      filter: _filter,
      selected: isWide(context) ? selected : null,
      onFilter: (f) => setState(() {
        _filter = f;
        _selected = null;
      }),
      onOpen: _open,
      onCall: widget.onCall,
      head: widget.state.head,
    );
    if (!isWide(context)) return list;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: 400, child: list),
        const SizedBox(width: 24),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Card.filled(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              color: context.colors.surfaceContainerLow,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
              child: selected == null
                  ? const Center(child: Text('Choisis une tâche pour voir la conversation.'))
                  : ThreadView(key: ValueKey(selected), state: widget.state, taskId: selected),
            ),
          ),
        ),
      ]),
    );
  }
}

class _TaskList extends StatelessWidget {
  const _TaskList({
    required this.tasks,
    required this.filter,
    required this.selected,
    required this.onFilter,
    required this.onOpen,
    required this.onCall,
    required this.head,
  });

  final List<PolTask> tasks;
  final _Filter filter;
  final int? selected;
  final ValueChanged<_Filter> onFilter;
  final ValueChanged<PolTask> onOpen;
  final VoidCallback onCall;
  final String head;

  static const _labels = {_Filter.recurring: 'Récurrentes', _Filter.open: 'En cours', _Filter.closed: 'Terminées'};

  @override
  Widget build(BuildContext context) {
    final pad = isWide(context) ? 0.0 : 16.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 64,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Row(children: [
            Expanded(child: Text('Tâches', style: isWide(context) ? context.text.headlineSmall : context.text.titleLarge)),
            FilledButton.tonalIcon(
              onPressed: onCall,
              icon: CircleAvatar(radius: 12, backgroundColor: context.colors.surfaceContainerHighest, backgroundImage: AssetImage(head)),
              label: const Text('Demander'),
            ),
          ]),
        ),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(pad, 0, pad, 16),
        child: Wrap(spacing: 8, children: [
          for (final f in _Filter.values)
            FilterChip(label: Text(_labels[f]!), selected: filter == f, onSelected: (_) => onFilter(f)),
        ]),
      ),
      Expanded(child: tasks.isEmpty ? _Empty(filter: filter) : _rows(pad)),
    ]);
  }

  Widget _rows(double pad) => ListView(
        padding: EdgeInsets.symmetric(horizontal: pad),
        children: [
          for (final task in tasks)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: TaskTile(task: task, selected: task.id == selected, onTap: () => onOpen(task)),
            ),
        ],
      );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.filter});

  final _Filter filter;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          switch (filter) {
            _Filter.recurring => 'Les tâches récurrentes arrivent bientôt\u00A0: «\u00A0fais-en une tâche chaque lundi\u00A0».',
            _Filter.open => 'Rien en cours. Dis à Pol\u00A0: «\u00A0demande à Claude de…\u00A0».',
            _Filter.closed => 'Aucune tâche terminée pour l’instant.',
          },
          style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant),
        ),
      );
}
