import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pol/api.dart';
import 'package:pol/voice.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pol/chat.dart';
import 'package:pol/main.dart';
import 'package:pol/widgets.dart';
import 'package:pol/screens/thread.dart';
import 'package:pol/state.dart';
import 'package:pol/theme.dart';

const _agentAnswer = '''### Point d'étape

- Session créée dans `api/checkout.ts`
- Tests : **12 sur 18**

Je peux pousser sur la branche `main` ?''';

Map<String, dynamic> _task({String state = 'a_valider', List<Map<String, dynamic>> messages = const []}) => {
      'id': 1,
      'titre': 'Page de paiement du projet X',
      'agent': 'claude',
      'agent_nom': 'Claude Code',
      'projet': '/home/moi/projet-x',
      'etat': state,
      'session': 's-1',
      'creee': 1700000000.0,
      'maj': 1700000000.0,
      'reponses_auto': messages.where((m) => m['auto'] == true).length,
      'messages': messages,
    };

final _thread = [
  {'id': 1, 'auteur': 'pol', 'texte': 'Code la page de paiement.', 'auto': false, 'date': 0},
  {'id': 2, 'auteur': 'agent', 'texte': 'Quelle devise ?', 'auto': false, 'date': 0},
  {'id': 3, 'auteur': 'pol', 'texte': 'CHF.', 'auto': true, 'date': 0},
  {'id': 4, 'auteur': 'agent', 'texte': _agentAnswer, 'auto': false, 'date': 0},
];

/// Faux serveur Pol : répond comme l'API et garde les requêtes reçues.
class FakeServer {
  final requests = <http.Request>[];
  String autonomy = 'evident';
  String voice = 'aurore';
  Map<String, dynamic>? needed;
  Duration talkDelay = Duration.zero;

  /// Comme le serveur : seuls les réglages envoyés changent.
  Map<String, dynamic> _putSettings(Map<String, dynamic> body) {
    autonomy = body['autonomie'] as String? ?? autonomy;
    voice = body['voix'] as String? ?? voice;
    return {'autonomie': autonomy, 'voix': voice};
  }

  late final client = MockClient((request) async {
    requests.add(request);
    if (request.url.path == '/parler') await Future<void>.delayed(talkDelay);
    if (request.url.path == '/appel') {
      return http.Response(jsonEncode({'detail': 'Appel vocal indisponible : LiveKit manque.'}), 503,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }
    final body = switch ((request.method, request.url.path)) {
      ('GET', '/etat') => {'en_ligne': true, 'machine': 'mon-mac', 'connexion_demandee': needed},
      ('GET', '/connexions') => [
          {'id': 'gmail', 'nom': 'Gmail', 'connecte': false, 'disponible': true},
          {'id': 'telegram', 'nom': 'Telegram', 'connecte': false, 'disponible': false},
        ],
      ('DELETE', '/connexions/demande') => needed = null,
      ('GET', '/reglages') => {'autonomie': autonomy, 'voix': voice},
      ('PUT', '/reglages') => _putSettings(jsonDecode(request.body) as Map<String, dynamic>),
      ('GET', '/taches') => [_task()],
      ('GET', '/taches/1') => _task(messages: _thread),
      ('POST', '/taches/1/repondre') => _task(state: 'en_cours', messages: _thread),
      ('POST', '/parler') => {'reponse': 'Je lance Claude dessus.'},
      ('GET', '/conversations') => [
          {'id': 'appel-abc', 'debut': 1700000000.0, 'fin': 1700000060.0, 'apercu': 'Lis mes mails', 'repliques': 2},
        ],
      ('GET', '/conversations/appel-abc') => [
          {'pol': false, 'texte': 'Lis mes mails', 'date': 1700000000.0},
          {'pol': true, 'texte': 'Tu as trois mails non lus.', 'date': 1700000060.0},
        ],
      _ => null,
    };
    if (body == null && request.method == 'DELETE') return http.Response('', 204);
    if (body == null) return http.Response('introuvable', 404);
    return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});
  });
}

Future<(PolState, FakeServer)> _boot(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final server = FakeServer();
  final state = PolState(PolApi('http://pol', client: server.client));
  await state.refresh();
  await tester.pumpWidget(PolApp(state: state, brandFonts: false));
  await tester.pump();
  return (state, server);
}

