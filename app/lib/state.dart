import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

/// Les cinq pelages de l'avatar, dans l'ordre des Réglages.
const looks = {
  'avatar-1-meches-longues': 'Mèches longues',
  'avatar-2-meches-coeur': 'Mèches',
  'avatar-3-bouclettes': 'Bouclettes',
  'avatar-4-duvet-a': 'Duvet',
  'avatar-5-duvet-b': 'Duvet clair',
};

/// État partagé de l'app : connexion au serveur, tâches, réglages.
class PolState extends ChangeNotifier {
  PolState(this.api);

  final PolApi api;
  String look = 'avatar-4-duvet-a';
  String autonomy = 'evident';
  String voice = 'aurore';
  ThemeMode themeMode = ThemeMode.system;
  String? machine;
  /// Service que Pol vient de réclamer (« je ne suis pas connecté à tes mails »).
  Connection? needed;
  List<Connection> connections = const [];
  List<PolTask> tasks = const [];
  Object? error;
  /// Vrai dès la première réponse (ou le premier échec) du serveur : avant, on charge.
  bool loaded = false;
  bool loadingConnections = false;
  Timer? _poll;

  bool get online => machine != null && error == null;
  String get head => 'assets/avatar/$look-tete.png';
  String get body => 'assets/avatar/$look-corps.png';
  List<PolTask> get waiting => tasks.where((t) => t.state == TaskState.waiting).toList();

  Future<void> start() async {
    await _restore();
    await refresh();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => refresh());
  }

  Future<void> refresh() async {
    try {
      final server = await api.state();
      machine = server.machine;
      needed = server.needed;
      final settings = await api.settings();
      autonomy = settings.autonomy;
      voice = settings.voice;
      tasks = await api.tasks();
      error = null;
    } catch (e) {
      error = e;
    }
    loaded = true;
    notifyListeners();
  }

  void setLook(String id) {
    look = id;
    notifyListeners();
    _save('look', id);
  }

  void setThemeMode(ThemeMode mode) {
    themeMode = mode;
    notifyListeners();
    _save('theme', mode.name);
  }

  /// Appelée à l'ouverture des Réglages, pendant leur construction : pas de notification
  /// avant la réponse, l'écran lit `loadingConnections` en se dessinant.
  Future<void> loadConnections() async {
    loadingConnections = true;
    try {
      connections = await api.connections();
    } catch (e) {
      error = e;
    }
    loadingConnections = false;
    notifyListeners();
  }

  Future<void> dismissNeeded() async {
    needed = null;
    notifyListeners();
    await api.dismissConnection();
  }

  // Préférences de l'appareil : thème et pelage de l'avatar.
  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      look = looks.containsKey(prefs.getString('look')) ? prefs.getString('look')! : look;
      themeMode = ThemeMode.values.asNameMap()[prefs.getString('theme')] ?? themeMode;
      if (prefs.getString('server') case final server? when server.isNotEmpty) api.base = server;
    } catch (_) {
      // Pas de stockage local : valeurs par défaut.
    }
  }

  Future<void> _save(String key, String value) async {
    try {
      await (await SharedPreferences.getInstance()).setString(key, value);
    } catch (_) {}
  }

  Future<void> setAutonomy(String level) async {
    autonomy = level;
    notifyListeners();
    await api.setAutonomy(level);
  }

  Future<void> setVoice(String choice) async {
    voice = choice;
    notifyListeners();
    await api.setVoice(choice);
  }

  Future<void> setServer(String url) async {
    api.base = url;
    await _save('server', url);
    machine = null;
    needed = null;
    await refresh();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }
}
