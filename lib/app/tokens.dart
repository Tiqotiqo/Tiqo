import 'dart:math' show min;

import 'package:flutter/animation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import 'oklch.dart';

export 'oklch.dart';

abstract final class Dk {
  static const bg = Color(0xFF080C14);
  static const s1 = Color(0xFF181512);
  static const s2 = Color(0xFF1E1A17);
  static const s3 = Color(0xFF26211E);
  static const s4 = Color(0xFF2D2824);
  static const s5 = Color(0xFF2A2521);
  static const s6 = Color(0xFF352F2B);
  static const s7 = Color(0xFF3B3530);
  static const picked = Color(0xFF574936);
  static const paper = Color(0xFF29231E);
  static const text = Color(0xFFF6F3ED);
  static const text2 = Color(0xFFD7D2C8);
  static const muted = Color(0xFFABA69B);
  static const faint = Color(0xFF9C968B);
  static const dim = Color(0xFF888277);
  static const ghost = Color(0xFF514A45);
  static const lineSoft = Color(0x08FFFFFF);
  static const line = Color(0x0FFFFFFF);
  static const lineStrong = Color(0x2EFFFFFF);
  static const hover = Color(0x0DFFFFFF);
  static const active = Color(0x14FFFFFF);
  static const primary = Color(0xFFEFD6A5);
  static const primaryHot = Color(0xFFFAE6BE);
  static const onPrimary = Color(0xFF1D140D);
  static const amber = Color(0xFFF0C64C);
  static const green = Color(0xFF4DBD72);
  static const blue = Color(0xFF4F90EC);
  static const red = Color(0xFFF2675A);
  static const late = Color(0xFFF08A7E);
  static const slate = Color(0xFF98A2B3);
  static const rose = Color(0xFFEC7096);
  static const teal = Color(0xFF45BFB4);
  static const sand = Color(0xFFEFA03E);
  static const violet = Color(0xFFA693F2);
}

abstract final class Lt {
  static const bg = Color(0xFFDCE4ED);
  static const s1 = Color(0xFFF7F3EB);
  static const s2 = Color(0xFFFDFBF7);
  static const s3 = Color(0xFFF4F0E6);
  static const s4 = Color(0xFFFFFEFD);
  static const s5 = Color(0xFFFEFDFC);
  static const s6 = Color(0xFFEEE9DE);
  static const s7 = Color(0xFFE6E0D4);
  static const picked = Color(0xFFE6D7BA);
  static const paper = Color(0xFFF9F5EC);
  static const fill = Color(0xFFF1ECE3);
  static const fillHot = Color(0xFFE8E2D7);
  static const track = Color(0xFFEBE6DB);
  static const thumb = Color(0xFFE6D7BA);
  static const text = Color(0xFF13161D);
  static const text2 = Color(0xFF303640);
  static const muted = Color(0xFF4C535F);
  static const faint = Color(0xFF5E6572);
  static const dim = Color(0xFF6C7380);
  static const ghost = Color(0xFFC1BAAB);
  static const lineSoft = Color(0x0A000000);
  static const line = Color(0x14000000);
  static const lineStrong = Color(0x33000000);
  static const hover = Color(0x0A000000);
  static const active = Color(0x12000000);
  static const primary = Color(0xFF1F3050);
  static const primaryHot = Color(0xFF2F4265);
  static const onPrimary = Color(0xFFFEFBF6);
  static const amber = Color(0xFF8F6000);
  static const green = Color(0xFF12753A);
  static const blue = Color(0xFF1A60CC);
  static const red = Color(0xFFC42A21);
  static const late = Color(0xFFB23C31);
  static const slate = Color(0xFF566378);
  static const rose = Color(0xFFC22758);
  static const teal = Color(0xFF0A766D);
  static const sand = Color(0xFFA65200);
  static const violet = Color(0xFF6548D0);
}

abstract final class C {
  static bool light = false;

  static bool clear = false;

  static bool over = false;

