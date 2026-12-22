import 'dart:ui';

import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import 'tokens.dart';
import 'lang.dart';

export 'tokens.dart';

class Tq extends ThemeExtension<Tq> {
  const Tq({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.line,
    required this.text,
    required this.muted,
    required this.accent,
    required this.radius,
    required this.style,
    required this.dark,
    required this.chrome,
    required this.chromeItem,
    required this.chromeText,
    required this.chromeMuted,
    required this.ink,
    this.glass = false,
    this.sysGlass = false,
  });

  final bool glass;
  final bool sysGlass;

  final Color chrome;
  final Color chromeItem;
  final Color chromeText;
  final Color chromeMuted;
  final Color ink;

  final Color bg;
  final Color surface;
  final Color surface2;
  final Color line;
  final Color text;
  final Color muted;
  final Color accent;
  final double radius;
  final AppStyle style;
  final bool dark;

  static Tq of(BuildContext c) => Theme.of(c).extension<Tq>()!;

  bool get minimal => style == AppStyle.minimal;
  bool get express => style == AppStyle.express;

  @override
  Tq copyWith() => this;

  @override
  Tq lerp(Tq? o, double t) {
    if (o == null) return this;
    return Tq(
      bg: Color.lerp(bg, o.bg, t)!,
      surface: Color.lerp(surface, o.surface, t)!,
      surface2: Color.lerp(surface2, o.surface2, t)!,
      line: Color.lerp(line, o.line, t)!,
      text: Color.lerp(text, o.text, t)!,
      muted: Color.lerp(muted, o.muted, t)!,
      accent: Color.lerp(accent, o.accent, t)!,
      radius: lerpDouble(radius, o.radius, t)!,
      style: t < .5 ? style : o.style,
      dark: t < .5 ? dark : o.dark,
      chrome: Color.lerp(chrome, o.chrome, t)!,
      chromeItem: Color.lerp(chromeItem, o.chromeItem, t)!,
      chromeText: Color.lerp(chromeText, o.chromeText, t)!,
      chromeMuted: Color.lerp(chromeMuted, o.chromeMuted, t)!,
      ink: Color.lerp(ink, o.ink, t)!,
      glass: t < .5 ? glass : o.glass,
      sysGlass: t < .5 ? sysGlass : o.sysGlass,
    );
  }
}

const accents = [
  0xFFECECEC,
  0xFFFFCF33,
  0xFF3D8BFF,
  0xFF30D158,
  0xFFFF5A4E,
  0xFF2ED3C6,
  0xFF98A2B3,
  0xFFFF5E8E,
];

const defaultAccent = 0xFFECECEC;

Color priorityColor(Priority p, Color muted) => switch (p) {
      Priority.high => C.red,
      Priority.medium => C.amber,
      Priority.low => C.blue,
      Priority.none => muted,
    };

const appFonts = ['Inter', 'Geist', 'NunitoHeavy'];

String get appFont {
  final f = AppState.instance.setting('font', 'Inter');
  if (f == 'Nunito') return 'NunitoHeavy';
  return appFonts.contains(f) ? f : 'Inter';
}

/// Cuánto color lleva el acento: 1 entero, 0 el gris claro de la app.
double get accentStrength => AppState.instance.setting<num>('accentStrength', 1.0).toDouble().clamp(0.0, 1.0);

Color strengthen(Color c, double k) => k >= 1 ? c : Color.lerp(const Color(defaultAccent), c, .15 + .85 * k)!;

double get textScale => AppState.instance.setting('textScale', 1.0);

const tagPalette = [0xFF3D8BFF, 0xFF30D158, 0xFFFFCF33, 0xFFFF5A4E, 0xFF2ED3C6, 0xFF98A2B3, 0xFFFF5E8E, 0xFFA48BFF];

