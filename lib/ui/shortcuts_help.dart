import 'package:flutter/material.dart';

import 'kit.dart';

const shortcutGroups = <(String, List<(String, String)>)>[
  ('General', [
    ('Ctrl S', 'Guardar ya'),
    ('Ctrl K', 'Buscar y comandos'),
    ('Ctrl F', 'Buscar'),
    ('Ctrl Z', 'Deshacer'),
    ('Ctrl Y', 'Rehacer'),
    ('Ctrl ,', 'Ajustes'),
    ('Ctrl /', 'Esta lista de atajos'),
    ('Ctrl L', 'Bloquear (si hay PIN)'),
  ]),
  ('Crear', [
    ('N', 'Nueva tarea'),
    ('Ctrl N', 'Nueva tarea desde un campo'),
    ('Ctrl Mayús N', 'Nueva nota'),
  ]),
  ('Isla de escritorio', [
    ('Encima', 'Pasar el ratón: se abre la isla'),
    ('Clic', 'Abrirla al momento'),
    ('Fuera', 'Quitar el ratón: se recoge sola'),
    ('Escribe Intro', 'Apuntar tarea (pestaña Tareas)'),
    ('Clic', 'En una tarea: abrirla en Tiqotiqo'),
  ]),
  ('Ventana y pestañas', [
    ('Ctrl T', 'Nueva pestaña'),
    ('Ctrl W', 'Cerrar pestaña'),
    ('Ctrl Tab', 'Pestaña siguiente'),
    ('Ctrl Mayús Tab', 'Pestaña anterior'),
    ('Alt ←', 'Atrás'),
    ('Alt →', 'Adelante'),
    ('Ctrl \\', 'Panel lateral'),
    ('Ctrl .', 'Panel derecho'),
    ('Ctrl J', 'Asistente (IA)'),
    ('Ctrl +', 'Texto más grande'),
    ('Ctrl −', 'Texto más pequeño'),
    ('Ctrl 0', 'Texto normal'),
  ]),
  ('Ir a', [
    ('Ctrl 1', 'Hoy'),
    ('Ctrl 2', 'Mañana'),
    ('Ctrl 3', 'Próximos 7 días'),
    ('Ctrl 4', 'Calendario'),
    ('Ctrl 5', 'Matriz'),
    ('Ctrl 6', 'Hábitos'),
    ('Ctrl 7', 'Focus'),
    ('Ctrl 8', 'Bóveda'),
    ('Ctrl 9', 'Estudios'),
  ]),
  ('Tareas', [
    ('Ctrl Intro', 'Completar'),
    ('Supr', 'Elegidas a la papelera'),
    ('Esc', 'Cerrar o quitar la selección'),
    ('Espacio', 'Empezar o pausar Focus'),
  ]),
  ('Notas', [
    ('Ctrl B', 'Negrita'),
    ('Ctrl I', 'Cursiva'),
    ('Ctrl E', 'Código en línea'),
    ('Ctrl Mayús X', 'Tachado'),
    ('[[', 'Enlazar otra nota'),
    ('```', 'Bloque de código'),
  ]),
];

Future<void> showShortcuts(BuildContext context) => showSqDialog(
      context,
      width: 680,
      scroll: true,
      builder: (ctx) => SqAlert(
        title: 'Atajos de teclado',
        actions: Btn('Cerrar', pill: true, onTap: () => Navigator.pop(ctx)),
        child: LayoutBuilder(builder: (context, box) {
          final two = box.maxWidth > 520;
          Widget group((String, List<(String, String)>) g) => Padding(
                padding: const EdgeInsets.only(bottom: Sp.lg),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(g.$1, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint)),
                  const SizedBox(height: Sp.sm),
                  for (final r in g.$2)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(children: [
                        Expanded(child: Text(r.$2, style: const TextStyle(fontSize: Fs.sm, color: C.text2))),
                        const SizedBox(width: Sp.sm),
                        Wrap(spacing: 3, children: [for (final p in r.$1.split(' ').where((x) => x.isNotEmpty)) Kbd(p)]),
                      ]),
                    ),
                ]),
              );
          if (!two) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final g in shortcutGroups) group(g)]);
          final left = <Widget>[], right = <Widget>[];
          for (var i = 0; i < shortcutGroups.length; i++) {
            (i.isEven ? left : right).add(group(shortcutGroups[i]));
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: left)),
            const SizedBox(width: Sp.xl),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: right)),
          ]);
        }),
      ),
    );
