import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Écran large (M3 « expanded ») : barre latérale et deux volets.
bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 840;

/// Icône Lucide `audio-lines`, l'icône de l'appel (jamais un combiné).
class AudioLinesIcon extends StatelessWidget {
  const AudioLinesIcon({super.key, this.size = 24, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: _AudioLines(color ?? IconTheme.of(context).color ?? context.colors.onSurface),
      );
}

class _AudioLines extends CustomPainter {
  _AudioLines(this.color);

  final Color color;
  // Segments de l'icône Lucide, dans sa grille 24 × 24 : (x, haut, bas).
  static const _bars = [(2.0, 10.0, 13.0), (6.0, 6.0, 17.0), (10.0, 3.0, 21.0), (14.0, 8.0, 15.0), (18.0, 5.0, 18.0), (22.0, 10.0, 13.0)];

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2 * k
      ..strokeCap = StrokeCap.round;
    for (final (x, top, bottom) in _bars) {
      canvas.drawLine(Offset(x * k, top * k), Offset(x * k, bottom * k), paint);
    }
  }

  @override
  bool shouldRepaint(_AudioLines old) => old.color != color;
}

/// Titre de section des listes M3 (title small, couleur primary).
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.label, {super.key, this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 8)});

  final String label;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Text(label, style: context.text.titleSmall?.copyWith(color: context.colors.primary)),
      );
}

/// Pastille contour de 32 dp (puce d'information M3) : point ou icône, puis texte.
class InfoPill extends StatelessWidget {
  const InfoPill({super.key, required this.label, this.dot, this.icon});

  final String label;
  final Color? dot;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        height: 32,
        padding: const EdgeInsets.only(left: 8, right: 16),
        decoration: BoxDecoration(
          border: Border.all(color: context.colors.outlineVariant),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox.square(
            dimension: 18,
            child: icon != null
                ? Icon(icon, size: 18, color: context.colors.onSurfaceVariant)
                : Center(child: Icon(Icons.circle, size: 8, color: dot)),
          ),
          const SizedBox(width: 8),
          Text(label, style: context.text.labelLarge?.copyWith(color: context.colors.onSurfaceVariant)),
        ]),
      );
}

/// Pastille « En ligne » / « Hors ligne ».
class OnlineChip extends StatelessWidget {
  const OnlineChip({super.key, required this.online, this.loading = false});

  final bool online;
  final bool loading;

  @override
  Widget build(BuildContext context) => loading
      ? Semantics(
          label: 'Connexion au serveur',
          child: Container(
            height: 32,
            padding: const EdgeInsets.only(left: 8, right: 16),
            decoration: BoxDecoration(
              border: Border.all(color: context.colors.outlineVariant),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 8),
              Text('Connexion…', style: context.text.labelLarge?.copyWith(color: context.colors.onSurfaceVariant)),
            ]),
          ),
        )
      : InfoPill(
          label: online ? 'En ligne' : 'Hors ligne',
          dot: online ? context.pol.success : context.colors.error,
        );
}

/// L'avatar vivant : il respire, penche parfois la tête, et sautille quand on le touche
/// ([playful]). Tout s'arrête si l'utilisateur a demandé moins d'animations.
class BreathingAvatar extends StatefulWidget {
  const BreathingAvatar({super.key, required this.asset, required this.height, this.semantic, this.playful = false});

  final String asset;
  final double height;
  final String? semantic;
  final bool playful;

  @override
  State<BreathingAvatar> createState() => _BreathingAvatarState();
}

/// Culbuto : Pol a tout son poids en bas. Une tape le fait basculer loin,
/// puis il oscille longtemps autour de la verticale et finit toujours debout.
class Wobble {
  /// Pulsation propre (une oscillation ≈ 1,2 s) et amortissement (≈ 8 s avant le repos).
  static const omega = 5.2;
  static const damping = 1.1;
  static const maxAngle = 0.62;

  double angle = 0;
  double speed = 0;

  bool get resting => angle.abs() < 0.005 && speed.abs() < 0.03;

  /// Pousse Pol : [direction] vaut 1 vers la droite, -1 vers la gauche.
  void push(double direction) => speed += direction * 2.9;

  /// Avance la simulation de [dt] secondes (ressort amorti, pas fixes pour la stabilité).
  void step(double dt) {
    const h = 1 / 240;
    for (var left = dt.clamp(0, 0.1); left > 0; left -= h) {
      final d = left < h ? left : h;
      speed += (-omega * omega * angle - damping * speed) * d;
      angle = (angle + speed * d).clamp(-maxAngle, maxAngle);
    }
    if (resting) angle = speed = 0;
  }
}

class _BreathingAvatarState extends State<BreathingAvatar> with TickerProviderStateMixin {
  late final _breath = AnimationController(vsync: this, duration: const Duration(milliseconds: 2100))..repeat(reverse: true);
  late final _tilt = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  late final _ticker = createTicker(_tick);
  final _wobble = Wobble();
  final _angle = ValueNotifier<double>(0);
  Duration _last = Duration.zero;
  Timer? _idle;
  var _side = 1.0;

  @override
  void initState() {
    super.initState();
    if (widget.playful) _idle = Timer.periodic(const Duration(seconds: 7), (_) => _glance());
  }

  void _glance() {
    if (_ticker.isActive || _tilt.isAnimating) return;
    _side = -_side;
    _tilt.forward(from: 0);
  }

  void _push(TapDownDetails details, double width) {
    // On tape à gauche : il part à droite, comme un punching-ball.
    _wobble.push(details.localPosition.dx < width / 2 ? 1 : -1);
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    _wobble.step((elapsed - _last).inMicroseconds / 1e6);
    _last = elapsed;
    _angle.value = _wobble.angle;
    if (_wobble.resting) _ticker.stop();
  }

  @override
  void dispose() {
    _idle?.cancel();
    _ticker.dispose();
    _angle.dispose();
    _breath.dispose();
    _tilt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(widget.asset, height: widget.height, semanticLabel: widget.semantic);
    if (MediaQuery.disableAnimationsOf(context)) return image;
    // Base ronde : Pol roule sur un arc de rayon [base], son centre de rotation est au-dessus du sol.
    final base = widget.height * 0.16;
    final body = AnimatedBuilder(
      animation: Listenable.merge([_breath, _tilt, _angle]),
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_breath.value);
        final glance = _side * 0.05 * Curves.easeInOut.transform(_tilt.value < 0.5 ? _tilt.value * 2 : 2 - _tilt.value * 2);
        final angle = _angle.value + glance;
        return Transform.translate(
          offset: Offset(base * angle, 0),
          child: Transform.rotate(
            angle: angle,
            alignment: Alignment(0, 1 - 2 * base / widget.height),
            child: Transform.scale(
              scaleX: 1 + 0.012 * t,
              scaleY: 1 + 0.022 * t,
              alignment: Alignment.bottomCenter,
              child: child,
            ),
          ),
        );
      },
      child: image,
    );
    if (!widget.playful) return body;
    return LayoutBuilder(
      builder: (context, box) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => _push(d, box.maxWidth.isFinite ? box.maxWidth : widget.height),
        child: MouseRegion(cursor: SystemMouseCursors.click, child: body),
      ),
    );
  }
}

/// Icône ronde de 40 dp en tête de ligne de liste.
class LeadingIcon extends StatelessWidget {
  const LeadingIcon(this.icon, {super.key, required this.background, required this.foreground});

  final IconData icon;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: 20,
        backgroundColor: background,
        child: Icon(icon, color: foreground),
      );
}
