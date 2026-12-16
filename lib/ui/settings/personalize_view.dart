import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/theme.dart';
import '../../app/wallpaper.dart';
import '../../data/app_state.dart';
import '../kit.dart';
import 'wallpaper_section.dart';
import '../../app/lang.dart';

class PersonalizeView extends StatelessWidget {
  const PersonalizeView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final two = c.maxWidth > 980;
      final settings = Panel(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Theme(
          data: Theme.of(context).copyWith(
            sliderTheme: SliderThemeData(
              trackHeight: 4,
              activeTrackColor: Tq.of(context).accent,
              inactiveTrackColor: Colors.white12,
              thumbColor: Colors.white,
              overlayShape: SliderComponentShape.noOverlay,
            ),
          ),
          child: const PersonalizeSection(),
        ),
      );
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PageHead(title: tr('Customize', 'Personalizar'), sub: tr('Your Tiqotiqo, your way', 'Tu Tiqotiqo, a tu manera'), onMenu: onMenu),
        Expanded(
          child: two
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    flex: 5,
                    child: ListView(padding: const EdgeInsets.fromLTRB(22, 4, 10, 40), children: [settings]),
                  ),
                  const Expanded(
                    flex: 4,
                    child: Padding(padding: EdgeInsets.fromLTRB(10, 4, 22, 22), child: _Preview()),
                  ),
                ])
              : ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 120), children: [
                  const SizedBox(height: 470, child: _Preview()),
                  const SizedBox(height: 14),
                  settings,
                ]),
        ),
      ]);
    });
  }
}

class _Preview extends StatelessWidget {
  const _Preview();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final w = context.watch<Wallpaper>();
    final tq = Tq.of(context);
    final r = s.setting('cornerRadius', 20.0);
    Widget row(String t, bool done, Color tag) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Container(
              width: 20,
              height: 20,
              decoration: sqBox(color: done ? tq.accent : Colors.transparent, r: 6, border: done ? null : Colors.white38, bw: 1.6),
              child: done ? Icon(Ic.check, size: 13, color: onAccent(tq.accent)) : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(t,
                  style: TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: Fs.base,
                      color: done ? kMuted : kText,
                      decoration: done ? TextDecoration.lineThrough : null,
                      decorationColor: kMuted)),
            ),
            Container(width: 8, height: 8, decoration: BoxDecoration(color: tag, shape: BoxShape.circle)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: EdgeInsets.only(left: 4, bottom: 8),
        child: Text(tr('PREVIEW', 'VISTA PREVIA'), style: TextStyle(fontFeatures: const [FontFeature.tabularFigures()], fontSize: Fs.xxs, letterSpacing: 1.4, color: kFaint)),
      ),
      Expanded(
        child: SqClip(
          r: r + 4,
          child: Stack(fit: StackFit.expand, children: [
            const ColoredBox(color: Color(0xFF171717)),
            if (w.hasImage) const Backdrop(textured: true, contentFrame: true),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(tr('Good morning', 'Buenos días'), style: TextStyle(fontFamily: appFont, fontSize: 30, fontWeight: FontWeight.w600, color: kText, letterSpacing: -.8)),
                const SizedBox(height: 4),
                Text(tr('3 tasks · 1 habit · 25 min of Focus', '3 tareas · 1 hábito · 25 min de Focus'), style: TextStyle(fontFamily: appFont, color: kMuted, fontWeight: FontWeight.w500)),
                const SizedBox(height: 16),
                Panel(
                  r: r,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(children: [
                    row(tr('Review topic 4', 'Repasar el tema 4'), false, tagColor('estudio')),
                    row(tr('Call the dentist', 'Llamar al dentista'), false, tagColor('casa')),
                    row(tr('Send the report', 'Enviar el informe'), true, tagColor('trabajo')),
                  ]),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: Panel(
                      r: r,
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        Ring(value: .68, size: 46, stroke: 6, child: Text('68', style: TextStyle(fontFeatures: const [FontFeature.tabularFigures()], fontSize: Fs.xs, color: kText))),
                        const SizedBox(width: 12),
                        Expanded(child: Text(tr('Week', 'Semana'), style: TextStyle(fontWeight: FontWeight.w500, color: kText))),
                      ]),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Btn(tr('Start', 'Empezar'), icon: IcF.play, primary: true),
                ]),
                const Spacer(),
                Ticks(value: .6, n: 30, height: 10),
              ]),
            ),
          ]),
        ),
      ),
    ]);
  }
}
