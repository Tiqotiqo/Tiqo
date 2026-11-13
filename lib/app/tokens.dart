import 'package:flutter/animation.dart';

abstract final class C {
  static const bg = Color(0xFF161616); // marco
  static const s1 = Color(0xFF1D1D1D); // paneles laterales
  static const s2 = Color(0xFF1B1B1B); // tarjeta de contenido
  static const s3 = Color(0xFF202020); // tarjetas dentro del contenido
  static const s4 = Color(0xFF232323); // campos, filas activas
  static const s5 = Color(0xFF222222); // menús, ventanas modales
  static const s6 = Color(0xFF2A2A2A); // hover sobre s5
  static const s7 = Color(0xFF282828); // botón secundario relleno

  static const text = Color(0xFFECECEC);
  static const text2 = Color(0xFFD4D4D4);
  static const muted = Color(0xFFA3A3A3);
  static const faint = Color(0xFF8A8A8A);
  static const dim = Color(0xFF6F6F6F); // solo iconos de adorno o texto grande
  static const ghost = Color(0xFF4A4A4A); // solo líneas

  static const lineSoft = Color(0x0AFFFFFF);
  static const line = Color(0x12FFFFFF);
  static const lineStrong = Color(0x2EFFFFFF);

  static const hover = Color(0x08FFFFFF);
  static const active = Color(0x0DFFFFFF);

  static const primary = Color(0xFFE1DFE0); // botón principal de la 08
  static const onPrimary = Color(0xFF161616);
  static const amber = Color(0xFFFFCF33);

  static const green = Color(0xFF30D158); // hecho
  static const blue = Color(0xFF3D8BFF); // info
  static const red = Color(0xFFFF5A4E); // vencido, borrar
  static const slate = Color(0xFF98A2B3);
  static const rose = Color(0xFFFF5E8E);
  static const teal = Color(0xFF2ED3C6);
  static const sand = Color(0xFFFF9F0A);

  static const palette = [0xFF3D8BFF, 0xFF98A2B3, 0xFFFF5E8E, 0xFFFF5A4E, 0xFFFF9F0A, 0xFFFFCF33, 0xFF30D158, 0xFF2ED3C6, 0xFFA3A3A3];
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
  static const xs = 12.0;
  static const sm = 13.0;
  static const md = 14.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const x2 = 24.0;
  static const x3 = 32.0;
}

abstract final class R {
  static const xs = 6.0;
  static const sm = 8.0; // controles
  static const md = 12.0; // tarjetas interiores
  static const lg = 16.0; // tarjetas grandes
  static const xl = 20.0; // ventanas
}

abstract final class Mo {
  static const fast = Duration(milliseconds: 150);
  static const base = Duration(milliseconds: 180);
  static const slow = Duration(milliseconds: 240);
  static const panel = Duration(milliseconds: 280);
  static const page = Duration(milliseconds: 220);

  static const ease = Cubic(.25, .1, .25, 1);

  static const settle = Cubic(.22, 1, .36, 1);
}
