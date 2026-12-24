import 'package:flutter/material.dart';

import '../../app/lang.dart';
import '../../app/native/glass.dart';
import '../../app/theme.dart';
import '../../app/wallpaper.dart';
import '../kit.dart';

class GlassRow extends StatelessWidget {
  const GlassRow({super.key, this.padding = const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: 14)});
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([WindowGlass.supported, Wallpaper.instance]),
        builder: (context, _) {
          if (!WindowGlass.supported.value) return const SizedBox.shrink();
          final text = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(tr('Window', 'Ventana'), style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text, height: 1.3)),
            const SizedBox(height: 2),
            Text(tr('Let your desktop show through, as much as reading allows.', 'Deja ver el escritorio que hay detrás, hasta donde se lee bien.'), style: TextStyle(fontSize: Fs.sm, color: C.faint, height: 1.4)),
          ]);
          final pick = SegTabs<GlassMode>(
            items: [
              (GlassMode.solid, tr('Solid', 'Sólida'), null),
              (GlassMode.soft, tr('Translucent', 'Translúcida'), null),
              (GlassMode.clear, tr('Almost clear', 'Casi transparente'), null),
            ],
            value: WindowGlass.mode,
            onChanged: WindowGlass.set,
          );
          return Padding(
            padding: padding,
            child: LayoutBuilder(
              builder: (context, c) => c.maxWidth >= 560
                  ? Row(children: [Expanded(child: text), const SizedBox(width: Sp.lg), pick])
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [text, const SizedBox(height: Sp.md), pick]),
            ),
          );
        },
      );
}
