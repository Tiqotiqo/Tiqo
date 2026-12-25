import 'package:flutter/material.dart';

import '../../app/lang.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';

enum PaperTone { app, paper, sepia, night, black }

String toneName(PaperTone t) => switch (t) {
      PaperTone.app => tr('Auto', 'Auto'),
      PaperTone.paper => tr('Light', 'Claro'),
      PaperTone.sepia => tr('Sepia', 'Sepia'),
      PaperTone.night => tr('Night', 'Noche'),
      PaperTone.black => tr('Black', 'Negro'),
    };

class ReaderSkin {
  const ReaderSkin({required this.page, required this.ink, required this.title, required this.soft, required this.faint, required this.bar, required this.line, required this.hover, required this.dark, required this.lit});
  final Color page;
  final Color ink;
  final Color title;
  final Color soft;
  final Color faint;
  final Color bar;
  final Color line;
  final Color hover;
  final bool dark;

  final Color lit;

  static const _white = ReaderSkin(page: Color(0xFFFFFFFF), ink: Color(0xFF232326), title: Color(0xFF101012), soft: Color(0xFF5A5A61), faint: Color(0xFF6C6C74), bar: Color(0xFFF7F7F8), line: Color(0x1A101012), hover: Color(0x0F101012), dark: false, lit: Color(0xFFFBF6EA));

  static ReaderSkin of(PaperTone t) => switch (t) {
        PaperTone.app => C.light ? _white : ReaderSkin(page: C.s1, ink: const Color(0xFFD3D3D8), title: C.text, soft: C.muted, faint: C.faint, bar: C.s3, line: C.active, hover: C.hover, dark: true, lit: const Color(0xFF4A453D)),
        PaperTone.paper => _white,
        PaperTone.sepia => const ReaderSkin(page: Color(0xFFF4E9D3), ink: Color(0xFF43362A), title: Color(0xFF2F241A), soft: Color(0xFF66553F), faint: Color(0xFF705E48), bar: Color(0xFFECDFC5), line: Color(0x2443362A), hover: Color(0x1443362A), dark: false, lit: Color(0xFFF3E4C6)),
        PaperTone.night => const ReaderSkin(page: Color(0xFF1D1B19), ink: Color(0xFFCDC5B8), title: Color(0xFFEEE7DB), soft: Color(0xFFA79F92), faint: Color(0xFF938B7F), bar: Color(0xFF282522), line: Color(0x1FEEE7DB), hover: Color(0x14EEE7DB), dark: true, lit: Color(0xFF524A3F)),
        PaperTone.black => const ReaderSkin(page: Color(0xFF000000), ink: Color(0xFFBDBDC3), title: Color(0xFFE6E6EA), soft: Color(0xFF9A9AA1), faint: Color(0xFF85858C), bar: Dk.onPrimary, line: Color(0x1FFFFFFF), hover: Dk.active, dark: true, lit: Color(0xFF3E3A34)),
      };
}

class ReaderPrefs {
  const ReaderPrefs({this.size = 19, this.font = 'serif', this.air = 1, this.width = 1, this.tone = PaperTone.app, this.scroll = false, this.curl = true, this.justify = false, this.ruler = false, this.dim = 0, this.rtl = false, this.strip = 1});

  factory ReaderPrefs.load() {
    final s = AppState.instance;
    return ReaderPrefs(
      size: s.setting<num>('rdSize', 19).toDouble().clamp(minSize, maxSize),
      font: s.setting<String>('rdFont', 'serif'),
      air: s.setting<int>('rdAir', 1).clamp(0, 2),
      width: s.setting<int>('rdWidth', 1).clamp(0, 2),
      tone: PaperTone.values.asNameMap()[s.setting<String>('rdTone', 'app')] ?? PaperTone.app,
      scroll: s.setting<bool>('rdScroll', false),
      curl: s.setting<bool>('rdCurl', true),
      justify: s.setting<bool>('rdJustify', false),
      ruler: s.setting<bool>('rdRuler', false),
      dim: s.setting<num>('rdDim', 0).toDouble().clamp(0, maxDim),
      strip: s.setting<num>('rdStrip', 1).toDouble().clamp(minStrip, 1),
    );
  }

  factory ReaderPrefs.of(Book b, {bool rtl = false, bool strips = false}) {
    final p = ReaderPrefs.load();
    return p.but(scroll: b.view.isEmpty ? p.scroll || strips : b.view == 'scroll', rtl: b.way.isEmpty ? rtl : b.way == 'rtl');
  }

  void keep(Book b, ReaderPrefs was) {
    but(scroll: ReaderPrefs.load().scroll).save();
    if (scroll != was.scroll) b.view = scroll ? 'scroll' : 'book';
    if (rtl != was.rtl) b.way = rtl ? 'rtl' : 'ltr';
  }

  static const minSize = 14.0, maxSize = 32.0, maxDim = .7, minStrip = .3;

  final double size;
  final String font;
  final int air;
  final int width;
  final PaperTone tone;
  final bool scroll;

  final bool curl;
  final bool justify;
  final bool ruler;

  final double dim;

  final bool rtl;

  final double strip;

  ReaderSkin get skin => ReaderSkin.of(tone);

  bool opensInTwo(Size box) => !scroll && box.width >= 1000 && box.height >= 480;

  double get leading => const [1.42, 1.62, 1.86][air];
  double get measure => size * const [26.0, 33.0, 42.0][width];

  static List<(String, String)> get fonts => [('serif', tr('Book', 'Libro')), ('Inter', 'Inter'), ('Geist', 'Geist'), ('Nunito', 'Nunito')];

  static const _serif = ['Georgia', 'Cambria', 'Liberation Serif', 'DejaVu Serif', 'serif'];

  TextStyle get face => font == 'serif' ? const TextStyle(fontFamily: 'Noto Serif', fontFamilyFallback: _serif) : TextStyle(fontFamily: font, fontFamilyFallback: const ['Inter']);

  ReaderPrefs but({double? size, String? font, int? air, int? width, PaperTone? tone, bool? scroll, bool? curl, bool? justify, bool? ruler, double? dim, bool? rtl, double? strip}) => ReaderPrefs(size: size ?? this.size, font: font ?? this.font, air: air ?? this.air, width: width ?? this.width, tone: tone ?? this.tone, scroll: scroll ?? this.scroll, curl: curl ?? this.curl, justify: justify ?? this.justify, ruler: ruler ?? this.ruler, dim: dim ?? this.dim, rtl: rtl ?? this.rtl, strip: strip ?? this.strip);

  void save() {
    final s = AppState.instance;
    s.setSettingQuiet('rdSize', size);
    s.setSettingQuiet('rdFont', font);
    s.setSettingQuiet('rdAir', air);
    s.setSettingQuiet('rdWidth', width);
    s.setSettingQuiet('rdTone', tone.name);
    s.setSettingQuiet('rdScroll', scroll);
    s.setSettingQuiet('rdCurl', curl);
    s.setSettingQuiet('rdJustify', justify);
    s.setSettingQuiet('rdRuler', ruler);
    s.setSettingQuiet('rdDim', dim);
    s.setSettingQuiet('rdStrip', strip);
  }
}
