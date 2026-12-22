import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/icons.dart';
import '../app/theme.dart';
import 'common.dart';
import 'kit.dart';
import '../app/lang.dart';

String hexOf(int argb) => '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

int? parseHex(String raw) {
  var t = raw.trim().replaceAll('#', '').replaceAll('0x', '');
  if (t.length == 3) t = t.split('').map((c) => '$c$c').join();
  if (t.length == 8) t = t.substring(2);
  if (t.length != 6) return null;
  final v = int.tryParse(t, radix: 16);
  return v == null ? null : 0xFF000000 | v;
}

const rainbow = SweepGradient(colors: [
  Color(0xFFE8A898),
  Color(0xFFE2C98F),
  Color(0xFFC3CEB2),
  Color(0xFF9FD4C8),
  Color(0xFFA8B4F5),
  Color(0xFFC9A8F0),
  Color(0xFFE8A898),
]);

class CustomColorDot extends StatelessWidget {
  const CustomColorDot({super.key, required this.value, required this.selected, required this.onChanged, this.size = 26});
  final int value;
  final bool selected;
  final ValueChanged<int> onChanged;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tr('Choose another color', 'Elegir otro color'),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Pressable(
            onTap: () async {
              final v = await pickColorSq(context, value);
              if (v != null) onChanged(v);
            },
            child: AnimatedContainer(
              duration: Mo.fast,
              width: size + 6,
              height: size + 6,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: selected ? C.text2 : Colors.transparent, width: 1.5)),
              child: DecoratedBox(
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: selected ? null : rainbow, color: selected ? Color(value) : null),
                child: selected
                    ? Icon(Ic.mCheckRounded, size: size * .5, color: onAccent(Color(value)))
                    : Center(
                        child: Container(
                          width: size * .42,
                          height: size * .42,
                          decoration: const BoxDecoration(color: Color(0xFF1B1B1B), shape: BoxShape.circle),
                          child: Icon(Ic.plus, size: size * .3, color: C.text),
                        ),
                      ),
              ),
            ),
          ),
        ),
      );
}

Future<int?> pickColorSq(BuildContext context, int initial) => showSqDialog<int>(
      context,
      width: 340,
      builder: (ctx) => _ColorPicker(initial: initial),
    );

class _ColorPicker extends StatefulWidget {
  const _ColorPicker({required this.initial});
  final int initial;

  @override
  State<_ColorPicker> createState() => _ColorPickerState();
}

class _ColorPickerState extends State<_ColorPicker> {
  late HSVColor _c = HSVColor.fromColor(Color(widget.initial));
  late final _hex = TextEditingController(text: hexOf(widget.initial));
  bool _bad = false;

  int get _argb => _c.toColor().toARGB32();

  void _set(HSVColor c, {bool fromHex = false}) {
    setState(() {
      _c = c;
      _bad = false;
      if (!fromHex) _hex.text = hexOf(_argb);
    });
  }

  void _typed(String v) {
    final p = parseHex(v);
    if (p == null) {
      setState(() => _bad = v.trim().isNotEmpty);
      return;
    }
    _set(HSVColor.fromColor(Color(p)), fromHex: true);
  }

