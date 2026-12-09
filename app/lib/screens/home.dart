import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../state.dart';
import '../connect.dart';
import '../theme.dart';
import '../widgets.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.state, required this.onCall, required this.onTasks});

  final PolState state;
  final VoidCallback onCall;
  final VoidCallback onTasks;

  @override
  Widget build(BuildContext context) {
    final header = _Header(state: state);
    if (!isWide(context)) {
      return Column(children: [
        header,
        Expanded(child: _Stage(state: state, height: 384)),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            if (state.needed case final service?) ...[
              ConnectionPrompt(state: state, service: service),
              const SizedBox(height: 16),
            ],
            _TalkButton(onCall: onCall),
            if (state.waiting.isNotEmpty) ...[
              const SizedBox(height: 16),
              _WaitingCard(task: state.waiting.first, onOpen: onTasks),
            ],
          ]),
        ),
      ]);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(children: [
        header,
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Card.filled(
                margin: EdgeInsets.zero,
                color: context.colors.surfaceContainerLow,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                  child: Column(children: [
                    Expanded(child: _Stage(state: state, height: 480)),
                    SizedBox(width: 320, child: _TalkButton(onCall: onCall)),
                  ]),
                ),
              ),
            ),
            const SizedBox(width: 24),
            SizedBox(width: 440, child: _Aside(state: state, onTasks: onTasks)),
          ]),
        ),
      ]),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.state});

  final PolState state;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 64,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: isWide(context) ? 0 : 16),
          child: Row(children: [
            Expanded(child: Text('Bonjour', style: isWide(context) ? context.text.headlineSmall : context.text.titleLarge)),
            OnlineChip(online: state.online, loading: !state.loaded),
            if (isWide(context) && state.machine != null) ...[
              const SizedBox(width: 8),
              InfoPill(icon: Icons.laptop, label: 'Relais · ${state.machine}'),
            ],
          ]),
        ),
      );
}

class _Stage extends StatelessWidget {
  const _Stage({required this.state, required this.height});

  final PolState state;
  final double height;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, 0.1),
            radius: 0.8,
            colors: [context.pol.glow, context.colors.surfaceContainerLow.withValues(alpha: 0)],
          ),
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: LayoutBuilder(
            builder: (context, box) => BreathingAvatar(
              playful: true,
              asset: state.body,
              height: box.maxHeight.isFinite ? box.maxHeight.clamp(0, height) : height,
              semantic: "Pol, l'avatar : un singe polaire au visage en cœur",
            ),
          ),
        ),
      );
}

class _TalkButton extends StatelessWidget {
  const _TalkButton({required this.onCall});

  final VoidCallback onCall;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        height: 56,
        child: FilledButton.icon(
          onPressed: onCall,
          icon: AudioLinesIcon(color: context.colors.onPrimary),
          label: const Text('Parler à Pol'),
          style: FilledButton.styleFrom(textStyle: context.text.titleMedium),
        ),
      );
}

class _WaitingCard extends StatelessWidget {
  const _WaitingCard({required this.task, required this.onOpen});

  final PolTask task;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Card.outlined(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Question de ${task.agentName}', style: context.text.labelMedium?.copyWith(color: context.colors.primary)),
                Text(task.title, style: context.text.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
              ]),
            ),
            const SizedBox(width: 16),
            FilledButton.tonal(onPressed: onOpen, child: const Text('Voir')),
          ]),
        ),
      );
}

class _Aside extends StatelessWidget {
  const _Aside({required this.state, required this.onTasks});

  final PolState state;
  final VoidCallback onTasks;

  @override
  Widget build(BuildContext context) {
    final working = state.tasks.take(4).toList();
    return ListView(children: [
      if (state.needed case final service?) ...[
        ConnectionPrompt(state: state, service: service),
        const SizedBox(height: 16),
      ],
      if (state.waiting.isNotEmpty) ...[
        const SectionTitle('À valider', padding: EdgeInsets.only(bottom: 8)),
        for (final task in state.waiting.take(3))
          Padding(padding: const EdgeInsets.only(bottom: 8), child: _WaitingCard(task: task, onOpen: onTasks)),
        const SizedBox(height: 16),
      ],
      const SectionTitle('Agents au travail', padding: EdgeInsets.only(bottom: 8)),
      if (working.isEmpty)
        Text('Aucune tâche pour l’instant. Demande à Pol de confier un travail à Claude.',
            style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant)),
      for (final task in working) TaskTile(task: task, onTap: onTasks, dense: true),
    ]);
  }
}

/// Ligne de tâche, partagée par l'Accueil et l'onglet Tâches.
class TaskTile extends StatelessWidget {
  const TaskTile({super.key, required this.task, this.onTap, this.selected = false, this.dense = false});

  final PolTask task;
  final VoidCallback? onTap;
  final bool selected;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final (label, color, bg, fg) = switch (task.state) {
      TaskState.waiting => ('À valider', context.colors.primary, context.colors.primaryContainer, context.colors.onPrimaryContainer),
      TaskState.done => ('Terminé', context.pol.success, context.pol.successContainer, context.pol.onSuccessContainer),
      TaskState.failed => ('Échec', context.colors.error, context.colors.surfaceContainerHighest, context.colors.onSurfaceVariant),
      _ => ('En cours', context.colors.onSurfaceVariant, context.colors.surfaceContainerHighest, context.colors.onSurfaceVariant),
    };
    return ListTile(
      contentPadding: EdgeInsets.symmetric(horizontal: dense ? 0 : 16, vertical: 4),
      selected: selected,
      selectedTileColor: context.colors.secondaryContainer,
      selectedColor: context.colors.onSecondaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      leading: LeadingIcon(Icons.code, background: bg, foreground: fg),
      title: Text(task.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text('${task.agentName} · ${_ago(task.updated)}'
          '${task.autoAnswers > 0 ? ' · ${task.autoAnswers} réponse${task.autoAnswers > 1 ? 's' : ''} de Pol' : ''}'),
      trailing: Text(label, style: context.text.labelMedium?.copyWith(color: color)),
      onTap: onTap,
    );
  }
}

String _ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'à l’instant';
  if (d.inHours < 1) return 'il y a ${d.inMinutes} min';
  if (d.inDays < 1) return 'il y a ${d.inHours} h';
  return 'il y a ${d.inDays} j';
}
