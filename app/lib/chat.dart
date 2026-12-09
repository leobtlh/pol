import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'theme.dart';

/// Une réplique à afficher : texte, auteur, et si elle s'écrit encore (sous-titre en direct).
typedef Bubble = ({bool fromPol, String text, bool live});

/// Fil de l'échange. Pendant l'appel ([messages] faux) : lignes de texte « Toi · … », « Pol · … »,
/// et la dernière réponse de Pol en grand. Dans Échanges ([messages] vrai) : toi dans une bulle,
/// en texte brut ; Pol en pleine largeur, mis en forme (Markdown : tableaux, gras, formules…).
/// [thinking] ajoute « Pol réfléchit » en bas du fil.
class ChatList extends StatelessWidget {
  const ChatList({super.key, required this.bubbles, this.thinking = false, this.empty, this.messages = false});

  final List<Bubble> bubbles;
  final bool thinking;
  final Widget? empty;
  final bool messages;

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final b in bubbles)
        if (b.text.trim().isNotEmpty) b
    ];
    if (shown.isEmpty && !thinking) return empty ?? const SizedBox.shrink();
    if (messages) return _Messages(shown: shown, thinking: thinking);
    final base = context.text.bodyLarge?.copyWith(color: context.colors.onSurfaceVariant);
    // Chaque voix a sa couleur du thème : Pol la principale, toi la secondaire.
    TextStyle who(bool fromPol) =>
        TextStyle(fontWeight: FontWeight.w600, color: fromPol ? context.colors.primary : context.colors.secondary);
    final count = shown.length + (thinking ? 1 : 0);
    return ListView.separated(
      reverse: true,
      padding: const EdgeInsets.symmetric(vertical: 16),
      itemCount: count,
      separatorBuilder: (_, __) => const SizedBox(height: 16),
      itemBuilder: (context, i) {
        if (thinking && i == 0) {
          return Row(children: [Text('Pol · ', style: base?.merge(who(true))), const ThinkingDots()]);
        }
        final b = shown[shown.length - 1 - (i - (thinking ? 1 : 0))];
        // La dernière réponse de Pol en grand, comme dans les maquettes.
        if (i == 0 && b.fromPol) {
          return Text(b.text, style: context.text.headlineSmall?.copyWith(color: context.colors.primary));
        }
        return Text.rich(
          TextSpan(children: [
            TextSpan(text: b.fromPol ? 'Pol · ' : 'Toi · ', style: who(b.fromPol)),
            TextSpan(text: b.text)
          ]),
          style: base,
        );
      },
    );
  }
}

/// Le fil façon messagerie d'Échanges.
class _Messages extends StatelessWidget {
  const _Messages({required this.shown, required this.thinking});

  final List<Bubble> shown;
  final bool thinking;

  @override
  Widget build(BuildContext context) {
    final count = shown.length + (thinking ? 1 : 0);
    return SelectionArea(
      child: ListView.separated(
        reverse: true,
        padding: const EdgeInsets.symmetric(vertical: 16),
        itemCount: count,
        separatorBuilder: (_, __) => const SizedBox(height: 24),
        itemBuilder: (context, i) {
          if (thinking && i == 0) {
            return const Align(alignment: Alignment.centerLeft, child: ThinkingDots());
          }
          final b = shown[shown.length - 1 - (i - (thinking ? 1 : 0))];
          return b.fromPol ? PolAnswer(b.text) : _YourMessage(b.text);
        },
      ),
    );
  }
}

/// Ton message : une bulle à droite, en texte brut.
class _YourMessage extends StatelessWidget {
  const _YourMessage(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 64),
        child: Align(
          alignment: Alignment.centerRight,
          child: Semantics(
            label: 'Toi',
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: context.colors.primaryContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Text(text, style: context.text.bodyLarge?.copyWith(color: context.colors.onPrimaryContainer)),
              ),
            ),
          ),
        ),
      );
}

/// La réponse de Pol, en pleine largeur et mise en forme (Markdown et formules LaTeX).
class PolAnswer extends StatelessWidget {
  const PolAnswer(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Pol',
        child: GptMarkdown(
          text,
          style: context.text.bodyLarge?.copyWith(color: context.colors.onSurface, height: 1.5),
          useDollarSignsForLatex: true,
          styleSheet: GptMarkdownStyleSheet(
            table: TableStyle(
              borderColor: context.colors.outlineVariant,
              borderRadius: const Radius.circular(12),
              cellPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              headerBackground: context.colors.surfaceContainerHigh,
              headerTextStyle: context.text.labelLarge?.copyWith(color: context.colors.onSurface),
            ),
          ),
          onLinkTap: (url, _) {
            final uri = Uri.tryParse(url);
            if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
              launchUrl(uri, mode: LaunchMode.externalApplication);
            }
          },
        ),
      );
}

/// Trois points qui ondulent : Pol prépare sa réponse.
class ThinkingDots extends StatefulWidget {
  const ThinkingDots({super.key});

  @override
  State<ThinkingDots> createState() => _ThinkingDotsState();
}

class _ThinkingDotsState extends State<ThinkingDots> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Pol réfléchit',
        child: SizedBox(
          height: 24,
          width: 40,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              for (var i = 0; i < 3; i++)
                Opacity(
                  opacity: 0.35 + 0.65 * _pulse((_controller.value - i * 0.18) % 1),
                  child: Icon(Icons.circle, size: 8, color: context.colors.onSurfaceVariant),
                ),
            ]),
          ),
        ),
      );

  static double _pulse(double t) => t < 0.5 ? Curves.easeInOut.transform(t * 2) : Curves.easeInOut.transform(2 - t * 2);
}

/// « à l'instant », « 11:02 », « hier 18:40 », « lun. 9 déc. ».
String whenLabel(DateTime at, {DateTime? now}) {
  final today = DateUtils.dateOnly(now ?? DateTime.now());
  final day = DateUtils.dateOnly(at);
  final hour = '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
  final ago = (now ?? DateTime.now()).difference(at);
  if (ago.inMinutes < 1) return 'à l’instant';
  if (day == today) return hour;
  if (today.difference(day).inDays == 1) return 'hier $hour';
  const days = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
  const months = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
  return '${days[at.weekday - 1]} ${at.day} ${months[at.month - 1]}';
}
