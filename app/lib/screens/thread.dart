import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:gpt_markdown/gpt_markdown.dart';

import '../api.dart';
import '../state.dart';
import '../theme.dart';

const _approve = 'Oui, vas-y.';
const _refuse = 'Non, ne le fais pas. Arrête-toi là et fais-moi un compte rendu.';

/// Le fil d'une tâche : les demandes en texte brut, les réponses de l'agent mises en page.
class ThreadView extends StatefulWidget {
  const ThreadView({super.key, required this.state, required this.taskId, this.showHeader = true});

  final PolState state;
  final int taskId;
  final bool showHeader;

  @override
  State<ThreadView> createState() => _ThreadViewState();
}

class _ThreadViewState extends State<ThreadView> {
  final _field = TextEditingController();
  PolTask? _task;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_load);
    _load();
  }

  @override
  void didUpdateWidget(ThreadView old) {
    super.didUpdateWidget(old);
    if (old.taskId != widget.taskId) _load();
  }

  @override
  void dispose() {
    widget.state.removeListener(_load);
    _field.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final task = await widget.state.api.task(widget.taskId);
      if (mounted) setState(() => _task = task);
    } catch (_) {
      // Le serveur est injoignable : on garde le dernier fil affiché.
    }
  }

  Future<void> _reply(String text, {bool allow = false}) async {
    if (text.trim().isEmpty) return;
    setState(() => _sending = true);
    try {
      final task = await widget.state.api.reply(widget.taskId, text.trim(), allow: allow);
      _field.clear();
      if (mounted) setState(() => _task = task);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _correct(ThreadMessage m) {
    _field.text = 'Correction\u00A0: à la place de «\u00A0${m.text}\u00A0», ';
    _field.selection = TextSelection.collapsed(offset: _field.text.length);
  }

  void _copyResume(PolTask task) {
    final resume = task.session == null ? '--continue' : '--resume ${task.session}';
    Clipboard.setData(ClipboardData(text: 'cd "${task.project}" && claude $resume'));
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Commande copiée\u00A0: colle-la dans un terminal.')));
  }

  @override
  Widget build(BuildContext context) {
    final task = _task;
    if (task == null) return const Center(child: CircularProgressIndicator());
    final waiting = task.state == TaskState.waiting;
    final messages = task.messages.reversed.toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.showHeader) _Header(task: task, onOpen: () => _copyResume(task)),
      Expanded(
        child: ListView.separated(
          reverse: true,
          padding: const EdgeInsets.all(24),
          itemCount: messages.length,
          separatorBuilder: (_, __) => const SizedBox(height: 24),
          itemBuilder: (context, i) {
            final m = messages[i];
            if (m.author != 'agent') return _Request(message: m, onCorrect: () => _correct(m));
            return _Answer(
              message: m,
              agent: task.agentName,
              actions: i == 0 && waiting && !_sending
                  ? _Decision(onApprove: () => _reply(_approve, allow: true), onRefuse: () => _reply(_refuse))
                  : null,
            );
          },
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: TextField(
          controller: _field,
          enabled: !_sending,
          minLines: 1,
          maxLines: 5,
          onSubmitted: _reply,
          decoration: InputDecoration(
            hintText: 'Dire ou écrire à ${task.agentName}, via Pol',
            filled: true,
            fillColor: context.colors.surfaceContainerHigh,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
            contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            suffixIcon: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: IconButton.filled(tooltip: 'Envoyer', onPressed: _sending ? null : () => _reply(_field.text), icon: const Icon(Icons.send)),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.task, required this.onOpen});

  final PolTask task;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.colors.outlineVariant))),
        child: Wrap(spacing: 16, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(task.title, style: context.text.titleLarge),
            Text('${task.agentName} · ${task.project}',
                style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant)),
          ]),
          OutlinedButton.icon(onPressed: onOpen, icon: const Icon(Icons.open_in_new, size: 18), label: Text('Ouvrir dans ${task.agentName}')),
        ]),
      );
}

/// Une demande (de Pol pour toi, ou de toi) : texte brut, dans une bulle à droite.
class _Request extends StatelessWidget {
  const _Request({required this.message, required this.onCorrect});

  final ThreadMessage message;
  final VoidCallback onCorrect;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(message.author == 'user' ? 'Toi' : 'Pol, pour toi',
                style: context.text.labelMedium?.copyWith(color: context.colors.onSurfaceVariant)),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(color: context.colors.surfaceContainerHighest, borderRadius: BorderRadius.circular(16)),
              child: SelectableText(message.text, style: context.text.bodyLarge),
            ),
            if (message.auto)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Text('Répondu par Pol à ta place', style: context.text.labelMedium?.copyWith(color: context.colors.primary)),
                TextButton(onPressed: onCorrect, child: const Text('Corriger')),
              ]),
          ]),
        ),
      );
}

/// Une réponse de l'agent : markdown rendu sur toute la largeur (titres, listes, code, équations).
class _Answer extends StatelessWidget {
  const _Answer({required this.message, required this.agent, this.actions});

  final ThreadMessage message;
  final String agent;
  final Widget? actions;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CircleAvatar(
                radius: 12,
                backgroundColor: context.colors.primaryContainer,
                child: Icon(Icons.code, size: 14, color: context.colors.onPrimaryContainer),
              ),
              const SizedBox(width: 8),
              Text(agent, style: context.text.labelMedium?.copyWith(color: context.colors.onSurfaceVariant)),
            ]),
            const SizedBox(height: 8),
            SelectionArea(
              child: GptMarkdown(
                message.text,
                style: context.text.bodyLarge,
                codeBuilder: (context, name, code, closed) => _CodeBlock(code: code),
              ),
            ),
            if (actions != null) Padding(padding: const EdgeInsets.only(top: 8), child: actions),
          ]),
        ),
      );
}

class _CodeBlock extends StatelessWidget {
  const _CodeBlock({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: context.colors.surfaceContainerHigh, borderRadius: BorderRadius.circular(12)),
        child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Text(code, style: mono(context))),
      );
}

class _Decision extends StatelessWidget {
  const _Decision({required this.onApprove, required this.onRefuse});

  final VoidCallback onApprove;
  final VoidCallback onRefuse;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('Transmis à toi · à valider', style: context.text.labelMedium?.copyWith(color: context.colors.primary)),
        OutlinedButton(onPressed: onRefuse, child: const Text('Refuser')),
        FilledButton(onPressed: onApprove, child: const Text('Autoriser')),
      ]);
}
