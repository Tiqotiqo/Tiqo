import 'package:flutter/animation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

abstract final class Dk {
  static const bg = Color(0xFF0B0B0C);
  static const s1 = Color(0xFF151516);
  static const s2 = Color(0xFF19191A);
  static const s3 = Color(0xFF1E1E20);
  static const s4 = Color(0xFF232325);
  static const s5 = Color(0xFF212123);
  static const s6 = Color(0xFF2A2A2D);
  static const s7 = Color(0xFF2C2C2F);
  static const picked = Color(0xFF3A3A3E);
  static const text = Color(0xFFF5F5F7);
  static const text2 = Color(0xFFD1D1D6);
  static const muted = Color(0xFFA1A1A8);
  static const faint = Color(0xFF8E8E95);
  static const dim = Color(0xFF68686F);
  static const ghost = Color(0xFF48484E);
  static const lineSoft = Color(0x08FFFFFF);
  static const line = Color(0x0FFFFFFF);
  static const lineStrong = Color(0x2EFFFFFF);
  static const hover = Color(0x0DFFFFFF);
  static const active = Color(0x14FFFFFF);
  static const primary = Color(0xFFF2F2F4);
  static const onPrimary = Color(0xFF111112);
  static const amber = Color(0xFFFFCF33);
  static const green = Color(0xFF30D158);
  static const blue = Color(0xFF3D8BFF);
  static const red = Color(0xFFFF5A4E);
  static const late = Color(0xFFF08A7E);
  static const slate = Color(0xFF98A2B3);
  static const rose = Color(0xFFFF5E8E);
  static const teal = Color(0xFF2ED3C6);
  static const sand = Color(0xFFFF9F0A);
  static const violet = Color(0xFFA48BFF);
}

abstract final class Lt {
  static const bg = Color(0xFFE9E9EE);
  static const s1 = Color(0xFFF6F6F9);
  static const s2 = Color(0xFFFFFFFF);
  static const s3 = Color(0xFFF5F5F8);
  static const s4 = Color(0xFFFFFFFF);
  static const s5 = Color(0xFFFFFFFF);
  static const s6 = Color(0xFFEEEEF2);
  static const s7 = Color(0xFFE5E5EA);
  static const picked = Color(0xFFD8D8DF);
  static const text = Color(0xFF141417);
  static const text2 = Color(0xFF34343A);
  static const muted = Color(0xFF53535C);
  static const faint = Color(0xFF67676F);
  static const dim = Color(0xFF878791);
  static const ghost = Color(0xFFBDBDC6);
  static const lineSoft = Color(0x0A000000);
  static const line = Color(0x14000000);
  static const lineStrong = Color(0x33000000);
  static const hover = Color(0x0A000000);
  static const active = Color(0x12000000);
  static const primary = Color(0xFF19191C);
  static const onPrimary = Color(0xFFFFFFFF);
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

  static Color get bg => light ? Lt.bg : Dk.bg;
  static Color get s1 => light ? Lt.s1 : Dk.s1;
  static Color get s2 => light ? Lt.s2 : Dk.s2;
  static Color get s3 => light ? Lt.s3 : Dk.s3;
  static Color get s4 => light ? Lt.s4 : Dk.s4;
  static Color get s5 => light ? Lt.s5 : Dk.s5;
  static Color get s6 => light ? Lt.s6 : Dk.s6;
  static Color get s7 => light ? Lt.s7 : Dk.s7;
  static Color get picked => light ? Lt.picked : Dk.picked;
  static Color get text => light ? Lt.text : Dk.text;
  static Color get text2 => light ? Lt.text2 : Dk.text2;
  static Color get muted => light ? Lt.muted : Dk.muted;
  static Color get faint => light ? Lt.faint : Dk.faint;
  static Color get dim => light ? Lt.dim : Dk.dim;
  static Color get ghost => light ? Lt.ghost : Dk.ghost;
  static Color get lineSoft => light ? Lt.lineSoft : Dk.lineSoft;
  static Color get line => light ? Lt.line : Dk.line;
  static Color get lineStrong => light ? Lt.lineStrong : Dk.lineStrong;
  static Color get hover => light ? Lt.hover : Dk.hover;
  static Color get active => light ? Lt.active : Dk.active;
  static Color get primary => light ? Lt.primary : Dk.primary;
  static Color get onPrimary => light ? Lt.onPrimary : Dk.onPrimary;
  static Color get amber => light ? Lt.amber : Dk.amber;
  static Color get green => light ? Lt.green : Dk.green;
  static Color get blue => light ? Lt.blue : Dk.blue;
  static Color get red => light ? Lt.red : Dk.red;
  static Color get late => light ? Lt.late : Dk.late;
  static Color get slate => light ? Lt.slate : Dk.slate;
  static Color get rose => light ? Lt.rose : Dk.rose;
  static Color get teal => light ? Lt.teal : Dk.teal;
  static Color get sand => light ? Lt.sand : Dk.sand;
  static Color get violet => light ? Lt.violet : Dk.violet;

