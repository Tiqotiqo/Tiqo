library;

import 'package:flutter/material.dart';

import '../rendering/static_canvas_painter.dart' show CanvasPattern;
import 'excalidraw_look.dart';
import 'markdraw_controller.dart';

class ExSegmented<T> extends StatelessWidget {
  const ExSegmented({super.key, required this.items, required this.value, required this.onChanged});
  final List<(T, String)> items;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Container(
        height: 32,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: ExColors.surfaceMid, borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          for (final (v, label) in items)
            Expanded(
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(v),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOut,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: v == value ? ExColors.surfaceHigh : Colors.transparent, borderRadius: BorderRadius.circular(7)),
                    child: Text(label,
                        maxLines: 1,
                        style: TextStyle(fontSize: 12.5, color: v == value ? ExColors.onSurface : ExColors.outline, fontWeight: v == value ? FontWeight.w600 : FontWeight.w400)),
                  ),
                ),
              ),
            ),
        ]),
      );
}

Widget exMenuLabel(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(text, style: TextStyle(fontSize: 12, color: ExColors.outline)),
    );

class ThemeButtons extends StatelessWidget {
  final ThemeMode? currentThemeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;
  final bool dismissOnTap;

  const ThemeButtons({
    super.key,
    this.currentThemeMode,
    this.onThemeModeChanged,
    this.dismissOnTap = true,
  });

  @override
  Widget build(BuildContext context) {
    final current = currentThemeMode ?? ThemeMode.system;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        exMenuLabel('Tema'),
        ExSegmented<ThemeMode>(
          items: const [(ThemeMode.dark, 'Oscuro'), (ThemeMode.light, 'Claro'), (ThemeMode.system, 'Sistema')],
          value: current,
          onChanged: (m) {
            onThemeModeChanged?.call(m);
            if (dismissOnTap) Navigator.of(context).pop();
          },
        ),
      ]),
    );
  }
}

class PatternButtons extends StatelessWidget {
  const PatternButtons({super.key, required this.controller});
  final MarkdrawController controller;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: CanvasPattern.value,
        builder: (context, p, _) => ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final cur = controller.gridSize != null ? 'grid' : p;
            return Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                exMenuLabel('Patrón del fondo'),
                ExSegmented<String>(
                  items: const [('none', 'Nada'), ('dots', 'Puntos'), ('lines', 'Líneas'), ('grid', 'Cuadrícula')],
                  value: cur,
                  onChanged: (v) {
                    if (v == 'grid') {
                      if (controller.gridSize == null) controller.toggleGrid();
                      return;
                    }
                    if (controller.gridSize != null) controller.toggleGrid();
                    CanvasPattern.value.value = v;
                  },
                ),
              ]),
            );
          },
        ),
      );
}
