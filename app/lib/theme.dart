import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

/// Couleurs propres à Pol, hors rôles M3 standard.
@immutable
class PolColors extends ThemeExtension<PolColors> {
  const PolColors({
    required this.success,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.hangup,
    required this.glow,
  });

  final Color success;
  final Color successContainer;
  final Color onSuccessContainer;
  final Color hangup;
  final Color glow;

  @override
  PolColors copyWith() => this;

  @override
  PolColors lerp(PolColors? other, double t) => other ?? this;
}

// Rôles de couleur repris des maquettes (thème sombre rose, thème clair vert).
const _dark = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFFF4AFB4),
  onPrimary: Color(0xFF561D25),
  primaryContainer: Color(0xFF72333B),
  onPrimaryContainer: Color(0xFFFFDADC),
  secondary: Color(0xFFE5BDBF),
  onSecondary: Color(0xFF44292B),
  secondaryContainer: Color(0xFF583E41),
  onSecondaryContainer: Color(0xFFFFDADB),
  error: Color(0xFFFFB4AB),
  onError: Color(0xFF690005),
  surface: Color(0xFF121318),
  onSurface: Color(0xFFE3E2E8),
  onSurfaceVariant: Color(0xFFC5C6D0),
  surfaceContainerLowest: Color(0xFF0D0E13),
  surfaceContainerLow: Color(0xFF1A1B20),
  surfaceContainer: Color(0xFF1E1F25),
  surfaceContainerHigh: Color(0xFF292A2F),
  surfaceContainerHighest: Color(0xFF33353A),
  outline: Color(0xFF8F909A),
  outlineVariant: Color(0xFF45464F),
);

const _light = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFF1F7A4D),
  onPrimary: Color(0xFFFFFFFF),
  primaryContainer: Color(0xFFA8F0C6),
  onPrimaryContainer: Color(0xFF002111),
  secondary: Color(0xFF4E6356),
  onSecondary: Color(0xFFFFFFFF),
  secondaryContainer: Color(0xFFCFE9D9),
  onSecondaryContainer: Color(0xFF0B1F14),
  error: Color(0xFFBA1A1A),
  onError: Color(0xFFFFFFFF),
  surface: Color(0xFFF7FAF7),
  onSurface: Color(0xFF181D1A),
  onSurfaceVariant: Color(0xFF414943),
  surfaceContainerLowest: Color(0xFFFFFFFF),
  surfaceContainerLow: Color(0xFFF1F5F1),
  surfaceContainer: Color(0xFFEBEFEB),
  surfaceContainerHigh: Color(0xFFE5E9E5),
  surfaceContainerHighest: Color(0xFFDFE4E0),
  outline: Color(0xFF717973),
  outlineVariant: Color(0xFFC0C9C1),
);

const _darkExtra = PolColors(
  success: Color(0xFF8ED6A5),
  successContainer: Color(0xFF1D3A2A),
  onSuccessContainer: Color(0xFFA9F2C0),
  hangup: Color(0xFFDC362E),
  glow: Color(0xFF262830),
);

const _lightExtra = PolColors(
  success: Color(0xFF146C2E),
  successContainer: Color(0xFFC8F0CF),
  onSuccessContainer: Color(0xFF002106),
  hangup: Color(0xFFDC362E),
  glow: Color(0xFFDCE9E1),
);

/// Échelle de type M3 : Space Grotesk pour display, headline et title large ; Inter pour le reste.
TextTheme _text(TextTheme base) {
  final inter = GoogleFonts.interTextTheme(base);
  TextStyle? brand(TextStyle? s) => GoogleFonts.spaceGrotesk(textStyle: s);
  return inter.copyWith(
    displayLarge: brand(inter.displayLarge),
    displayMedium: brand(inter.displayMedium),
    displaySmall: brand(inter.displaySmall),
    headlineLarge: brand(inter.headlineLarge),
    headlineMedium: brand(inter.headlineMedium),
    headlineSmall: brand(inter.headlineSmall),
    titleLarge: brand(inter.titleLarge),
  );
}

/// [brandFonts] à false : polices système (tests hors ligne).
ThemeData polTheme(Brightness brightness, {bool brandFonts = true}) {
  final dark = brightness == Brightness.dark;
  final scheme = dark ? _dark : _light;
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  return base.copyWith(
    textTheme: brandFonts ? _text(base.textTheme) : base.textTheme,
    extensions: [dark ? _darkExtra : _lightExtra],
  );
}

extension PolTheme on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  PolColors get pol => Theme.of(this).extension<PolColors>()!;
}

TextStyle mono(BuildContext context) =>
    context.text.bodyMedium!.copyWith(fontFamily: GoogleFonts.robotoMono().fontFamily, fontFamilyFallback: const ['monospace']);