Color tagColor(String tag) {
  final root = tag.split('/').first.toLowerCase();
  var h = 0;
  for (final c in root.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  final custom = AppState.instance.setting<int?>('tagColor:$root', null);
  return Color(custom == null ? tagPalette[h % tagPalette.length] : upColor(custom));
}

Color onAccent(Color c) => c.computeLuminance() > .45 ? C.onPrimary : Colors.white;

Color tagInk(Color c, bool dark) => dark ? Color.lerp(c, Colors.white, .2)! : Color.lerp(c, Colors.black, .38)!;

final priorityNames = {
  Priority.none: tr('No priority', 'Sin prioridad'),
  Priority.low: tr('Low', 'Baja'),
  Priority.medium: tr('Medium', 'Media'),
  Priority.high: tr('High', 'Alta'),
};

ThemeData buildTheme(Brightness b, Color color, AppStyle style, {bool glass = false, bool sysGlass = false}) {
  final accent = strengthen(color, accentStrength);
  final lightChrome = sysGlass && b == Brightness.light;
  final dark = b == Brightness.dark;
  const radius = R.md;
  final g = glass && dark;
  final tq = Tq(
    bg: dark ? C.s2 : const Color(0xFFFBFAF8),
    surface: dark ? C.lineSoft : const Color(0xFFF2F1EE),
    surface2: dark ? C.line : const Color(0xFFE9E8E4),
    line: dark ? C.line : const Color(0xFFE7E5E1),
    text: dark ? C.text : const Color(0xFF141414),
    muted: dark ? C.muted : const Color(0xFF8A8A8A),
    accent: accent,
    radius: radius,
    style: style,
    dark: dark,
    chrome: glass ? Colors.transparent : C.bg,
    chromeItem: g ? const Color(0x1FFFFFFF) : (lightChrome ? const Color(0x14000000) : C.s7),
    glass: glass,
    sysGlass: sysGlass,
    chromeText: lightChrome ? const Color(0xFF202020) : C.text,
    chromeMuted: g ? const Color(0xB3FFFFFF) : (lightChrome ? const Color(0xFF4A4A4A) : C.faint),
    ink: dark ? C.text : const Color(0xFF141414),
  );
  const neutral = C.s7;
  final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: b).copyWith(
    primary: accent,
    onPrimary: onAccent(accent),
    primaryContainer: neutral,
    onPrimaryContainer: tq.text,
    secondary: accent,
    onSecondary: onAccent(accent),
    secondaryContainer: neutral,
    onSecondaryContainer: tq.text,
    tertiary: accent,
    tertiaryContainer: neutral,
    onTertiaryContainer: tq.text,
    surface: dark ? C.s2 : tq.bg,
    onSurface: tq.text,
    onSurfaceVariant: tq.muted,
    surfaceTint: Colors.transparent,
    surfaceContainerLowest: C.bg,
    surfaceContainerLow: C.s1,
    surfaceContainer: C.s3,
    surfaceContainerHigh: C.s5,
    surfaceContainerHighest: neutral,
    outline: C.lineStrong,
    outlineVariant: tq.line,
    error: C.red,
  );
  const w = FontWeight.w500;
  const wStrong = FontWeight.w600;
  final base = ThemeData(useMaterial3: true, brightness: b, colorScheme: scheme, fontFamily: appFont);
  final btnText = TextStyle(fontFamily: appFont, fontWeight: wStrong, fontSize: Fs.sm, letterSpacing: Fs.track);
  const btnShape = StadiumBorder();
  return base.copyWith(
    scaffoldBackgroundColor: tq.chrome,
    canvasColor: tq.bg,
    extensions: [tq],
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: C.hover,
    focusColor: Colors.transparent,
    splashColor: Colors.transparent,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: C.text,
      selectionColor: const Color(0x40FFFFFF),
      selectionHandleColor: C.text,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.hovered) ? 8 : 5),
      radius: const Radius.circular(8),
      thumbColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.dragged)
          ? const Color(0x4DFFFFFF)
          : st.contains(WidgetState.hovered)
              ? const Color(0x33FFFFFF)
              : const Color(0x1AFFFFFF)),
      crossAxisMargin: 2,
      mainAxisMargin: 4,
    ),
    dividerTheme: DividerThemeData(color: tq.line, thickness: 1, space: 1),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? C.onPrimary : C.faint),
      trackColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? C.primary : C.s7),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      overlayColor: WidgetStateProperty.all(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.xs - 1)),
      side: const BorderSide(color: C.dim, width: 1.4),
      fillColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? C.primary : Colors.transparent),
      checkColor: WidgetStateProperty.all(C.onPrimary),
      overlayColor: WidgetStateProperty.all(Colors.transparent),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? C.primary : C.dim),
      overlayColor: WidgetStateProperty.all(Colors.transparent),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.primary,
        foregroundColor: C.onPrimary,
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        textStyle: btnText,
        shape: btnShape,
        elevation: 0,
      ).copyWith(overlayColor: WidgetStateProperty.all(const Color(0x14000000))),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.transparent,
        foregroundColor: tq.text,
        shadowColor: Colors.transparent,
        elevation: 0,
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        textStyle: btnText,
        side: const BorderSide(color: C.line),
        shape: btnShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: tq.text,
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        textStyle: btnText,
        side: const BorderSide(color: C.line),
        shape: btnShape,
      ).copyWith(overlayColor: WidgetStateProperty.all(C.hover)),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: tq.text,
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textStyle: btnText,
        shape: btnShape,
      ).copyWith(overlayColor: WidgetStateProperty.all(C.hover)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? neutral : Colors.transparent),
        foregroundColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? tq.text : tq.muted),
        side: WidgetStateProperty.all(const BorderSide(color: C.line)),
      ),
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: C.text2,
      inactiveTrackColor: C.s7,
      thumbColor: C.text,
      overlayColor: Colors.transparent,
      trackHeight: 3,
      thumbShape: RoundSliderThumbShape(enabledThumbRadius: 7, elevation: 0, pressedElevation: 0),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: C.s5, borderRadius: BorderRadius.circular(R.xs), border: Border.all(color: C.line)),
      textStyle: TextStyle(color: C.text2, fontSize: Fs.xs, fontFamily: appFont, fontWeight: w),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      waitDuration: const Duration(milliseconds: 450),
    ),
    textTheme: base.textTheme.apply(bodyColor: tq.text, displayColor: tq.text).copyWith(
          headlineMedium: base.textTheme.headlineMedium?.copyWith(fontWeight: wStrong, color: tq.text, letterSpacing: -.6, fontSize: Fs.x2),
          titleLarge: base.textTheme.titleLarge?.copyWith(fontWeight: wStrong, color: tq.text, letterSpacing: -.3, fontSize: Fs.xl),
          titleMedium: base.textTheme.titleMedium?.copyWith(fontWeight: wStrong, color: tq.text, fontSize: Fs.lg, letterSpacing: Fs.track),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(fontWeight: w, fontSize: Fs.md, letterSpacing: Fs.track),
          bodySmall: base.textTheme.bodySmall?.copyWith(fontWeight: w, fontSize: Fs.xs, color: tq.muted, letterSpacing: Fs.track),
          displayLarge: base.textTheme.displayLarge?.copyWith(letterSpacing: Fs.track, color: tq.text),
          displayMedium: base.textTheme.displayMedium?.copyWith(letterSpacing: Fs.track, color: tq.text),
          displaySmall: base.textTheme.displaySmall?.copyWith(letterSpacing: Fs.track, color: tq.text),
          headlineLarge: base.textTheme.headlineLarge?.copyWith(letterSpacing: Fs.track, color: tq.text),
          headlineSmall: base.textTheme.headlineSmall?.copyWith(letterSpacing: Fs.track, color: tq.text),
          titleSmall: base.textTheme.titleSmall?.copyWith(letterSpacing: Fs.track, color: tq.text),
          bodyLarge: base.textTheme.bodyLarge?.copyWith(letterSpacing: Fs.track, color: tq.text),
          labelLarge: base.textTheme.labelLarge?.copyWith(letterSpacing: Fs.track, color: tq.text),
          labelMedium: base.textTheme.labelMedium?.copyWith(letterSpacing: Fs.track, color: tq.text),
          labelSmall: base.textTheme.labelSmall?.copyWith(letterSpacing: Fs.track, color: tq.text),
        ),
    dialogTheme: DialogThemeData(
      backgroundColor: C.s5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.xl), side: const BorderSide(color: C.line)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: C.s5,
      showDragHandle: true,
      dragHandleColor: C.ghost,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(R.xl))),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: C.s5,
      elevation: 0,
      menuPadding: const EdgeInsets.all(Sp.xs),
      labelTextStyle: WidgetStatePropertyAll(TextStyle(color: C.text2, fontSize: Fs.sm, fontFamily: appFont, fontWeight: FontWeight.w500)),
      textStyle: TextStyle(color: C.text2, fontSize: Fs.sm, fontFamily: appFont, fontWeight: FontWeight.w500),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.sm + 2), side: const BorderSide(color: C.line)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: C.s6,
      contentTextStyle: TextStyle(color: C.text, fontFamily: appFont, fontWeight: w, fontSize: Fs.sm),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.md), side: const BorderSide(color: C.line)),
      actionTextColor: C.text,
      elevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.s4,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(R.sm), borderSide: const BorderSide(color: C.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(R.sm), borderSide: const BorderSide(color: C.line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(R.sm), borderSide: const BorderSide(color: C.lineStrong)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      hintStyle: const TextStyle(color: C.faint),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: C.s4,
      side: const BorderSide(color: C.line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.sm)),
      labelStyle: TextStyle(color: tq.text, fontFamily: appFont, fontWeight: w),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
      TargetPlatform.windows: SpringPageTransitions(),
      TargetPlatform.linux: SpringPageTransitions(),
      TargetPlatform.macOS: SpringPageTransitions(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
  );
}

const spring = Mo.settle;
const springBouncy = Mo.settle;
const springMs = Mo.panel;

class SpringPageTransitions extends PageTransitionsBuilder {
  const SpringPageTransitions();

  @override
  Duration get transitionDuration => Mo.page;

  @override
  Duration get reverseTransitionDuration => Mo.fast;

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    final a = CurvedAnimation(parent: animation, curve: Mo.ease, reverseCurve: Mo.exit);
    return FadeTransition(
      opacity: a,
      child: AnimatedBuilder(
        animation: a,
        child: child,
        builder: (context, child) => Transform.translate(offset: Offset(0, (1 - a.value) * 8), child: child),
      ),
    );
  }
}

class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius, this.blur = 24, this.opacity = .72, this.padding});

  final Widget child;
  final BorderRadius? radius;
  final double blur;
  final double opacity;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final t = Tq.of(context);
    final r = radius ?? BorderRadius.circular(t.radius + 8);
    return ClipRRect(
      borderRadius: r,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: r,
            color: t.surface.withValues(alpha: t.surface.a * opacity),
            border: Border.all(color: t.text.withValues(alpha: t.dark ? .08 : .06)),
          ),
          child: child,
        ),
      ),
    );
  }
}
