import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

const accentPresets = [
  0xFFFF5A36, 0xFFE0386E, 0xFF8B5CF6, 0xFF3B6EF6, //
  0xFF0891B2, 0xFF12936A, 0xFFE09B0B, 0xFF4B5563,
];

class Paper {
  const Paper(this.name, this.light, this.dark);
  final String name;
  final Color light;
  final Color dark;
}

const papers = [
  Paper('Mist', Color(0xFFEDF0F6), Color(0xFF12151B)),
  Paper('White', Color(0xFFFFFFFF), Color(0xFF000000)),
  Paper('Sand', Color(0xFFF3EDE1), Color(0xFF17140F)),
  Paper('Blush', Color(0xFFF9ECEE), Color(0xFF1B1215)),
  Paper('Mint', Color(0xFFE7F2EC), Color(0xFF0E1713)),
  Paper('Lilac', Color(0xFFF0ECF9), Color(0xFF15111E)),
];

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
}

/// Shifts [color] lighter or darker until it is readable on [background].
Color readableOn(Color color, Color background, [double ratio = 4.5]) {
  final darken = background.computeLuminance() > .18;
  var hsl = HSLColor.fromColor(color);
  while (contrast(hsl.toColor(), background) < ratio) {
    final next = hsl.lightness + (darken ? -.02 : .02);
    if (next < 0 || next > 1) break;
    hsl = hsl.withLightness(next);
  }
  return hsl.toColor();
}

/// Every colour on screen comes from the chosen accent and paper.
class Palette extends ThemeExtension<Palette> {
  Palette(this.accent, Paper paper, this.dark)
    : paper = dark ? paper.dark : paper.light {
    ink = dark ? const Color(0xFFF1F2F5) : const Color(0xFF171A21);
    card = dark
        ? Color.alphaBlend(const Color(0x12FFFFFF), this.paper)
        : paper.light == const Color(0xFFFFFFFF)
        ? const Color(0xFFF5F5F6)
        : Color.alphaBlend(const Color(0xB8FFFFFF), this.paper);
    muted = ink.withValues(alpha: .66);
    line = ink.withValues(alpha: dark ? .14 : .10);
    accentText = readableOn(accent, this.paper);
    onAccent = contrast(Colors.white, accent) >= 3
        ? Colors.white
        : const Color(0xFF171A21);
  }

  final Color accent;
  final Color paper;
  final bool dark;
  late final Color ink, card, muted, line, accentText, onAccent;

  /// Entry and habit colours; the first follows the accent.
  late final marks = [
    accent,
    const Color(0xFFE5484D),
    const Color(0xFFE2A00F),
    const Color(0xFF2E9E6B),
    const Color(0xFF3B82F6),
    const Color(0xFF9061F9),
  ];

  Color mark(int i) => marks[i.clamp(0, marks.length - 1)];
  Color tint(Color c, [double amount = .16]) =>
      Color.alphaBlend(c.withValues(alpha: amount), card);

  static Palette of(BuildContext context) =>
      Theme.of(context).extension<Palette>()!;

  @override
  Palette copyWith() => this;
  @override
  Palette lerp(Palette? other, double t) => t < .5 ? this : other ?? this;
}

ThemeData plannerTheme(Palette p) {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: p.accent,
        brightness: p.dark ? Brightness.dark : Brightness.light,
      ).copyWith(
        primary: p.accentText,
        onPrimary: contrast(Colors.white, p.accentText) >= 4.5
            ? Colors.white
            : const Color(0xFF171A21),
        surface: p.paper,
        onSurface: p.ink,
        onSurfaceVariant: p.muted,
        outline: p.line,
        outlineVariant: p.line,
        surfaceTint: Colors.transparent,
        // The time picker draws itself from these.
        surfaceContainerHigh: p.paper,
        surfaceContainerHighest: p.card,
        primaryContainer: p.tint(p.accent),
        onPrimaryContainer: p.ink,
        tertiaryContainer: p.tint(p.accent),
        onTertiaryContainer: p.ink,
      );
  final base = ThemeData(colorScheme: scheme, extensions: [p]);
  final text = base.textTheme.apply(bodyColor: p.ink, displayColor: p.ink);
  return base.copyWith(
    scaffoldBackgroundColor: p.paper,
    canvasColor: p.paper,
    dividerColor: p.line,
    splashFactory: InkSparkle.splashFactory,
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium!.copyWith(
        fontSize: 28,
        height: 1.1,
        fontWeight: FontWeight.w700,
        letterSpacing: -.5,
      ),
      titleMedium: text.titleMedium!.copyWith(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        letterSpacing: -.2,
      ),
      bodyLarge: text.bodyLarge!.copyWith(fontSize: 16, letterSpacing: -.1),
      bodyMedium: text.bodyMedium!.copyWith(fontSize: 15, letterSpacing: -.1),
      bodySmall: text.bodySmall!.copyWith(fontSize: 13, color: p.muted),
      labelMedium: text.labelMedium!.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: InputBorder.none,
      hintStyle: TextStyle(color: p.muted),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.ink,
      contentTextStyle: TextStyle(color: p.paper, fontSize: 15),
      actionTextColor: readableOn(p.accent, p.ink),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.paper,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    // Read from the theme so an open sheet follows a change of colours.
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.paper,
      modalBackgroundColor: p.paper,
      dragHandleColor: p.muted,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}
