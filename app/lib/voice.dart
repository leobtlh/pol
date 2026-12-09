import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

import 'api.dart';

/// Où en est Pol pendant l'appel (attribut `lk.agent.state` de l'agent LiveKit).
enum CallPhase { connecting, listening, thinking, speaking, failed }

/// Une ligne du sous-titre : un segment de transcription, mis à jour au fil de l'eau.
class CallLine {
  CallLine(this.id, {required this.fromPol, this.text = '', this.done = false});

  final String id;
  final bool fromPol;
  String text;
  bool done;
}

/// L'appel vocal : le micro part vers LiveKit, où l'agent Pol écoute (AssemblyAI),
/// fait répondre Hermes et parle (AssemblyAI). L'app reçoit sa voix et les sous-titres.
class Voice extends ChangeNotifier {
  Voice(this.api);

  final PolApi api;
  Room? _room;
  EventsListener<RoomEvent>? _events;
  CallPhase phase = CallPhase.connecting;
  String? error;
  String? callId;
  bool muted = false;
  final lines = <CallLine>[];
  /// Volume de la voix en cours (0 à 1) : la tienne quand Pol écoute, la sienne quand il parle.
  final level = ValueNotifier<double>(0);
  Timer? _meter;
  bool _closed = false;

  bool get connected => _room != null && phase != CallPhase.failed;

  Future<void> start() async {
    try {
      final access = await api.startCall();
      callId = access.room;
      final room = Room();
      _room = room;
      room.registerTextStreamHandler('lk.transcription', _onTranscript);
      _events = room.createListener()..on<ParticipantAttributesChanged>(_onAttributes);
      await room.connect(access.url, access.token);
      await room.localParticipant?.setMicrophoneEnabled(true);
      if (_closed) {
        await stop();
        return;
      }
      _setPhase(CallPhase.listening);
      _meter = Timer.periodic(const Duration(milliseconds: 80), (_) => _measure());
    } on PolApiException catch (e) {
      _fail(e.message);
    } catch (e) {
      _fail(_explain(e));
    }
  }

  static String _explain(Object e) {
    final text = '$e';
    if (text.contains('NotAllowed') || text.contains('Permission')) {
      return 'Le micro est refusé\u00A0: autorise-le pour cette page, ou écris à Pol.';
    }
    if (text.contains('NotFound')) return 'Aucun micro trouvé\u00A0: écris à Pol.';
    if (e is TimeoutException) {
      return 'Le son ne passe pas jusqu’à Pol depuis ce navigateur. Tu peux lui écrire en attendant.';
    }
    return 'L’appel n’a pas pu démarrer ($text). Tu peux écrire à Pol.';
  }

  void _measure() {
    final room = _room;
    if (room == null) return;
    final Participant? speaker = phase == CallPhase.speaking
        ? room.remoteParticipants.values.firstOrNull
        : (muted ? null : room.localParticipant);
    // Lissé : l'anneau suit la voix sans trembler.
    level.value = level.value * 0.6 + (speaker?.audioLevel ?? 0).clamp(0.0, 1.0) * 0.4;
  }

  void _fail(String message) {
    error = message;
    _setPhase(CallPhase.failed);
  }

  void _setPhase(CallPhase next) {
    phase = next;
    if (!_closed) notifyListeners();
  }

  void _onAttributes(ParticipantAttributesChanged event) {
    final next = phaseFromAgentState(event.attributes['lk.agent.state']);
    if (next != null) _setPhase(next);
  }

  Future<void> _onTranscript(TextStreamReader reader, String participant) async {
    final info = reader.info;
    final id = info?.attributes['lk.segment_id'] ?? info?.id ?? '${lines.length}';
    final line = lines.firstWhere((l) => l.id == id, orElse: () {
      final created = CallLine(id, fromPol: !_isMine(info?.attributes['lk.transcribed_track_id'], participant));
      lines.add(created);
      return created;
    });
    final buffer = StringBuffer();
    await for (final chunk in reader) {
      buffer.write(utf8.decode(chunk.content));
      line.text = buffer.toString();
      if (!_closed) notifyListeners();
    }
    line.done = info?.attributes['lk.transcription_final'] != 'false';
    if (!_closed) notifyListeners();
  }

  /// Les sous-titres de l'utilisateur sont publiés par l'agent : on les reconnaît
  /// à la piste transcrite, qui est notre micro.
  bool _isMine(String? trackId, String sender) {
    final local = _room?.localParticipant;
    if (trackId != null && local != null) return local.trackPublications.containsKey(trackId);
    return sender == local?.identity;
  }

  /// Phrase tapée pendant l'appel : même conversation que la voix.
  Future<void> type(String text) async {
    final line = CallLine('t${lines.length}', fromPol: false, text: text, done: true);
    lines.add(line);
    _setPhase(CallPhase.thinking);
    String answer;
    try {
      answer = await api.talk(text, call: callId ?? 'clavier');
    } on PolApiException catch (e) {
      answer = e.message;
    } catch (_) {
      answer = 'Je n’arrive pas à joindre le serveur.';
    }
    lines.add(CallLine('r${lines.length}', fromPol: true, text: answer, done: true));
    _setPhase(connected ? CallPhase.listening : CallPhase.failed);
  }

  Future<void> setMuted(bool value) async {
    muted = value;
    await _room?.localParticipant?.setMicrophoneEnabled(!value);
    if (!_closed) notifyListeners();
  }

  Future<void> stop() async {
    _closed = true;
    _meter?.cancel();
    await _events?.dispose();
    await _room?.disconnect();
    await _room?.dispose();
    _room = null;
  }
}

@visibleForTesting
CallPhase? phaseFromAgentState(String? state) => switch (state) {
      'listening' => CallPhase.listening,
      'thinking' => CallPhase.thinking,
      'speaking' => CallPhase.speaking,
      'initializing' => CallPhase.connecting,
      _ => null,
    };