  static Color get bg => light ? Lt.bg : Dk.bg;
  static Color get s1 => light ? Lt.s1 : Dk.s1;
  static Color get s2 => light ? Lt.s2 : Dk.s2;
  static Color get s3 => light ? Lt.s3 : Dk.s3;
  static Color get s4 => light ? Lt.s4 : Dk.s4;
  static Color get s5 => light ? Lt.s5 : Dk.s5;
  static Color get s6 => light ? Lt.s6 : Dk.s6;
  static Color get s7 => light ? Lt.s7 : Dk.s7;
  static Color get picked => light ? Lt.picked : Dk.picked;
  static Color get paper => light ? Lt.paper : Dk.paper;
  static Color get text => light ? Lt.text : Dk.text;
  static Color get text2 => light ? Lt.text2 : Dk.text2;
  static Color get muted => clear ? text2 : (light ? Lt.muted : (over ? _overMuted : Dk.muted));
  static Color get faint => clear ? text2 : (over ? (light ? Lt.muted : _overFaint) : (light ? Lt.faint : Dk.faint));
  static Color get dim => clear || over ? (light ? Lt.faint : Dk.muted) : (light ? Lt.dim : Dk.dim);
  static Color get ghost => light ? Lt.ghost : Dk.ghost;
  static Color get lineSoft => light ? Lt.lineSoft : Dk.lineSoft;
  static Color get line => light ? Lt.line : Dk.line;
  static Color get lineStrong => light ? Lt.lineStrong : Dk.lineStrong;
  static Color get hover => light ? Lt.hover : Dk.hover;
  static Color get active => light ? Lt.active : Dk.active;

  static Color? accent;

  static Color get primary => _led(light ? Lt.primary : Dk.primary);
  static Color get primaryHot => _led(light ? Lt.primaryHot : Dk.primaryHot);

  static final _leds = <(int, int), Color>{};
  static Color _led(Color own) {
    final a = accent;
    if (a == null) return own;
    return _leds.putIfAbsent((own.toARGB32(), a.toARGB32()), () {
      final k = toLch(a);
      return lch(toLch(own).l, k.c.clamp(0, light ? .065 : .072), k.h);
    });
  }

  static Color get onPrimary => light ? Lt.onPrimary : Dk.onPrimary;
  static Color get amber => _own(light ? Lt.amber : Dk.amber);
  static Color get green => _own(light ? Lt.green : Dk.green);
  static Color get blue => _own(light ? Lt.blue : Dk.blue);
  static Color get red => _own(light ? Lt.red : Dk.red);
  static Color get late => _own(light ? Lt.late : Dk.late);
  static Color get slate => _own(light ? Lt.slate : Dk.slate);
  static Color get rose => _own(light ? Lt.rose : Dk.rose);
  static Color get teal => _own(light ? Lt.teal : Dk.teal);
  static Color get sand => _own(light ? Lt.sand : Dk.sand);
  static Color get violet => _own(light ? Lt.violet : Dk.violet);

  static const _overMuted = Color(0xFFC7C3BC), _overFaint = Color(0xFFBDB9B2);

  static const palette = [0xFF4F90EC, 0xFF98A2B3, 0xFFEC7096, 0xFFF2675A, 0xFFEFA03E, 0xFFF0C64C, 0xFF4DBD72, 0xFF45BFB4, 0xFFA3A3A3];

  static Color get fill => light ? Lt.fill : Dk.s4;
  static Color get fillHot => light ? Lt.fillHot : Dk.s7;

  static Color get track => light ? Lt.track : const Color(0x40000000);
  static Color get thumb => light ? Lt.thumb : Dk.picked;

  static Color get guide => light ? const Color(0x24000000) : const Color(0x24FFFFFF);

  static Color veil(double a) => (light ? Colors.black : Colors.white).withValues(alpha: light ? a * .8 : a);

  static Color ink(Color c) => _seen(c, clear ? (.052, .61) : over ? (.092, .42) : (.165, 0));

  static Color tone(Color c) => _seen(c, clear ? (.1, .39) : over ? (.165, .265) : (.29, 0));

  static final _inks = <(int, bool, double), Color>{};

  static Color _seen(Color c, (double, double) lum) {
    final k = light ? lum.$1 : lum.$2;
    if (k == 0) return c;
    return _inks.putIfAbsent((c.toARGB32(), light, k), () => light ? _ink(c, k) : _lift(c, k));
  }

  static Color _lift(Color c, double least) {
    if (c.computeLuminance() >= least) return c;
    final k = toLch(c);
    for (var l = k.l; l < 1; l += .01) {
      final out = lch(l, k.c, k.h);
      if (out.computeLuminance() >= least) return out;
    }
    return Colors.white;
  }

  static Color _own(Color c) {
    if (!clear && !over) return c;
    final out = ink(c);
    _from[out.toARGB32()] = c;
    return out;
  }

  static final _from = <int, Color>{};

  static const _vivid = {
    0xFF8F6000: Dk.amber, 0xFF12753A: Dk.green, 0xFF1A60CC: Dk.blue, 0xFFC42A21: Dk.red, 0xFFB23C31: Dk.late, 0xFF566378: Dk.slate,
    0xFFC22758: Dk.rose, 0xFF0A766D: Dk.teal, 0xFFA65200: Dk.sand, 0xFF6548D0: Dk.violet,
  };