void main() {
  wobbleTests();
  markdownTests();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('réglages : le thème se change et reste choisi', (tester) async {
    final (state, _) = await _boot(tester, const Size(1280, 900));
    await tester.tap(find.text('Réglages').first);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Sombre'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(state.themeMode, ThemeMode.dark);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode, ThemeMode.dark);
    expect((await SharedPreferences.getInstance()).getString('theme'), 'dark');
    expect(find.text('Gmail'), findsOneWidget);
    expect(find.text('Bientôt'), findsOneWidget);
  });

  testWidgets('accueil : quand Pol réclame un service, le bouton Connecter apparaît', (tester) async {
    final (state, server) = await _boot(tester, const Size(400, 860));
    server.needed = {'id': 'gmail', 'nom': 'Gmail', 'disponible': true};
    await state.refresh();
    await tester.pump();
    expect(find.text('Pol n’est pas encore connecté à Gmail.'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Connecter'), findsOneWidget);
    await tester.tap(find.text('Plus tard'));
    await tester.pump();
    expect(find.text('Pol n’est pas encore connecté à Gmail.'), findsNothing);
    expect(server.requests.any((r) => r.method == 'DELETE' && r.url.path == '/connexions/demande'), isTrue);
  });

  group('API', () {
    test('lit les tâches et leur fil', () async {
      final api = PolApi('http://pol', client: FakeServer().client);
      final task = await api.task(1);
      expect(task.title, 'Page de paiement du projet X');
      expect(task.session, 's-1');
      expect(task.autoAnswers, 1);
      expect(task.messages.last.author, 'agent');
      expect(task.isOpen, isTrue);
    });

    test('signale les erreurs du serveur', () async {
      final api = PolApi('http://pol', client: FakeServer().client);
      expect(() => api.task(42), throwsA(isA<PolApiException>()));
      expect(PolApiException(503, '{"detail": "Lance ant auth login"}').message, 'Lance ant auth login');
      expect(PolApiException(500, 'boom').message, 'boom');
    });

    test('envoie la validation avec la réponse', () async {
      final server = FakeServer();
      await PolApi('http://pol', client: server.client).reply(1, 'Oui', allow: true);
      expect(jsonDecode(server.requests.last.body), {'texte': 'Oui', 'autoriser': true});
    });
  });

  testWidgets('mobile : barre de navigation en bas, question à valider sur l’accueil', (tester) async {
    await _boot(tester, const Size(390, 844));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.text('Parler à Pol'), findsOneWidget);
    expect(find.text('Question de Claude Code'), findsOneWidget);
  });

  testWidgets('PC : barre latérale et relais affiché', (tester) async {
    await _boot(tester, const Size(1440, 900));
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('Relais · mon-mac'), findsOneWidget);
    expect(find.text('Agents au travail'), findsOneWidget);
  });

  testWidgets('fil : réponse de l’agent mise en page, réponse auto signalée, validation', (tester) async {
    final (state, server) = await _boot(tester, const Size(1440, 900));
    await tester.tap(find.text('Tâches'));
    await tester.pumpAndSettle();
    expect(find.byType(ThreadView), findsOneWidget);
    expect(find.text('Code la page de paiement.'), findsOneWidget);
    expect(find.text('Répondu par Pol à ta place'), findsOneWidget);
    expect(find.textContaining('Point d', findRichText: true), findsWidgets);
    expect(find.textContaining('* *', findRichText: true), findsNothing);
    await tester.tap(find.text('Autoriser'));
    await tester.pumpAndSettle();
    final sent = server.requests.lastWhere((r) => r.method == 'POST');
    expect(jsonDecode(sent.body), {'texte': 'Oui, vas-y.', 'autoriser': true});
    state.dispose();
  });

  testWidgets('réglages : le niveau d’autonomie est envoyé au serveur', (tester) async {
    final (state, server) = await _boot(tester, const Size(1440, 900));
    await tester.tap(find.text('Réglages'));
    await tester.pumpAndSettle();
    expect(find.text('Pol répond quand il connaît ta réponse, sinon il te demande.'), findsOneWidget);
    await tester.tap(find.text('Toujours'));
    await tester.pumpAndSettle();
    expect(server.autonomy, 'toujours');
    expect(find.text('Pol décide seul, sauf ce qui demande ta validation.'), findsOneWidget);
    expect(state.autonomy, 'toujours');
  });

  testWidgets('réglages : la voix de Pol se choisit parmi trois', (tester) async {
    final (state, server) = await _boot(tester, const Size(1440, 900));
    await tester.tap(find.text('Réglages'));
    await tester.pumpAndSettle();
    expect(find.text('Jeune femme, voix vive et expressive.'), findsOneWidget);
    await tester.tap(find.text('Océane'));
    await tester.pumpAndSettle();
    expect(server.voice, 'oceane');
    expect(server.autonomy, 'evident'); // l'autre réglage ne bouge pas
    expect(state.voice, 'oceane');
    await tester.tap(find.text('Donatien'));
    await tester.pumpAndSettle();
    expect(find.text('Homme, voix énergique et posée.'), findsOneWidget);
  });

  test('thème : rôles de couleur des maquettes', () {
    expect(polTheme(Brightness.dark, brandFonts: false).colorScheme.primary, const Color(0xFFF4AFB4));
    expect(polTheme(Brightness.light, brandFonts: false).colorScheme.primary, const Color(0xFF1F7A4D));
  });

  test('appel : l’état de l’agent LiveKit donne la phase affichée', () {
    expect(phaseFromAgentState('listening'), CallPhase.listening);
    expect(phaseFromAgentState('thinking'), CallPhase.thinking);
    expect(phaseFromAgentState('speaking'), CallPhase.speaking);
    expect(phaseFromAgentState('initializing'), CallPhase.connecting);
    expect(phaseFromAgentState(null), isNull);
  });

  testWidgets('appel : sans LiveKit, la raison s’affiche et le clavier marche', (tester) async {
    final (_, server) = await _boot(tester, const Size(400, 860));
    await tester.tap(find.text('Parler à Pol'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Appel vocal indisponible : LiveKit manque.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Où en est Claude ?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Je lance Claude dessus.'), findsOneWidget);
    final talk = server.requests.lastWhere((r) => r.url.path == '/parler');
    expect(jsonDecode(talk.body), {'texte': 'Où en est Claude ?', 'appel': 'clavier'});
    await tester.tap(find.byTooltip('Raccrocher'));
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('échanges : l’historique s’ouvre et se poursuit par écrit', (tester) async {
    final (_, server) = await _boot(tester, const Size(400, 860));
    await tester.tap(find.text('Échanges'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Lis mes mails'), findsOneWidget);
    expect(find.textContaining('2 répliques'), findsOneWidget);
    await tester.tap(find.text('Lis mes mails'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Tu as trois mails non lus.'), findsOneWidget);
    server.talkDelay = const Duration(seconds: 2);
    await tester.enterText(find.byType(TextField), 'Lesquels ?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(ThinkingDots), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(ThinkingDots), findsNothing);
    expect(find.text('Je lance Claude dessus.'), findsOneWidget);
    final talk = server.requests.lastWhere((r) => r.url.path == '/parler');
    expect(jsonDecode(talk.body), {'texte': 'Lesquels ?', 'appel': 'appel-abc'});
  });

  test('dates de l’historique en français', () {
    final now = DateTime(2026, 12, 9, 15);
    expect(whenLabel(DateTime(2026, 12, 9, 9, 5), now: now), '09:05');
    expect(whenLabel(DateTime(2026, 12, 8, 18, 40), now: now), 'hier 18:40');
    expect(whenLabel(DateTime(2026, 12, 1, 8), now: now), 'mar. 1 déc.');
  });
}

void wobbleTests() {
  test('une tape fait basculer Pol loin, longtemps, puis il revient debout', () {
    final w = Wobble()..push(1);
    var peak = 0.0, crossings = 0, last = 0.0, t = 0.0;
    while (!w.resting && t < 20) {
      w.step(1 / 60);
      t += 1 / 60;
      peak = w.angle.abs() > peak ? w.angle.abs() : peak;
      if (last != 0 && w.angle.sign != last.sign && w.angle != 0) crossings++;
      last = w.angle;
    }
    expect(peak, greaterThan(0.45)); // ≈ 30° : grosse amplitude
    expect(crossings, greaterThanOrEqualTo(6)); // il se balance longuement
    expect(t, inInclusiveRange(5, 10)); // et finit par s'arrêter
    expect(w.angle, 0);
  });

  test('pousser à gauche le fait partir à gauche', () {
    final w = Wobble()..push(-1);
    w.step(0.1);
    expect(w.angle, lessThan(0));
  });
}

void markdownTests() {
  testWidgets('échanges : ton message en texte brut, la réponse de Pol mise en forme', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ChatList(messages: true, bubbles: const [
          (fromPol: false, text: 'Un **tableau** ?', live: false),
          (fromPol: true, text: 'Voici **le gras**.\n\n| A | B |\n|---|---|\n| 1 | 2 |', live: false),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Un **tableau** ?'), findsOneWidget); // brut, astérisques compris
    expect(find.textContaining('**le gras**', findRichText: true), findsNothing); // mis en forme
    expect(find.textContaining('le gras', findRichText: true), findsWidgets);
    expect(find.byType(Table), findsOneWidget);
  });
}
