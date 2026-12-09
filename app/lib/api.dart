import 'dart:convert';

import 'package:http/http.dart' as http;

/// États d'une tâche, tels que renvoyés par le serveur.
class TaskState {
  static const running = 'en_cours';
  static const waiting = 'a_valider';
  static const done = 'termine';
  static const failed = 'echec';
}

class ThreadMessage {
  ThreadMessage.fromJson(Map<String, dynamic> j)
      : id = j['id'] as int,
        author = j['auteur'] as String,
        text = j['texte'] as String,
        auto = j['auto'] as bool;

  final int id;
  final String author; // pol | agent | user
  final String text;
  final bool auto;
}

class PolTask {
  PolTask.fromJson(Map<String, dynamic> j)
      : id = j['id'] as int,
        title = j['titre'] as String,
        agent = j['agent'] as String,
        agentName = j['agent_nom'] as String,
        project = j['projet'] as String,
        state = j['etat'] as String,
        session = j['session'] as String?,
        updated = DateTime.fromMillisecondsSinceEpoch(((j['maj'] as num) * 1000).round()),
        autoAnswers = (j['reponses_auto'] as int?) ?? 0,
        messages = [
          for (final m in (j['messages'] as List?) ?? const []) ThreadMessage.fromJson(m as Map<String, dynamic>)
        ];

  final int id;
  final String title;
  final String agent;
  final String agentName;
  final String project;
  final String state;
  final String? session;
  final DateTime updated;
  final int autoAnswers;
  final List<ThreadMessage> messages;

  bool get isOpen => state == TaskState.running || state == TaskState.waiting;
}

class PolApi {
  PolApi(this.base, {http.Client? client}) : _http = client ?? http.Client();

  String base;
  final http.Client _http;

  Uri _uri(String path) => Uri.parse('$base$path');

  Future<dynamic> _send(Future<http.Response> request) async {
    final response = await request;
    if (response.statusCode >= 400) {
      throw PolApiException(response.statusCode, utf8.decode(response.bodyBytes));
    }
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  Future<dynamic> _get(String path) => _send(_http.get(_uri(path)));

  Future<dynamic> _write(String method, String path, Map<String, dynamic> body) {
    final request = http.Request(method, _uri(path))
      ..headers['content-type'] = 'application/json'
      ..body = jsonEncode(body);
    return _send(_http.send(request).then(http.Response.fromStream));
  }

  Future<ServerState> state() async {
    final json = await _get('/etat') as Map<String, dynamic>;
    final asked = json['connexion_demandee'] as Map<String, dynamic>?;
    return (machine: json['machine'] as String, needed: asked == null ? null : Connection.fromJson(asked));
  }

  Future<List<Connection>> connections() async =>
      [for (final c in await _get('/connexions') as List) Connection.fromJson(c as Map<String, dynamic>)];

  /// Lance le raccordement d'un service ; rend le lien à ouvrir dans le navigateur.
  Future<String> connect(String id) async =>
      (await _write('POST', '/connexions/$id/connecter', const {}))['url'] as String;

  Future<void> dismissConnection() => _send(_http.delete(_uri('/connexions/demande')).then((r) =>
      r.statusCode == 204 ? http.Response('null', 200) : r));

  /// [call] identifie l'appel : chaque appel est une conversation à part,
  /// la mémoire de Pol fait le lien d'un appel à l'autre.
  Future<String> talk(String text, {required String call}) async =>
      (await _write('POST', '/parler', {'texte': text, 'appel': call}))['reponse'] as String;

  /// Ouvre un appel vocal : adresse LiveKit, jeton et nom de la salle.
  Future<CallAccess> startCall() async {
    final json = await _write('POST', '/appel', const {}) as Map<String, dynamic>;
    return (url: json['url'] as String, token: json['jeton'] as String, room: json['salle'] as String);
  }

  Future<List<PolTask>> tasks() async =>
      [for (final t in await _get('/taches') as List) PolTask.fromJson(t as Map<String, dynamic>)];

  Future<PolTask> task(int id) async => PolTask.fromJson(await _get('/taches/$id') as Map<String, dynamic>);

  Future<PolTask> reply(int id, String text, {bool allow = false}) async => PolTask.fromJson(
      await _write('POST', '/taches/$id/repondre', {'texte': text, 'autoriser': allow}) as Map<String, dynamic>);

  Future<List<ConversationSummary>> conversations() async => [
        for (final c in await _get('/conversations') as List) ConversationSummary.fromJson(c as Map<String, dynamic>)
      ];

  Future<List<ChatLine>> conversation(String id) async => [
        for (final l in await _get('/conversations/${Uri.encodeComponent(id)}') as List)
          ChatLine.fromJson(l as Map<String, dynamic>)
      ];

  /// Les réglages gardés par le serveur, en une requête.
  Future<({String autonomy, String voice})> settings() async {
    final json = await _get('/reglages');
    return (autonomy: json['autonomie'] as String, voice: json['voix'] as String? ?? 'aurore');
  }

  Future<void> setAutonomy(String level) => _write('PUT', '/reglages', {'autonomie': level});

  /// La voix de Pol au téléphone : `aurore`, `oceane` ou `donatien`.
  Future<void> setVoice(String voice) => _write('PUT', '/reglages', {'voix': voice});
}

DateTime _seconds(Object? value) => DateTime.fromMillisecondsSinceEpoch(((value as num) * 1000).round());

/// Une conversation passée avec Pol, telle que listée dans l'historique.
class ConversationSummary {
  ConversationSummary({required this.id, required this.started, required this.updated, required this.preview, required this.count});

  factory ConversationSummary.fromJson(Map<String, dynamic> json) => ConversationSummary(
        id: json['id'] as String,
        started: _seconds(json['debut']),
        updated: _seconds(json['fin']),
        preview: json['apercu'] as String,
        count: json['repliques'] as int,
      );

  final String id;
  final DateTime started;
  final DateTime updated;
  final String preview;
  final int count;

  /// Les appels vocaux ont une salle LiveKit `appel-…` ; le reste a été écrit.
  bool get spoken => id.startsWith('appel-');
}

/// Une réplique d'une conversation.
class ChatLine {
  ChatLine({required this.fromPol, required this.text, DateTime? at}) : at = at ?? DateTime.now();

  factory ChatLine.fromJson(Map<String, dynamic> json) =>
      ChatLine(fromPol: json['pol'] as bool, text: json['texte'] as String, at: _seconds(json['date']));

  final bool fromPol;
  final String text;
  final DateTime at;
}

typedef ServerState = ({String machine, Connection? needed});

/// Un service que Pol peut atteindre (Gmail, Agenda…) une fois relié.
class Connection {
  const Connection({required this.id, required this.name, this.connected = false, this.available = true});

  factory Connection.fromJson(Map<String, dynamic> json) => Connection(
        id: json['id'] as String,
        name: json['nom'] as String,
        connected: json['connecte'] as bool? ?? false,
        available: json['disponible'] as bool? ?? true,
      );

  final String id;
  final String name;
  final bool connected;
  final bool available;
}

typedef CallAccess = ({String url, String token, String room});

class PolApiException implements Exception {
  PolApiException(this.status, this.body);

  final int status;
  final String body;

  /// Le message lisible renvoyé par le serveur (champ `detail`), sinon le corps brut.
  String get message {
    try {
      return (jsonDecode(body) as Map<String, dynamic>)['detail'] as String;
    } catch (_) {
      return body;
    }
  }

  @override
  String toString() => 'Erreur $status\u00A0: $message';
}