  static Color vivid(Color c) {
    final own = _from[c.toARGB32()] ?? c;
    return light ? _vivid[own.toARGB32()] ?? own : own;
  }

  static Color _ink(Color c, double most) {
    var h = HSLColor.fromColor(c);
    if (h.hue > 38 && h.hue < 66 && h.saturation > .3) h = h.withHue(38 + (h.hue - 38) * .25);
    var l = h.lightness;
    var out = c;
    while (l > .1 && out.computeLuminance() > most) {
      l -= .02;
      out = h.withLightness(l).toColor();
    }
    return out;
  }
}

abstract final class Pig {
  static const dark = .755, light = .635;
  static const chroma = .118;

  static const block = .775, blockLight = .845, blockLightChroma = .088;

  static Color of(Color c, double light, double chroma) {
    final k = toLch(c);
    return k.c < .015 ? lch(light, .016, 80) : lch(light, min(chroma * _calm(k.h), k.c * 1.9), k.h);
  }

  static double _calm(double h) => h > 125 && h < 165 ? .84 : (h > 240 && h < 325 ? .8 : 1);
}

const _oldColors = {
  0xFF3D8BFF: 0xFF4F90EC, 0xFF30D158: 0xFF4DBD72, 0xFFFF5A4E: 0xFFF2675A, 0xFFFFCF33: 0xFFF0C64C, 0xFFFF9F0A: 0xFFEFA03E, 0xFF2ED3C6: 0xFF45BFB4,
  0xFFA48BFF: 0xFFA693F2, 0xFFFF5E8E: 0xFFEC7096, 0xFFA3E635: 0xFFA8CB5C, 0xFF38BDF8: 0xFF58B3E0, 0xFFF472D0: 0xFFDE82C5,
  0xFF9DB1F2: 0xFF4F90EC, 0xFF9FCB9A: 0xFF4DBD72, 0xFFEE9A8E: 0xFFF2675A, 0xFFE3C07A: 0xFFF0C64C,
  0xFFB0B6C6: 0xFF98A2B3, 0xFFDDA6BA: 0xFFEC7096, 0xFF8FCBBE: 0xFF45BFB4, 0xFFE3AE84: 0xFFEFA03E,
  0xFFC4B5E8: 0xFFA693F2, 0xFFC6D58E: 0xFFA8CB5C, 0xFF8EC5E8: 0xFF58B3E0, 0xFFE8A0C8: 0xFFDE82C5,
  0xFFEBBD57: 0xFFF0C64C,
  0xFF62C37A: 0xFF4DBD72,
  0xFF70A6F5: 0xFF4F90EC,
  0xFFED756E: 0xFFF2675A,
  0xFFE68AAF: 0xFFEC7096,
  0xFF49C7C0: 0xFF45BFB4,
  0xFFF1944F: 0xFFEFA03E,
  0xFFA0ACBE: 0xFF98A2B3,
  0xFFAA95E8: 0xFFA693F2,
  0xFFA9CD63: 0xFFA8CB5C,
  0xFF5DBEE9: 0xFF58B3E0,
  0xFFE17CC2: 0xFFDE82C5,
};

int upColor(int v) => _oldColors[v] ?? v;

abstract final class Sp {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const x2 = 32.0;
  static const x3 = 48.0;
}

abstract final class Fs {
  static const track = -.1;

  static const micro = 10.0;

  static const xxs = 11.0;
  static const xs = 12.0;
  static const sm = 13.0;
  static const md = 14.0;

  static const base = 15.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const x2 = 24.0;
  static const x3 = 32.0;
}

abstract final class R {
  static const xs = 6.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const x2 = 24.0;
  static const pill = 999.0;
}

/// Muelles con nombre (los mismos números que Reanimated: masa, rigidez, amortiguación).
/// Lo que sigue al dedo o se presenta va con muelle; lo que solo aparece, con curva Mo.
abstract final class Spr {
  /// Respuesta seca, sin rebote: interruptores, selección, cambios pequeños.
  static const snap = SpringDescription(mass: 1, stiffness: 420, damping: 40);

  /// Algo que se presenta (hoja, menú, tarjeta que crece). Un pelín de vida.
  static const present = SpringDescription(mass: 1, stiffness: 240, damping: 26);

  /// Con rebote visible: celebrar, contadores, iconos que saltan.
  static const lively = SpringDescription(mass: 1, stiffness: 220, damping: 18);

  /// Deslizamiento suave sin pasarse: indicadores que viajan, paneles.
  static const glide = SpringDescription(mass: 1, stiffness: 220, damping: 30);

