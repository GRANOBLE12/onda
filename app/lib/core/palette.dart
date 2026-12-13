import 'package:flutter/material.dart';

/// Temas disponibles. Se eligen en Sonido › Apariencia.
enum OndaThemeId { lima, formal }

/// Colores de la app. Se guardan como ThemeExtension para que cualquier
/// widget los lea con `context.onda`.
@immutable
class OndaColors extends ThemeExtension<OndaColors> {
  const OndaColors({
    required this.bg,
    required this.surface,
    required this.surfaceHigh,
    required this.line,
    required this.text,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
  });

  final Color bg;
  final Color surface;
  final Color surfaceHigh;
  final Color line;
  final Color text;
  final Color muted;
  final Color accent;
  final Color onAccent;
  final Color accentSoft;

  static const lima = OndaColors(
    bg: Color(0xFF0D0E12),
    surface: Color(0xFF17181F),
    surfaceHigh: Color(0xFF1D1E27),
    line: Color(0xFF262833),
    text: Color(0xFFF2F2F5),
    muted: Color(0xFF9A9CA8),
    accent: Color(0xFFD4FF3A),
    onAccent: Color(0xFF0D0E12),
    accentSoft: Color(0xFF1A2008),
  );

  static const formal = OndaColors(
    bg: Color(0xFF121214),
    surface: Color(0xFF1C1C1F),
    surfaceHigh: Color(0xFF232326),
    line: Color(0xFF2A2A2E),
    text: Color(0xFFF5F5F7),
    muted: Color(0xFFA7A7AD),
    accent: Color(0xFFFFFFFF),
    onAccent: Color(0xFF121214),
    accentSoft: Color(0xFF26262A),
  );

  static OndaColors of(OndaThemeId id) => id == OndaThemeId.formal ? formal : lima;

  /// Colores para las carátulas generadas cuando una canción no trae imagen.
  static const artColors = <Color>[
    Color(0xFF8B7CFF),
    Color(0xFFFF8A5B),
    Color(0xFF3AD6C2),
    Color(0xFFF2C94C),
    Color(0xFF5B8CFF),
    Color(0xFFE06C9F),
  ];

  @override
  OndaColors copyWith() => this;

  @override
  OndaColors lerp(covariant ThemeExtension<OndaColors>? other, double t) {
    if (other is! OndaColors) return this;
    return OndaColors(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceHigh: Color.lerp(surfaceHigh, other.surfaceHigh, t)!,
      line: Color.lerp(line, other.line, t)!,
      text: Color.lerp(text, other.text, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
    );
  }
}

ThemeData buildOndaTheme(OndaColors c) {
  final scheme = ColorScheme.dark(
    primary: c.accent,
    onPrimary: c.onAccent,
    secondary: c.accent,
    onSecondary: c.onAccent,
    surface: c.surface,
    onSurface: c.text,
    outline: c.line,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.bg,
    canvasColor: c.bg,
    extensions: [c],
    splashFactory: InkRipple.splashFactory,
    appBarTheme: AppBarTheme(backgroundColor: c.bg, foregroundColor: c.text, elevation: 0, scrolledUnderElevation: 0),
    sliderTheme: SliderThemeData(
      activeTrackColor: c.accent,
      inactiveTrackColor: c.line,
      thumbColor: c.accent,
      overlayColor: c.accent.withValues(alpha: 0.12),
      trackHeight: 4,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.onAccent : c.muted),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.accent : c.line),
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: c.surface, showDragHandle: true),
    dialogTheme: DialogThemeData(backgroundColor: c.surface),
    snackBarTheme: SnackBarThemeData(backgroundColor: c.surfaceHigh, contentTextStyle: TextStyle(color: c.text)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      hintStyle: TextStyle(color: c.muted),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c.line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c.accent)),
    ),
  );
}

extension OndaColorsContext on BuildContext {
  OndaColors get onda => Theme.of(this).extension<OndaColors>() ?? OndaColors.lima;
}

String formatDuration(Duration d) {
  final total = d.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = (total % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
}
