import 'package:flutter/material.dart';

import '../../app/lang.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';

enum PaperTone { app, black, sepia, paper }

/// Los colores de la hoja y de las barras del lector.
class ReaderSkin {
  const ReaderSkin({required this.page, required this.ink, required this.title, required this.soft, required this.faint, required this.bar, required this.line, required this.hover, required this.dark});
  final Color page;
  final Color ink;
  final Color title;
  final Color soft;
  final Color faint;
  final Color bar;
  final Color line;
  final Color hover;
  final bool dark;

  static const all = {
    PaperTone.app: ReaderSkin(page: C.s1, ink: Color(0xFFD3D3D8), title: C.text, soft: C.muted, faint: C.faint, bar: C.s3, line: C.active, hover: C.hover, dark: true),
    PaperTone.black: ReaderSkin(page: Color(0xFF000000), ink: Color(0xFFBDBDC3), title: Color(0xFFE6E6EA), soft: Color(0xFF9A9AA1), faint: Color(0xFF85858C), bar: C.onPrimary, line: Color(0x1FFFFFFF), hover: C.active, dark: true),
    PaperTone.sepia: ReaderSkin(page: Color(0xFFF1E6CF), ink: Color(0xFF46382A), title: Color(0xFF33271B), soft: Color(0xFF75624C), faint: Color(0xFF7D6A53), bar: Color(0xFFE8DABD), line: Color(0x2646382A), hover: Color(0x1446382A), dark: false),
    PaperTone.paper: ReaderSkin(page: Color(0xFFFAF9F5), ink: C.s6, title: Color(0xFF141416), soft: Color(0xFF606067), faint: Color(0xFF6E6E75), bar: Color(0xFFEFEDE6), line: Color(0x1F141416), hover: Color(0x0F141416), dark: false),
  };

  double get glaze => dark ? .3 : .42;
}

class ReaderPrefs {
  const ReaderPrefs({this.size = 19, this.font = 'serif', this.air = 1, this.width = 1, this.tone = PaperTone.app, this.scroll = false, this.justify = false});

  factory ReaderPrefs.load() {
    final s = AppState.instance;
    return ReaderPrefs(
      size: s.setting<num>('rdSize', 19).toDouble().clamp(minSize, maxSize),
      font: s.setting<String>('rdFont', 'serif'),
      air: s.setting<int>('rdAir', 1).clamp(0, 2),
      width: s.setting<int>('rdWidth', 1).clamp(0, 2),
      tone: PaperTone.values.asNameMap()[s.setting<String>('rdTone', 'app')] ?? PaperTone.app,
      scroll: s.setting<bool>('rdScroll', false),
      justify: s.setting<bool>('rdJustify', false),
    );
  }

  static const minSize = 14.0, maxSize = 32.0;

  final double size;
  final String font;
  final int air;
  final int width;
  final PaperTone tone;
  final bool scroll;
  final bool justify;

  ReaderSkin get skin => ReaderSkin.all[tone]!;
  double get leading => const [1.42, 1.62, 1.86][air];
  double get measure => size * const [26.0, 33.0, 42.0][width];

  static List<(String, String)> get fonts => [('serif', tr('Book', 'Libro')), ('Inter', 'Inter'), ('Geist', 'Geist'), ('Nunito', 'Nunito')];

  static const _serif = ['Georgia', 'Cambria', 'Liberation Serif', 'DejaVu Serif', 'serif'];

  TextStyle get face => font == 'serif' ? const TextStyle(fontFamily: 'Noto Serif', fontFamilyFallback: _serif) : TextStyle(fontFamily: font, fontFamilyFallback: const ['Inter']);

  ReaderPrefs but({double? size, String? font, int? air, int? width, PaperTone? tone, bool? scroll, bool? justify}) => ReaderPrefs(size: size ?? this.size, font: font ?? this.font, air: air ?? this.air, width: width ?? this.width, tone: tone ?? this.tone, scroll: scroll ?? this.scroll, justify: justify ?? this.justify);

  void save() {
    final s = AppState.instance;
    s.setSettingQuiet('rdSize', size);
    s.setSettingQuiet('rdFont', font);
    s.setSettingQuiet('rdAir', air);
    s.setSettingQuiet('rdWidth', width);
    s.setSettingQuiet('rdTone', tone.name);
    s.setSettingQuiet('rdScroll', scroll);
    s.setSettingQuiet('rdJustify', justify);
  }
}
