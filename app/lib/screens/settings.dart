import 'package:material_ui/material_ui.dart';

import '../connect.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

const _autonomyHelp = {
  'jamais': 'Pol te transmet chaque question, même la plus simple.',
  'evident': 'Pol répond quand il connaît ta réponse, sinon il te demande.',
  'toujours': 'Pol décide seul, sauf ce qui demande ta validation.',
};

const _voiceHelp = {
  'aurore': 'Jeune femme, voix vive et expressive.',
  'oceane': 'Jeune femme, voix française de France.',
  'donatien': 'Homme, voix énergique et posée.',
};

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.state});

  final PolState state;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  PolState get state => widget.state;

  @override
  void initState() {
    super.initState();
    state.loadConnections();
  }

  @override
  Widget build(BuildContext context) {
    final appearance = _Card(title: 'Apparence', children: [
      _ThemeChoice(state: state),
      const SizedBox(height: 16),
      _Looks(state: state),
    ]);
    final connections = _Card(title: 'Connexions', children: [
      _Connection(
          name: 'Claude Code',
          detail: 'Agent de code · sur ${state.machine ?? 'mon ordinateur'}',
          connected: state.online),
      for (final service in state.connections)
        _Connection(
          name: service.name,
          detail: service.available
              ? (_uses[service.id] ?? service.name)
              : 'Bientôt',
          connected: service.connected,
          action: service.available
              ? ConnectButton(state: state, service: service)
              : null,
        ),
      if (state.loadingConnections && state.connections.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: LinearProgressIndicator(),
        ),
    ]);
    final pol = _Card(title: 'Pol', children: [
      const ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Modèle d’IA'),
          subtitle: Text('Choisi dans Hermes, sur ton serveur')),
      _VoiceChoice(state: state),
      _Autonomy(state: state),
      const SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: true,
        onChanged: null,
        title: Text('Valider avant d’agir'),
        subtitle: Text(
            'Paiements, mails, réservations, push de code · toujours actif en v1'),
      ),
    ]);
    final host = _Card(title: 'Hébergement', children: [_Server(state: state)]);
    if (!isWide(context)) {
      return ListView(children: [
        SizedBox(
            height: 64,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Réglages', style: context.text.titleLarge)),
            )),
        for (final card in [appearance, connections, pol, host])
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: card),
      ]);
    }
    return ListView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        children: [
          SizedBox(
              height: 64,
              child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Réglages', style: context.text.headlineSmall))),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  appearance,
                  const SizedBox(height: 24),
                  connections
                ])),
            const SizedBox(width: 24),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [pol, const SizedBox(height: 24), host])),
          ]),
        ]);
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card.filled(
        margin: EdgeInsets.zero,
        color: context.colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SectionTitle(title,
                padding: const EdgeInsets.symmetric(vertical: 8)),
            ...children,
          ]),
        ),
      );
}

class _Looks extends StatelessWidget {
  const _Looks({required this.state});

  final PolState state;

  @override
  // Grille de cases égales : autant par rangée que la largeur le permet, sans rien couper.
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final perRow = (box.maxWidth / 104).floor().clamp(1, looks.length);
        final cell = box.maxWidth / perRow;
        return Wrap(runSpacing: 12, children: [
          for (final MapEntry(key: id, value: name) in looks.entries)
            SizedBox(
                width: cell,
                child: Semantics(
                  button: true,
                  selected: state.look == id,
                  label: name,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => state.setLook(id),
                    child: Column(children: [
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: state.look == id
                                  ? context.colors.primary
                                  : Colors.transparent,
                              width: 2),
                        ),
                        child: CircleAvatar(
                          radius: 28,
                          backgroundColor: context.colors.surfaceContainerHigh,
                          backgroundImage:
                              AssetImage('assets/avatar/$id-tete.png'),
                        ),
                      ),
                      const SizedBox(height: 4),
                      ExcludeSemantics(
                        child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(name,
                                maxLines: 1, style: context.text.labelMedium)),
                      ),
                    ]),
                  ),
                )),
        ]);
      });
}

