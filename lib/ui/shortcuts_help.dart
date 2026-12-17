import 'package:flutter/material.dart';

import 'kit.dart';
import '../app/lang.dart';

final shortcutGroups = <(String, List<(String, String)>)>[
  ('General', [
    ('Ctrl S', tr('Save now', 'Guardar ya')),
    ('Ctrl K', tr('Search and commands', 'Buscar y comandos')),
    ('Ctrl F', tr('Search', 'Buscar')),
    ('Ctrl Z', tr('Undo', 'Deshacer')),
    ('Ctrl Y', tr('Redo', 'Rehacer')),
    ('Ctrl ,', tr('Settings', 'Ajustes')),
    ('Ctrl /', tr('This list of shortcuts', 'Esta lista de atajos')),
    ('Ctrl L', tr('Lock (if there\'s a PIN)', 'Bloquear (si hay PIN)')),
  ]),
  (tr('Create', 'Crear'), [
    ('N', tr('New task', 'Nueva tarea')),
    ('Ctrl N', tr('New task from a field', 'Nueva tarea desde un campo')),
    (tr('Ctrl Shift N', 'Ctrl Mayús N'), tr('New note', 'Nueva nota')),
  ]),
  (tr('Desktop island', 'Isla de escritorio'), [
    (tr('Over', 'Encima'), tr('Hover: the island opens', 'Pasar el ratón: se abre la isla')),
    (tr('Click', 'Clic'), tr('Open it right away', 'Abrirla al momento')),
    (tr('Away', 'Fuera'), tr('Move the mouse away: it folds back', 'Quitar el ratón: se recoge sola')),
    (tr('Type Enter', 'Escribe Intro'), tr('Add task (Tasks tab)', 'Apuntar tarea (pestaña Tareas)')),
    (tr('Click', 'Clic'), tr('On a task: open it in Tiqotiqo', 'En una tarea: abrirla en Tiqotiqo')),
  ]),
  (tr('Window and tabs', 'Ventana y pestañas'), [
    ('Ctrl T', tr('New tab', 'Nueva pestaña')),
    ('Ctrl W', tr('Close tab', 'Cerrar pestaña')),
    ('Ctrl Tab', tr('Next tab', 'Pestaña siguiente')),
    (tr('Ctrl Shift Tab', 'Ctrl Mayús Tab'), tr('Previous tab', 'Pestaña anterior')),
    ('Alt ←', tr('Back', 'Atrás')),
    ('Alt →', tr('Forward', 'Adelante')),
    ('Ctrl \\', tr('Side panel', 'Panel lateral')),
    (tr('Ctrl Shift \\', 'Ctrl Mayús \\'), tr('Split view', 'Vista dividida')),
    ('Ctrl .', tr('Right panel', 'Panel derecho')),
    ('Ctrl J', tr('Tiqo (AI)', 'Tiqo (IA)')),
    ('Ctrl +', tr('Bigger text', 'Texto más grande')),
    ('Ctrl −', tr('Smaller text', 'Texto más pequeño')),
    ('Ctrl 0', tr('Normal text', 'Texto normal')),
  ]),
  (tr('Go to', 'Ir a'), [
    ('Ctrl 1', tr('Today', 'Hoy')),
    ('Ctrl 2', tr('Tomorrow', 'Mañana')),
    ('Ctrl 3', tr('Next 7 days', 'Próximos 7 días')),
    ('Ctrl 4', tr('Calendar', 'Calendario')),
    ('Ctrl 5', tr('Matrix', 'Matriz')),
    ('Ctrl 6', tr('Habits', 'Hábitos')),
    ('Ctrl 7', 'Focus'),
    ('Ctrl 8', tr('Vault', 'Bóveda')),
    ('Ctrl 9', tr('Studies', 'Estudios')),
  ]),
  (tr('Tasks', 'Tareas'), [
    (tr('Ctrl Enter', 'Ctrl Intro'), tr('Complete', 'Completar')),
    (tr('Del', 'Supr'), tr('Selected to trash', 'Elegidas a la papelera')),
    ('Esc', tr('Close or clear the selection', 'Cerrar o quitar la selección')),
    (tr('Space', 'Espacio'), tr('Start or pause Focus', 'Empezar o pausar Focus')),
  ]),
  (tr('Notes', 'Notas'), [
    ('Ctrl B', tr('Bold', 'Negrita')),
    ('Ctrl I', tr('Italic', 'Cursiva')),
    ('Ctrl E', tr('Inline code', 'Código en línea')),
    (tr('Ctrl Shift X', 'Ctrl Mayús X'), tr('Strikethrough', 'Tachado')),
    ('[[', tr('Link another note', 'Enlazar otra nota')),
    ('```', tr('Code block', 'Bloque de código')),
  ]),
];

Future<void> showShortcuts(BuildContext context) => showSqDialog(
      context,
      width: 680,
      scroll: true,
      builder: (ctx) => SqAlert(
        title: tr('Keyboard shortcuts', 'Atajos de teclado'),
        actions: Btn(tr('Close', 'Cerrar'), pill: true, onTap: () => Navigator.pop(ctx)),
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