  static const palette = [0xFF3D8BFF, 0xFF98A2B3, 0xFFFF5E8E, 0xFFFF5A4E, 0xFFFF9F0A, 0xFFFFCF33, 0xFF30D158, 0xFF2ED3C6, 0xFFA3A3A3];

  static Color get fill => light ? const Color(0xFFF0F0F4) : Dk.s4;
  static Color get fillHot => light ? const Color(0xFFE6E6EB) : Dk.s7;

  static Color get track => light ? const Color(0xFFE9E9EE) : const Color(0x40000000);
  static Color get thumb => light ? Colors.white : Dk.s7;

  static Color get guide => light ? const Color(0x24000000) : const Color(0x24FFFFFF);

  static Color veil(double a) => (light ? Colors.black : Colors.white).withValues(alpha: light ? a * .8 : a);

  static Color ink(Color c) => light ? _inks.putIfAbsent(c.toARGB32(), () => _ink(c, .165)) : c;

  static Color tone(Color c) => light ? _tones.putIfAbsent(c.toARGB32(), () => _ink(c, .29)) : c;

  static final _inks = <int, Color>{};
  static final _tones = <int, Color>{};

  static const _vivid = {
    0xFF8F6000: Dk.amber, 0xFF12753A: Dk.green, 0xFF1A60CC: Dk.blue, 0xFFC42A21: Dk.red, 0xFFB23C31: Dk.late, 0xFF566378: Dk.slate,
    0xFFC22758: Dk.rose, 0xFF0A766D: Dk.teal, 0xFFA65200: Dk.sand, 0xFF6548D0: Dk.violet,
  };

  static Color vivid(Color c) => light ? _vivid[c.toARGB32()] ?? c : c;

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

const _oldColors = {
  0xFF9DB1F2: 0xFF3D8BFF, 0xFF9FCB9A: 0xFF30D158, 0xFFEE9A8E: 0xFFFF5A4E, 0xFFE3C07A: 0xFFFFCF33,
  0xFFB0B6C6: 0xFF98A2B3, 0xFFDDA6BA: 0xFFFF5E8E, 0xFF8FCBBE: 0xFF2ED3C6, 0xFFE3AE84: 0xFFFF9F0A,
  0xFFC4B5E8: 0xFFA48BFF, 0xFFC6D58E: 0xFFA3E635, 0xFF8EC5E8: 0xFF38BDF8, 0xFFE8A0C8: 0xFFF472D0,
  0xFFEBBD57: 0xFFFFCF33,
  0xFF62C37A: 0xFF30D158,
  0xFF70A6F5: 0xFF3D8BFF,
  0xFFED756E: 0xFFFF5A4E,
  0xFFE68AAF: 0xFFFF5E8E,
  0xFF49C7C0: 0xFF2ED3C6,
  0xFFF1944F: 0xFFFF9F0A,
  0xFFA0ACBE: 0xFF98A2B3,
  0xFFAA95E8: 0xFFA48BFF,
  0xFFA9CD63: 0xFFA3E635,
  0xFF5DBEE9: 0xFF38BDF8,
  0xFFE17CC2: 0xFFF472D0,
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
  static List<BoxShadow> get thumb => C.light ? const [BoxShadow(color: Color(0x1F111118), blurRadius: 3, offset: Offset(0, 1))] : const [];

  static List<BoxShadow> card(bool hot) => !C.light
      ? const []
      : hot
          ? const [BoxShadow(color: Color(0x14111118), blurRadius: 2, offset: Offset(0, 1)), BoxShadow(color: Color(0x24111118), blurRadius: 16, offset: Offset(0, 6), spreadRadius: -6)]
          : const [BoxShadow(color: Color(0x12111118), blurRadius: 2, offset: Offset(0, 1)), BoxShadow(color: Color(0x00111118), blurRadius: 16, offset: Offset(0, 6), spreadRadius: -6)];

  static List<BoxShadow> get float => C.light ? const [BoxShadow(color: Color(0x24111118), blurRadius: 24, offset: Offset(0, 8), spreadRadius: -6), BoxShadow(color: Color(0x0F111118), blurRadius: 2, offset: Offset(0, 1))] : const [BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 10), spreadRadius: -6)];
  static List<BoxShadow> get lifted => C.light ? const [BoxShadow(color: Color(0x33111118), blurRadius: 28, offset: Offset(0, 12), spreadRadius: -6), BoxShadow(color: Color(0x14111118), blurRadius: 3, offset: Offset(0, 1))] : const [BoxShadow(color: Color(0x8C000000), blurRadius: 28, offset: Offset(0, 14), spreadRadius: -6)];
  static List<BoxShadow> get modal => C.light ? const [BoxShadow(color: Color(0x38111118), blurRadius: 56, offset: Offset(0, 24), spreadRadius: -10), BoxShadow(color: Color(0x14111118), blurRadius: 4, offset: Offset(0, 1))] : const [BoxShadow(color: Color(0x80000000), blurRadius: 48, offset: Offset(0, 24), spreadRadius: -8)];
}
