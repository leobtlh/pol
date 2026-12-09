import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../chat.dart';
import '../connect.dart';
import '../state.dart';
import '../theme.dart';
import '../voice.dart';
import '../widgets.dart';

/// L'appel avec Pol, en voix (LiveKit) ; le clavier reste possible à tout moment.
class CallScreen extends StatefulWidget {
  const CallScreen({super.key, required this.state, this.voice});

  final PolState state;
  final Voice? voice;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  late final Voice _voice = widget.voice ?? Voice(widget.state.api);
  final _field = TextEditingController();
  final _started = DateTime.now();
  final _elapsed = ValueNotifier(Duration.zero);
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    _voice.addListener(_changed);
    _voice.start();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => _elapsed.value = DateTime.now().difference(_started));
  }

  @override
  void dispose() {
    _clock.cancel();
    _voice.removeListener(_changed);
    _voice.stop();
    _field.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
    widget.state.refresh();
  }

  String get _status => switch (_voice.phase) {
        CallPhase.connecting => 'Connexion…',
        CallPhase.listening => _voice.muted ? 'Micro coupé' : 'À l’écoute…',
        CallPhase.thinking => 'Pol réfléchit…',
        CallPhase.speaking => 'Pol parle…',
        CallPhase.failed => _voice.error ?? 'Écris à Pol',
      };

  @override
  Widget build(BuildContext context) {
    final active = _voice.phase != CallPhase.failed && _voice.phase != CallPhase.connecting;
    final avatar = _AvatarRing(
      asset: widget.state.head,
      active: active,
      speaking: _voice.phase == CallPhase.speaking,
      level: _voice.level,
      size: isWide(context) ? 256 : 176,
    );
    final controls = _Controls(
        muted: _voice.muted,
        canListen: _voice.connected,
        onMute: () => _voice.setMuted(!_voice.muted),
        onHangUp: () => Navigator.pop(context));
    final needed = widget.state.needed;
    final transcript = Column(children: [
      Expanded(
        child: ChatList(
          bubbles: [for (final l in _voice.lines) (fromPol: l.fromPol, text: l.text, live: !l.done && !l.fromPol)],
          thinking: _voice.phase == CallPhase.thinking,
          empty: _voice.phase == CallPhase.listening ? const _Hint() : null,
        ),
      ),
      if (needed != null) Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: ConnectionPrompt(state: widget.state, service: needed),
      ),
    ]);
    final composer = _Composer(controller: _field, enabled: _voice.phase != CallPhase.thinking, onSend: (t) {
      if (t.trim().isEmpty) return;
      _field.clear();
      _voice.type(t.trim());
    });
    final status = Text(_status,
        textAlign: TextAlign.center,
        style: context.text.labelLarge
            ?.copyWith(color: _voice.phase == CallPhase.failed ? context.colors.error : context.colors.primary));
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Column(children: [
          const Text('Pol'),
          ValueListenableBuilder(
            valueListenable: _elapsed,
            builder: (context, d, _) => Text(
              '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}',
              style: context.text.labelMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
        ]),
      ),
      body: SafeArea(
        child: isWide(context)
            ? Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(
                    width: 480,
                    child: Card.filled(
                      margin: EdgeInsets.zero,
                      color: context.colors.surfaceContainerLow,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        avatar, const SizedBox(height: 24), status, const SizedBox(height: 24), controls,
                      ]),
                    ),
                  ),
                  const SizedBox(width: 24),
                  Expanded(child: Column(children: [Expanded(child: transcript), composer])),
                ]),
              )
            : Column(children: [
                avatar,
                const SizedBox(height: 8),
                status,
                Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: transcript)),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: composer),
                Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), child: controls),
              ]),
      ),
    );
  }
}

/// Avant la première phrase : rappeler que c'est à toi de commencer.
class _Hint extends StatelessWidget {
  const _Hint();

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Parle, Pol t’écoute.\nPar exemple\u00A0: «\u00A0Qu’est-ce que j’ai comme mails aujourd’hui\u00A0?\u00A0»',
              textAlign: TextAlign.center,
              style: context.text.bodyLarge?.copyWith(color: context.colors.onSurfaceVariant)),
        ),
      );
}

/// L'avatar dans son anneau : le halo suit la voix (la tienne, puis celle de Pol),
/// et Pol accompagne sa voix d'un léger mouvement de tête.
class _AvatarRing extends StatelessWidget {
  const _AvatarRing({required this.asset, required this.active, required this.speaking, required this.level, required this.size});

  final String asset;
  final bool active;
  final bool speaking;
  final ValueListenable<double> level;
  final double size;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      width: size + 48,
      height: size + 48,
      child: ValueListenableBuilder(
        valueListenable: level,
        builder: (context, v, child) {
          final glow = still ? 0.0 : v.clamp(0.0, 1.0);
          return Stack(alignment: Alignment.center, children: [
            Container(
              width: size + 44 * glow,
              height: size + 44 * glow,
              decoration: BoxDecoration(shape: BoxShape.circle, color: context.colors.primary.withValues(alpha: 0.08 + 0.22 * glow)),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: context.colors.surfaceContainerHigh,
                border: Border.all(color: active ? context.colors.primary : Colors.transparent, width: 2),
              ),
            ),
            Transform.translate(
              offset: Offset(0, speaking ? -5 * glow : 0),
              child: Transform.rotate(angle: speaking ? 0.035 * glow : 0, child: child),
            ),
          ]);
        },
        child: SizedBox.square(
          dimension: size,
          child: ClipOval(child: BreathingAvatar(asset: asset, height: size + 16, semantic: 'L’avatar de Pol')),
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({required this.controller, required this.enabled, required this.onSend});

  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String> onSend;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        enabled: enabled,
        textInputAction: TextInputAction.send,
        onSubmitted: onSend,
        decoration: InputDecoration(
          hintText: 'Ou écris à Pol',
          filled: true,
          fillColor: context.colors.surfaceContainerHigh,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
          suffixIcon: IconButton(
            tooltip: 'Envoyer',
            icon: const Icon(Icons.send),
            onPressed: enabled ? () => onSend(controller.text) : null,
          ),
        ),
      );
}

class _Controls extends StatelessWidget {
  const _Controls({required this.muted, required this.canListen, required this.onMute, required this.onHangUp});

  final bool muted;
  final bool canListen;
  final VoidCallback onMute;
  final VoidCallback onHangUp;

  @override
  Widget build(BuildContext context) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton.filledTonal(
          tooltip: muted ? 'Réactiver le micro' : 'Couper le micro',
          iconSize: 24,
          style: IconButton.styleFrom(fixedSize: const Size.square(56), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
          onPressed: canListen ? onMute : null,
          icon: Icon(muted ? Icons.mic_off : Icons.mic_none),
        ),
        const SizedBox(width: 32),
        IconButton.filled(
          tooltip: 'Raccrocher',
          iconSize: 36,
          style: IconButton.styleFrom(
            fixedSize: const Size.square(96),
            backgroundColor: context.pol.hangup,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          ),
          onPressed: onHangUp,
          icon: const Icon(Icons.call_end),
        ),
        const SizedBox(width: 32),
        const SizedBox(width: 56),
      ]);
}
