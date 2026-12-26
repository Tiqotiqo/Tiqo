import 'package:flutter/material.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../logic/note_inks.dart';
import '../kit.dart';
import 'ink_stroke.dart';
import 'note_paint.dart';

String inkName(int i) => [tr('Brick', 'Teja'), tr('Ochre', 'Ocre'), tr('Sage', 'Salvia'), tr('Blue', 'Azul'), tr('Plum', 'Ciruela'), tr('Grey', 'Gris')][i];

class InkSwatch extends StatelessWidget {
  const InkSwatch(this.i, {super.key, required this.back, required this.onTap, this.size = 30});
  final int i;
  final bool back;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: back ? tr('${inkName(i)} background', 'Fondo ${inkName(i).toLowerCase()}') : tr('${inkName(i)} text', 'Letra ${inkName(i).toLowerCase()}'),
        child: Hover(
          onTap: onTap,
          r: R.sm,
          builder: (_) => SizedBox.square(
            dimension: size,
            child: Center(
              child: ExcludeSemantics(
                child: back ? InkDab(textInks[i], seed: i * 5 + 3) : Text('A', style: TextStyle(fontSize: Fs.lg, height: 1.1, fontWeight: FontWeight.w600, color: inkOn(textInks[i]))),
              ),
            ),
          ),
        ),
      );
}

class MarkerSwatch extends StatelessWidget {
  const MarkerSwatch({super.key, required this.onTap, this.size = 30});
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tr('Highlight (Ctrl Shift H)', 'Subrayar (Ctrl Mayús H)'),
        child: Semantics(
          button: true,
          child: Hover(onTap: onTap, r: R.sm, builder: (_) => SizedBox.square(dimension: size, child: Center(child: ExcludeSemantics(child: InkDab(plainInk, seed: 41))))),
        ),
      );
}

class InkBar extends StatelessWidget {
  const InkBar({super.key, required this.onWrap, required this.onInk, this.onSpeak});
  final ValueChanged<String> onWrap;
  final void Function(Color? color, Color? back) onInk;
  final VoidCallback? onSpeak;

  static const width = 256.0, height = 114.0;

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData i, String tip, VoidCallback f) => IconBtn(i, tip: tip, size: 30, iconSize: 17, color: C.text2, onTap: f);
    return TextFieldTapRegion(
      child: ExcludeFocus(
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            width: width,
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 6),
            decoration: BoxDecoration(color: C.s5, borderRadius: BorderRadius.circular(R.md), border: Border.all(color: C.line), boxShadow: Sh.float),
            child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                btn(SolarIconsOutline.textBold, tr('Bold (Ctrl B)', 'Negrita (Ctrl B)'), () => onWrap('**')),
                btn(SolarIconsOutline.textItalic, tr('Italic (Ctrl I)', 'Cursiva (Ctrl I)'), () => onWrap('*')),
                btn(SolarIconsOutline.textCross, tr('Strikethrough', 'Tachado'), () => onWrap('~~')),
                btn(Ic.code, tr('Code (Ctrl E)', 'Código (Ctrl E)'), () => onWrap('`')),
                btn(Ic.link, tr('Link to a note', 'Enlazar una nota'), () => onWrap('[[')),
                btn(Ic.eye, tr('Hide to review', 'Tapar para repasar'), () => onWrap('{{')),
                onSpeak != null ? btn(Ic.volume2, tr('Read aloud', 'Leer en voz alta'), onSpeak!) : btn(Ic.sigma, tr('Formula (LaTeX)', 'Fórmula (LaTeX)'), () => onWrap('\$')),
              ]),
              for (final back in [false, true])
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  for (var i = 0; i < textInks.length; i++) InkSwatch(i, back: back, onTap: () => onInk(back ? null : textInks[i], back ? textInks[i] : null)),
                  if (back) MarkerSwatch(onTap: () => onWrap('==')) else btn(SolarIconsOutline.eraser, tr('No color', 'Sin color'), () => onInk(null, null)),
                ]),
            ]),
          ),
        ),
      ),
    );
  }
}
