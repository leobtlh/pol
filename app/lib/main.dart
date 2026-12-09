import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'screens/call.dart';
import 'screens/conversations.dart';
import 'screens/home.dart';
import 'screens/settings.dart';
import 'screens/tasks.dart';
import 'state.dart';
import 'theme.dart';
import 'widgets.dart';

/// Adresse du serveur Pol ; à surcharger avec --dart-define=POL_SERVER=http://…
/// Sur le web, l'app est servie par le serveur de Pol lui-même : même adresse
/// que la page, qu'on l'ouvre en local ou depuis un téléphone via Tailscale.
const _forcedServer = String.fromEnvironment('POL_SERVER');
String get defaultServer =>
    _forcedServer.isNotEmpty ? _forcedServer : (kIsWeb ? Uri.base.origin : 'http://localhost:8000');

void main() {
  final state = PolState(PolApi(defaultServer))..start();
  runApp(PolApp(state: state));
}

class PolApp extends StatelessWidget {
  const PolApp({super.key, required this.state, this.brandFonts = true});

  final PolState state;
  final bool brandFonts;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: state,
        builder: (context, _) => MaterialApp(
          title: 'Pol',
          debugShowCheckedModeBanner: false,
          themeMode: state.themeMode,
          theme: polTheme(Brightness.light, brandFonts: brandFonts),
          darkTheme: polTheme(Brightness.dark, brandFonts: brandFonts),
          home: Shell(state: state),
        ),
      );
}

/// Coque de l'app : barre de navigation en bas sur mobile, barre latérale sur grand écran.
class Shell extends StatefulWidget {
  const Shell({super.key, required this.state});

  final PolState state;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  // Onglet de départ, ex. https://…/?onglet=taches (lien direct sur le web).
  int _index = const {'conversations': 1, 'taches': 2, 'reglages': 3}[Uri.base.queryParameters['onglet']] ?? 0;

  static const _destinations = [
    (Icons.home_outlined, Icons.home, 'Accueil'),
    (Icons.forum_outlined, Icons.forum, 'Échanges'),
    (Icons.checklist_outlined, Icons.checklist, 'Tâches'),
    (Icons.settings_outlined, Icons.settings, 'Réglages'),
  ];

  void _call() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CallScreen(state: widget.state)));

  void _go(int index) => setState(() => _index = index);

  Widget _page() => switch (_index) {
        0 => HomeScreen(state: widget.state, onCall: _call, onTasks: () => _go(2)),
        1 => ConversationsScreen(state: widget.state, onCall: _call),
        2 => TasksScreen(state: widget.state, onCall: _call),
        _ => SettingsScreen(state: widget.state),
      };

  @override
  Widget build(BuildContext context) {
    final page = ListenableBuilder(listenable: widget.state, builder: (context, _) => _page());
    if (!isWide(context)) {
      return Scaffold(
        body: SafeArea(child: page),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _go,
          destinations: [
            for (final (icon, selected, label) in _destinations)
              NavigationDestination(icon: Icon(icon), selectedIcon: Icon(selected), label: label),
          ],
        ),
      );
    }
    return Scaffold(
      body: Row(children: [
        NavigationRail(
          selectedIndex: _index,
          onDestinationSelected: _go,
          labelType: NavigationRailLabelType.all,
          backgroundColor: context.colors.surfaceContainer,
          groupAlignment: -1,
          leading: Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 28),
            child: FloatingActionButton(
              elevation: 0,
              tooltip: 'Parler à Pol',
              onPressed: _call,
              child: const AudioLinesIcon(),
            ),
          ),
          destinations: [
            for (final (icon, selected, label) in _destinations)
              NavigationRailDestination(icon: Icon(icon), selectedIcon: Icon(selected), label: Text(label)),
          ],
        ),
        Expanded(child: page),
      ]),
    );
  }
}