/// Ce que Pol fait avec chaque service une fois relié.
const _uses = {
  'gmail': 'Tes mails',
  'googlecalendar': 'Ton agenda',
  'googledrive': 'Tes documents en ligne',
};

class _ThemeChoice extends StatelessWidget {
  const _ThemeChoice({required this.state});

  final PolState state;

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Thème', style: context.text.bodyLarge),
        const SizedBox(height: 8),
        SizedBox(
            width: double.infinity,
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('Auto')),
                ButtonSegment(value: ThemeMode.light, label: Text('Clair')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Sombre')),
              ],
              selected: {state.themeMode},
              showSelectedIcon: false,
              onSelectionChanged: (s) => state.setThemeMode(s.first),
            )),
      ]);
}

class _Connection extends StatelessWidget {
  const _Connection(
      {required this.name,
      required this.detail,
      this.connected = false,
      this.action});

  final String name;
  final String detail;
  final bool connected;
  final Widget? action;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(name),
        subtitle: Text(detail),
        trailing: connected
            ? Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.check, size: 18, color: context.pol.success),
                const SizedBox(width: 4),
                Text('Connecté',
                    style: context.text.labelMedium
                        ?.copyWith(color: context.pol.success)),
              ])
            : action,
      );
}

/// La voix de Pol au téléphone, prise au début de l'appel suivant.
class _VoiceChoice extends StatelessWidget {
  const _VoiceChoice({required this.state});

  final PolState state;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Voix au téléphone', style: context.text.bodyLarge),
          Text('Prise en compte dès le prochain appel',
              style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant)),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'aurore', label: Text('Aurore')),
                ButtonSegment(value: 'oceane', label: Text('Océane')),
                ButtonSegment(value: 'donatien', label: Text('Donatien')),
              ],
              selected: {state.voice},
              showSelectedIcon: false,
              onSelectionChanged: state.online ? (s) => state.setVoice(s.first) : null,
            ),
          ),
          const SizedBox(height: 8),
          Text(_voiceHelp[state.voice] ?? '',
              style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
        ]),
      );
}

class _Autonomy extends StatelessWidget {
  const _Autonomy({required this.state});

  final PolState state;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Répondre aux agents à ma place', style: context.text.bodyLarge),
          Text('Quand Claude, Codex ou un autre agent pose une question',
              style: context.text.bodyMedium
                  ?.copyWith(color: context.colors.onSurfaceVariant)),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'jamais', label: Text('Jamais')),
                ButtonSegment(value: 'evident', label: Text('Si évident')),
                ButtonSegment(value: 'toujours', label: Text('Toujours')),
              ],
              selected: {state.autonomy},
              showSelectedIcon: false,
              onSelectionChanged:
                  state.online ? (s) => state.setAutonomy(s.first) : null,
            ),
          ),
          const SizedBox(height: 8),
          Text(_autonomyHelp[state.autonomy] ?? '',
              style: context.text.bodySmall
                  ?.copyWith(color: context.colors.onSurfaceVariant)),
        ]),
      );
}

class _Server extends StatelessWidget {
  const _Server({required this.state});

  final PolState state;

  Future<void> _edit(BuildContext context) async {
    final field = TextEditingController(text: state.api.base);
    final url = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Adresse du serveur Pol'),
        content: TextField(
            controller: field,
            autofocus: true,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(hintText: 'http://mon-mac:8000')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, field.text.trim()),
              child: const Text('Enregistrer')),
        ],
      ),
    );
    if (url != null && url.isNotEmpty) await state.setServer(url);
  }

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                  value: 'cloud', label: Text('Notre cloud'), enabled: false),
              ButtonSegment(value: 'local', label: Text('Mon appareil')),
            ],
            selected: const {'local'},
            showSelectedIcon: false,
            onSelectionChanged: (_) {},
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(state.online
              ? 'Données chez moi · gratuit'
              : 'Serveur injoignable'),
          subtitle: Text(state.api.base),
          trailing: TextButton(
              onPressed: () => _edit(context), child: const Text('Modifier')),
        ),
      ]);
}
