import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../chat.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Onglet Conversations : tes appels et échanges passés avec Pol ;
/// sur grand écran, la liste et le fil côte à côte.
class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key, required this.state, required this.onCall});

  final PolState state;
  final VoidCallback onCall;

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  List<ConversationSummary>? _items;
  Object? _error;
  String? _selected;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await widget.state.api.conversations();
      if (mounted) {
        setState(() {
          _items = items;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _open(ConversationSummary c) {
    if (isWide(context)) return setState(() => _selected = c.id);
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(c.spoken ? 'Appel · ${whenLabel(c.started)}' : 'Écrit · ${whenLabel(c.started)}')),
        body: SafeArea(child: ConversationView(state: widget.state, id: c.id, onChanged: _load)),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final selected = _selected ?? items?.firstOrNull?.id;
    final list = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(isWide(context) ? 0 : 16, 0, isWide(context) ? 0 : 16, 8),
        child: SizedBox(
          height: 64,
          child: Row(children: [
            Expanded(
                child: Text('Échanges', style: isWide(context) ? context.text.headlineSmall : context.text.titleLarge)),
            FilledButton.tonalIcon(
                onPressed: widget.onCall, icon: const AudioLinesIcon(size: 18), label: const Text('Appeler')),
          ]),
        ),
      ),
      Expanded(child: _body(items, isWide(context) ? selected : null)),
    ]);
    if (!isWide(context)) return list;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: 400, child: list),
        const SizedBox(width: 24),
        Expanded(
          child: Card.filled(
            margin: EdgeInsets.zero,
            color: context.colors.surfaceContainerLow,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
            child: selected == null
                ? const SizedBox.shrink()
                : ConversationView(key: ValueKey(selected), state: widget.state, id: selected, onChanged: _load),
          ),
        ),
      ]),
    );
  }

  Widget _body(List<ConversationSummary>? items, String? selected) {
    if (items == null && _error == null) return const Center(child: CircularProgressIndicator());
    if (items == null) {
      return _Message(
        text: 'Impossible de charger tes conversations.',
        action: TextButton(onPressed: _load, child: const Text('Réessayer')),
      );
    }
    if (items.isEmpty) {
      return const _Message(
          text: 'Aucune conversation pour l’instant.\nAppelle Pol : tout ce que vous vous dites sera gardé ici.');
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        itemCount: items.length,
        itemBuilder: (context, i) {
          final c = items[i];
          return ListTile(
            selected: c.id == selected,
            selectedTileColor: context.colors.secondaryContainer,
            shape: isWide(context) ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)) : null,
            leading: LeadingIcon(
              c.spoken ? Icons.graphic_eq : Icons.keyboard_outlined,
              background: context.colors.secondaryContainer,
              foreground: context.colors.onSecondaryContainer,
            ),
            title: Text(c.preview, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${whenLabel(c.updated)} · ${c.count} réplique${c.count > 1 ? 's' : ''}'),
            onTap: () => _open(c),
          );
        },
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(text,
                textAlign: TextAlign.center,
                style: context.text.bodyLarge?.copyWith(color: context.colors.onSurfaceVariant)),
            if (action != null) ...[const SizedBox(height: 8), action!],
          ]),
        ),
      );
}

/// Le fil d'une conversation, qu'on peut poursuivre par écrit : Pol garde le contexte.
class ConversationView extends StatefulWidget {
  const ConversationView({super.key, required this.state, required this.id, this.onChanged});

  final PolState state;
  final String id;
  final VoidCallback? onChanged;

  @override
  State<ConversationView> createState() => _ConversationViewState();
}

class _ConversationViewState extends State<ConversationView> {
  final _field = TextEditingController();
  List<ChatLine>? _lines;
  Object? _error;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final lines = await widget.state.api.conversation(widget.id);
      if (mounted) {
        setState(() {
          _lines = lines;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _send(String text) async {
    text = text.trim();
    if (text.isEmpty || _sending) return;
    _field.clear();
    setState(() {
      _sending = true;
      _lines = [...?_lines, ChatLine(fromPol: false, text: text)];
    });
    String answer;
    try {
      answer = await widget.state.api.talk(text, call: widget.id);
    } on PolApiException catch (e) {
      answer = e.message;
    } catch (_) {
      answer = 'Je n’arrive pas à joindre le serveur.';
    }
    if (!mounted) return;
    setState(() {
      _sending = false;
      _lines = [...?_lines, ChatLine(fromPol: true, text: answer)];
    });
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final lines = _lines;
    if (lines == null) {
      return Center(
        child: _error == null
            ? const CircularProgressIndicator()
            : TextButton(onPressed: _load, child: const Text('Impossible de charger le fil · Réessayer')),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(children: [
        Expanded(
          child: ChatList(
            bubbles: [for (final l in lines) (fromPol: l.fromPol, text: l.text, live: false)],
            thinking: _sending,
            messages: true,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: TextField(
            controller: _field,
            enabled: !_sending,
            textInputAction: TextInputAction.send,
            onSubmitted: _send,
            decoration: InputDecoration(
              hintText: 'Continuer par écrit',
              filled: true,
              fillColor: context.colors.surfaceContainerHigh,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
              suffixIcon: IconButton(
                tooltip: 'Envoyer',
                icon: const Icon(Icons.send),
                onPressed: _sending ? null : () => _send(_field.text),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