  /// Volver a su sitio tras soltar (arrastre cancelado, tarjeta que se recoloca).
  static const back = SpringDescription(mass: 1, stiffness: 260, damping: 24);

  /// Transformar una caja en otra (toast, píldora que crece).
  static const morph = SpringDescription(mass: 1.1, stiffness: 170, damping: 30);

  /// Apretar y soltar.
  static const squish = SpringDescription(mass: .9, stiffness: 240, damping: 22);

  /// Pequeño y con mucho salto (puntos, insignias).
  static const pop = SpringDescription(mass: .6, stiffness: 220, damping: 11);

  /// Lento y tranquilo (respiración, ambiente).
  static const calm = SpringDescription(mass: 1, stiffness: 120, damping: 20);

  static const heavy = SpringDescription(mass: 1.6, stiffness: 100, damping: 24);
}

/// Un muelle convertido en curva, para usarlo donde Flutter pide Curve.
class SpringCurve extends Curve {
  const SpringCurve({this.stiffness = 380, this.damping = 40});

  final double stiffness;
  final double damping;

  @override
  double transformInternal(double t) {
    final desc = SpringDescription(mass: 1, stiffness: stiffness, damping: damping);
    final settle = _settleCache.putIfAbsent(stiffness * 1000 + damping, () {
      final sim = SpringSimulation(desc, 0, 1, 0);
      var x = 0.0;
      while (x < 3 && !sim.isDone(x)) {
        x += 1 / 120;
      }
      return x;
    });
    return SpringSimulation(desc, 0, 1, 0).x(t * settle);
  }
}

final _settleCache = <double, double>{};

abstract final class Mo {
  static const fast = Duration(milliseconds: 150);
  static const base = Duration(milliseconds: 180);
  static const slow = Duration(milliseconds: 240);
  static const panel = Duration(milliseconds: 280);
  static const page = Duration(milliseconds: 220);

  static const ease = Cubic(.25, .1, .25, 1);

  static const settle = Cubic(.22, 1, .36, 1);

  /// Tres curvas y nada más (diseño.md 1.28).
  /// Entrar: arranca rápido y se posa. Para lo que aparece o crece.
  static const enter = Cubic(.23, 1, .32, 1);

  /// Salir: arranca despacio y se va rápido. Para lo que se cierra o desaparece.
  static const exit = Cubic(.4, 0, 1, 1);

  /// Ir de un sitio a otro visible (zoom, cambio de tamaño de algo que ya está).
  static const move = Cubic(.65, 0, .35, 1);

  /// Entrada con un pequeño rebote, para lo que se celebra.
  static const pop = SpringCurve(stiffness: 260, damping: 18);
}

abstract final class Sh {
  static List<BoxShadow> get thumb => C.light ? const [BoxShadow(color: Color(0x1F1A1510), blurRadius: 3, offset: Offset(0, 1))] : const [];

  static List<BoxShadow> card(bool hot) => !C.light
      ? const []
      : hot
          ? const [BoxShadow(color: Color(0x141A1510), blurRadius: 2, offset: Offset(0, 1)), BoxShadow(color: Color(0x241A1510), blurRadius: 16, offset: Offset(0, 6), spreadRadius: -6)]
          : const [BoxShadow(color: Color(0x121A1510), blurRadius: 2, offset: Offset(0, 1)), BoxShadow(color: Color(0x001A1510), blurRadius: 16, offset: Offset(0, 6), spreadRadius: -6)];

  static List<BoxShadow> get float => C.light ? const [BoxShadow(color: Color(0x241A1510), blurRadius: 24, offset: Offset(0, 8), spreadRadius: -6), BoxShadow(color: Color(0x0F1A1510), blurRadius: 2, offset: Offset(0, 1))] : const [BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 10), spreadRadius: -6)];
  static List<BoxShadow> get lifted => C.light ? const [BoxShadow(color: Color(0x331A1510), blurRadius: 28, offset: Offset(0, 12), spreadRadius: -6), BoxShadow(color: Color(0x141A1510), blurRadius: 3, offset: Offset(0, 1))] : const [BoxShadow(color: Color(0x8C000000), blurRadius: 28, offset: Offset(0, 14), spreadRadius: -6)];
  static List<BoxShadow> get modal => C.light ? const [BoxShadow(color: Color(0x381A1510), blurRadius: 56, offset: Offset(0, 24), spreadRadius: -10), BoxShadow(color: Color(0x141A1510), blurRadius: 4, offset: Offset(0, 1))] : const [BoxShadow(color: Color(0x80000000), blurRadius: 48, offset: Offset(0, 24), spreadRadius: -8)];
}
