import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'state.dart';
import 'theme.dart';

/// Relie un service : le serveur demande le lien à Hermes, on l'ouvre dans le navigateur.
Future<void> connectService(BuildContext context, PolState state, Connection service) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final url = await state.api.connect(service.id);
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    messenger.showSnackBar(SnackBar(content: Text('Valide la connexion à ${service.name} dans la page ouverte.')));
    state.needed = null;
    await state.loadConnections();
  } on PolApiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  } catch (_) {
    messenger.showSnackBar(const SnackBar(content: Text('Je n’arrive pas à joindre le serveur.')));
  }
}

/// Bouton « Connecter » : montre qu'il travaille pendant qu'Hermes prépare le lien (quelques secondes).
class ConnectButton extends StatefulWidget {
  const ConnectButton({super.key, required this.state, required this.service, this.tonal = false});

  final PolState state;
  final Connection service;
  final bool tonal;

  @override
  State<ConnectButton> createState() => _ConnectButtonState();
}

class _ConnectButtonState extends State<ConnectButton> {
  bool _busy = false;

  Future<void> _connect() async {
    setState(() => _busy = true);
    await connectService(context, widget.state, widget.service);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final label = _busy
        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
        : const Text('Connecter');
    final onPressed = _busy ? null : _connect;
    return widget.tonal
        ? FilledButton.tonal(onPressed: onPressed, child: label)
        : TextButton(onPressed: onPressed, child: label);
  }
}

/// Carte affichée quand Pol a dit « je ne suis pas encore connecté à… ».
class ConnectionPrompt extends StatelessWidget {
  const ConnectionPrompt({super.key, required this.state, required this.service});

  final PolState state;
  final Connection service;

  @override
  Widget build(BuildContext context) => Card.outlined(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(Icons.link, color: context.colors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  service.available
                      ? 'Pol n’est pas encore connecté à ${service.name}.'
                      : '${service.name} arrive bientôt dans Pol.',
                  style: context.text.bodyMedium,
                ),
              ),
            ]),
            OverflowBar(alignment: MainAxisAlignment.end, spacing: 8, children: [
              TextButton(onPressed: state.dismissNeeded, child: const Text('Plus tard')),
              if (service.available) ConnectButton(state: state, service: service, tonal: true),
            ]),
          ]),
        ),
      );
}
