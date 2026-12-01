import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/sidebar.dart';
import '../../app/theme.dart';
import '../../app/wallpaper.dart';
import '../../data/app_state.dart';
import '../common.dart';
import '../../app/icons.dart';

final Map<int, Future<ui.Image?>> _thumbs = {};

class _SkyThumb extends StatelessWidget {
  const _SkyThumb(this.kind);
  final int kind;

  @override
  Widget build(BuildContext context) {
    final f = _thumbs.putIfAbsent(kind, () => Wallpaper.instance.renderSky(kind, const Size(320, 200)));
    return FutureBuilder<ui.Image?>(
      future: f,
      builder: (_, snap) => snap.data == null ? const SizedBox.expand() : RawImage(image: snap.data, fit: BoxFit.cover),
    );
  }
}

class PersonalizeSection extends StatelessWidget {
  const PersonalizeSection({super.key});

  Future<void> _pick(BuildContext context) async {
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
      final bytes = r?.files.single.bytes;
      if (bytes == null) return;
      final ok = await Wallpaper.instance.setCustom(bytes);
      if (!ok && context.mounted) toast(context, 'No se pudo abrir esa imagen');
    } catch (e) {
      if (context.mounted) toast(context, 'No se pudo abrir: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = context.watch<Wallpaper>();
    final s = context.watch<AppState>();
    final tq = Tq.of(context);

    Widget label(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
          child: Text(t, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w400, letterSpacing: .6, color: tq.muted)),
        );

    Widget tile(String id, String name, Widget preview, VoidCallback onTap) {
      final on = w.kind == id;
      return Pressable(
        onTap: onTap,
        child: Column(children: [
          AnimatedContainer(
            duration: springMs,
            curve: spring,
            width: 118,
            height: 76,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: tq.surface2,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: on ? tq.accent : tq.line, width: on ? 2.5 : 1),
              boxShadow: on ? [BoxShadow(color: tq.accent.withValues(alpha: .35), blurRadius: 16)] : null,
            ),
            child: preview,
          ),
          const SizedBox(height: 6),
          Text(name, style: TextStyle(fontSize: Fs.xs, fontWeight: on ? FontWeight.w400 : FontWeight.w400, color: on ? tq.text : tq.muted)),
        ]),
      );
    }

    Widget iconPreview(IconData i) => Center(child: Icon(i, color: tq.muted, size: 22));

    Widget slider(String name, String key, double value, double min, double max, {int? divisions, String Function(double)? fmt}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(children: [
            SizedBox(width: 130, child: Text(name, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w400))),
            Expanded(
              child: Slider(
                value: value.clamp(min, max),
                min: min,
                max: max,
                divisions: divisions,
                onChanged: (v) => key.startsWith('bd') || key == 'hideTitle' ? w.set(key, v) : s.setSetting(key, v),
              ),
            ),
            SizedBox(
              width: 44,
              child: Text(fmt?.call(value) ?? value.toStringAsFixed(2),
                  textAlign: TextAlign.end, style: TextStyle(fontFamily: 'GeistMono', fontSize: Fs.xs, color: tq.muted)),
            ),
          ]),
        );

    Widget chips<T>(List<(T, String)> items, T value, void Function(T) onTap) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (v, name) in items) Pill(label: name, selected: v == value, color: tq.accent, onTap: () => onTap(v)),
          ]),
        );

    Widget toggle(String name, String? sub, bool v, ValueChanged<bool> onChanged) => SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 18),
          title: Text(name, style: const TextStyle(fontWeight: FontWeight.w400)),
          subtitle: sub == null ? null : Text(sub, style: TextStyle(color: tq.muted, fontSize: Fs.xs)),
          value: v,
          onChanged: onChanged,
        );

    final shown = s.setting<List>('essentials', const ['today', 'upcoming', 'calendar', 'inbox', 'habits', 'focus']).cast<String>();

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!Wallpaper.darkOnly) ...[
      label('DISEÑO'),
      chips<String>(const [('studio', 'Estudio'), ('glass', 'Invisible')], s.setting('layout', 'studio'),
          (v) => s.setSetting('layout', v)),
      label('FONDO'),
      SizedBox(
        height: 106,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
          tile('solid', 'Oscuro', Container(
            color: const Color(0xFF1C1C1C),
            child: Row(children: [
              Container(width: 18, color: Colors.black),
              const SizedBox(width: 6),
              Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(3))),
                const SizedBox(height: 6),
                Container(width: 60, height: 4, decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(3))),
                const SizedBox(height: 4),
                Container(width: 50, height: 4, decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(3))),
              ])),
            ]),
          ), () => w.setKind('solid')),
          const SizedBox(width: 10),
          if (systemGlassSupported && w.desktopPath != null) ...[
            tile('desktop', 'Invisible', Stack(fit: StackFit.expand, children: [
              iconPreview(Ic.appWindow),
              Positioned(left: 8, bottom: 6, child: Text('tu escritorio', style: TextStyle(fontSize: Fs.micro, color: tq.muted))),
            ]), () => w.setKind('desktop')),
            const SizedBox(width: 10),
          ],
          for (final k in skies) ...[
            tile(k.id, k.name, _SkyThumb(k.sky), () => w.setKind(k.id)),
            const SizedBox(width: 10),
          ],
          tile('custom', 'Tu imagen', iconPreview(Ic.imagePlus), () => _pick(context)),
          const SizedBox(width: 10),
          if (systemGlassSupported) ...[
            tile('acrylic', 'Cristal real', iconPreview(Ic.layers), () => w.setKind('acrylic')),
            const SizedBox(width: 10),
          ],
        ]),
      ),
      if (w.hasImage) ...[
        label('TEXTURA'),
        chips<int>([for (var i = 0; i < textureNames.length; i++) (i, textureNames[i])], w.texture, (v) => w.set('bdTexture:${w.kind}', v)),
        const SizedBox(height: 6),
        if (w.texture != 4) ...[
          slider('Tamaño', 'bdCell:${w.kind}', w.cell, 2, 14, divisions: 12, fmt: (v) => '${v.round()} px'),
          slider('Grosor', 'bdDot', w.dot, .3, 1),
          slider('Intensidad', 'bdMix', w.mix, 0, 1),
          toggle('Textura en todo el fondo', 'También detrás de la barra lateral', w.rootTexture, (v) => w.set('bdRootTexture', v)),
        ],
        label('LUZ'),
        slider('Oscurecer fondo', 'bdBackDim', w.rawBackDim, 0, .8),
        slider('Oscurecer paneles', 'bdPanelDim', w.rawPanelDim, 0, .9),
        slider('Desenfoque', 'bdBlur', w.blur, 0, 30, fmt: (v) => v.round().toString()),
      ],
      if (w.kind == 'desktop')
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 18),
          leading: const Icon(Ic.refreshCw),
          title: const Text('He cambiado el fondo de Windows'),
          subtitle: Text('Volver a leerlo', style: TextStyle(color: tq.muted)),
          onTap: () => w.refreshDesktop(),
        ),
      ],
      label('COLOR'),
      if (w.active) toggle('Color del fondo (camaleón)', 'El acento sale de tu fondo', w.useAutoAccent, (v) => w.set('accentAuto', v)),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
        child: Opacity(
          opacity: w.active && w.useAutoAccent ? .4 : 1,
          child: ColorDots(
            value: s.accent.toARGB32(),
            colors: accents,
            onChanged: (c) {
              s.setSetting('accent', c);
              if (w.useAutoAccent) w.set('accentAuto', false);
            },
          ),
        ),
      ),
      label('BARRA LATERAL'),
      chips<String>(const [('left', 'Izquierda'), ('right', 'Derecha')], s.setting('sideSide', 'left'), (v) => s.setSetting('sideSide', v)),
      const SizedBox(height: 6),
      slider('Ancho', 'sideWidth', s.setting('sideWidth', 264.0), 210, 340, divisions: 13, fmt: (v) => v.round().toString()),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Row(children: [
          const SizedBox(width: 130, child: Text('Columnas', style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w400))),
          for (final n in [2, 3, 4])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Pill(label: '$n', selected: s.setting('essCols', 3) == n, color: tq.accent, onTap: () => s.setSetting('essCols', n)),
            ),
        ]),
      ),
      const SizedBox(height: 10),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in allEssentials)
            Pill(
              icon: e.icon,
              label: e.label,
              selected: shown.contains(e.id),
              color: tq.accent,
              onTap: () {
                final next = [...shown];
                next.contains(e.id) ? next.remove(e.id) : next.add(e.id);
                s.setSetting('essentials', next);
              },
            ),
        ]),
      ),
      toggle('Contadores', null, s.setting('sideCounts', true), (v) => s.setSetting('sideCounts', v)),
      if (systemGlassSupported) toggle('Ocultar barra de título de Windows', 'Botones propios arriba a la izquierda', w.hideTitle, (v) => w.set('hideTitle', v)),
      label('TEXTO'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Row(children: [
          for (final (f, name) in const [('Nunito', 'Nunito'), ('Inter', 'Inter'), ('GeistMono', 'Geist Mono')])
            Expanded(
              child: Pressable(
                onTap: () => s.setSetting('font', f),
                child: AnimatedContainer(
                  duration: springMs,
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: appFont == f ? tq.accent.withValues(alpha: .16) : tq.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: appFont == f ? tq.accent : tq.line),
                  ),
                  child: Column(children: [
                    Text('Aa', style: TextStyle(fontFamily: f, fontSize: Fs.x2, fontWeight: FontWeight.w600)),
                    Text(name, style: TextStyle(fontFamily: f, fontSize: Fs.xs, color: tq.muted, fontWeight: FontWeight.w400)),
                  ]),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 6),
      slider('Tamaño de texto', 'textScale', textScale, .85, 1.3, divisions: 9, fmt: (v) => '${(v * 100).round()}%'),
      label('FORMA'),
      slider('Esquinas', 'cornerRadius', s.setting('cornerRadius', 20.0), 6, 30, divisions: 12, fmt: (v) => v.round().toString()),
      const SizedBox(height: 10),
    ]);
  }
}