  Future<void> _paste() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    final p = parseHex(d?.text ?? '');
    if (p == null) {
      if (mounted) toast(context, tr('There\'s no color on the clipboard (#RRGGBB)', 'En el portapapeles no hay un color (#RRGGBB)'));
      return;
    }
    _set(HSVColor.fromColor(Color(p)));
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const h = 180.0;
    return Padding(
      padding: const EdgeInsets.all(Sp.xl),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Choose a color', 'Elige un color'), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
        const SizedBox(height: Sp.lg),
        LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth;
          void at(Offset p) => _set(_c.withSaturation((p.dx / w).clamp(0.0, 1.0)).withValue(1 - (p.dy / h).clamp(0.0, 1.0)));
          return GestureDetector(
            onPanDown: (d) => at(d.localPosition),
            onPanUpdate: (d) => at(d.localPosition),
            child: SizedBox(
                width: w,
                height: h,
                child: Stack(clipBehavior: Clip.none, children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(R.md),
                      child: Stack(fit: StackFit.expand, children: [
                        ColoredBox(color: HSVColor.fromAHSV(1, _c.hue, 1, 1).toColor()),
                        const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.white, Color(0x00FFFFFF)]))),
                        const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black]))),
                      ]),
                    ),
                  ),
                  Positioned(
                    left: _c.saturation * w - 9,
                    top: (1 - _c.value) * h - 9,
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _c.toColor(),
                        border: Border.all(color: Colors.white, width: 2.5),
                        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 6)],
                      ),
                    ),
                  ),
                ]),
              ),
          );
        }),
        const SizedBox(height: Sp.md),
        LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth;
          void at(double x) => _set(_c.withHue((x / w).clamp(0.0, 1.0) * 359.9));
          return GestureDetector(
            onPanDown: (d) => at(d.localPosition.dx),
            onPanUpdate: (d) => at(d.localPosition.dx),
            child: SizedBox(
              height: 18,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      gradient: LinearGradient(colors: [for (var i = 0; i <= 6; i++) HSVColor.fromAHSV(1, i * 60.0 % 360, 1, 1).toColor()]),
                    ),
                  ),
                ),
                Positioned(
                  left: (_c.hue / 360 * w - 9).clamp(0.0, max(0.0, w - 18)),
                  top: 0,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: HSVColor.fromAHSV(1, _c.hue, 1, 1).toColor(),
                      border: Border.all(color: Colors.white, width: 2.5),
                      boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 6)],
                    ),
                  ),
                ),
              ]),
            ),
          );
        }),
        const SizedBox(height: Sp.lg),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (final q in const [0xFFFF5A4E, 0xFFFF9F0A, 0xFFFFCF33, 0xFF30D158, 0xFF2ED3C6, 0xFF3D8BFF, 0xFFA48BFF, 0xFFF472D0, 0xFF98A2B3, 0xFFECECEC])
            Hover(
              onTap: () => _set(HSVColor.fromColor(Color(q))),
              r: 999,
              scale: .85,
              builder: (h) => Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: Color(q),
                  shape: BoxShape.circle,
                  border: Border.all(color: _argb == q ? Colors.white : Colors.black.withValues(alpha: .25), width: _argb == q ? 2 : 1),
                ),
              ),
            ),
        ]),
        const SizedBox(height: Sp.lg),
        Container(
          height: 44,
          padding: const EdgeInsets.only(left: 6, right: 2),
          decoration: BoxDecoration(color: C.s4, borderRadius: BorderRadius.circular(R.md), border: Border.all(color: _bad ? C.red.withValues(alpha: .6) : C.line)),
          child: Row(children: [
            AnimatedContainer(
              duration: Mo.fast,
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: _c.toColor(), borderRadius: BorderRadius.circular(R.xs)),
            ),
            const SizedBox(width: Sp.sm),
            Expanded(
              child: TextField(
                controller: _hex,
                onChanged: _typed,
                onSubmitted: (_) => Navigator.pop(context, _argb),
                style: const TextStyle(fontFamily: 'GeistMono', fontSize: Fs.md, color: C.text, letterSpacing: .5),
                decoration: const InputDecoration(
                  isCollapsed: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintText: '#RRGGBB',
                  hintStyle: TextStyle(fontFamily: 'GeistMono', fontSize: Fs.md, color: C.faint),
                ),
              ),
            ),
            IconBtn(Ic.clipboard, tip: tr('Paste color', 'Pegar color'), size: 34, iconSize: 15, onTap: _paste),
          ]),
        ),
        AnimatedSize(
          duration: Mo.fast,
          child: _bad
              ? Padding(
                  padding: EdgeInsets.only(top: 6, left: 4),
                  child: Text(tr('Type a color like #E2C98F', 'Escribe un color como #E2C98F'), style: TextStyle(fontSize: Fs.xs, color: C.red)),
                )
              : const SizedBox(width: double.infinity),
        ),
        const SizedBox(height: Sp.xl),
        dialogActions(context, ok: tr('Use color', 'Usar color'), onOk: () => Navigator.pop(context, _argb), onCancel: () => Navigator.pop(context)),
      ]),
    );
  }
}
