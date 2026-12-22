import 'package:flutter/services.dart';

import 'lang.dart';
import 'nav.dart';

class KeyGroup {
  const KeyGroup(this.id, this.title, this.rows, {this.dests = const {}});
  final String id;
  final String title;

  /// Teclas (separadas por espacios) y qué hacen.
  final List<(String, String)> rows;

  /// Pantallas donde estas teclas funcionan. Vacío: en todas.
  final Set<Dest> dests;
}

/// G y una letra lleva a cualquier sección, también a las que no caben en Ctrl 1-9.
const goKeys = <Dest, LogicalKeyboardKey>{
  Dest.home: LogicalKeyboardKey.keyH,
  Dest.today: LogicalKeyboardKey.keyT,
  Dest.upcoming: LogicalKeyboardKey.keyU,
  Dest.calendar: LogicalKeyboardKey.keyC,
  Dest.tasks: LogicalKeyboardKey.keyA,
  Dest.notes: LogicalKeyboardKey.keyV,
  Dest.canvas: LogicalKeyboardKey.keyK,
  Dest.board: LogicalKeyboardKey.keyB,
  Dest.study: LogicalKeyboardKey.keyE,
  Dest.files: LogicalKeyboardKey.keyR,
  Dest.library: LogicalKeyboardKey.keyL,
  Dest.data: LogicalKeyboardKey.keyD,
  Dest.habits: LogicalKeyboardKey.keyI,
  Dest.focus: LogicalKeyboardKey.keyF,
  Dest.matrix: LogicalKeyboardKey.keyM,
  Dest.countdowns: LogicalKeyboardKey.keyW,
  Dest.stats: LogicalKeyboardKey.keyO,
  Dest.settings: LogicalKeyboardKey.keyS,
};

String goLetter(Dest d) => goKeys[d]?.keyLabel ?? '';

/// Atajo corto de una sección, para rótulos y menús.
String? destKeys(Dest d) => switch (d) {
      Dest.today => 'Ctrl 1',
      Dest.calendar => 'Ctrl 4',
      Dest.matrix => 'Ctrl 5',
      Dest.habits => 'Ctrl 6',
      Dest.focus => 'Ctrl 7',
      Dest.notes => 'Ctrl 8',
      Dest.study => 'Ctrl 9',
      Dest.settings => 'Ctrl ,',
      _ => goKeys.containsKey(d) ? 'G ${goLetter(d)}' : null,
    };

final _enter = tr('Enter', 'Intro');
final _del = tr('Del', 'Supr');
final _space = tr('Space', 'Espacio');
final _shift = tr('Shift', 'Mayús');

final keyGroups = <KeyGroup>[
  KeyGroup('tasks', tr('Tasks', 'Tareas'), [
    ('J K', tr('Next and previous', 'Siguiente y anterior')),
    (_enter, tr('Open', 'Abrir')),
    ('X', tr('Complete', 'Completar')),
    ('E', tr('Edit the title', 'Editar el título')),
    ('D', tr('Change the date', 'Cambiar la fecha')),
    ('1 2 3 4', tr('Priority: high to none', 'Prioridad: de alta a ninguna')),
    (_del, tr('To the trash', 'A la papelera')),
    ('Ctrl $_enter', tr('Complete the open or selected ones', 'Completar la abierta o las elegidas')),
    ('Esc', tr('Close or clear the selection', 'Cerrar o quitar la selección')),
  ], dests: {Dest.tasks, Dest.today, Dest.upcoming, Dest.home, Dest.matrix}),
  KeyGroup('study', tr('Flashcard review', 'Repaso de tarjetas'), [
    (_space, tr('Turn the card', 'Girar la tarjeta')),
    ('1 2 3 4', tr('How well you knew it', 'Cómo de bien la sabías')),
    ('Z', tr('Undo the last answer', 'Deshacer la última respuesta')),
    ('Esc', tr('Leave the review', 'Salir del repaso')),
  ], dests: {Dest.study}),
  KeyGroup('notes', tr('Notes', 'Notas'), [
    ('/', tr('Insert blocks', 'Insertar bloques')),
    ('[[', tr('Link another note', 'Enlazar otra nota')),
    ('Ctrl B', tr('Bold', 'Negrita')),
    ('Ctrl I', tr('Italic', 'Cursiva')),
    ('Ctrl E', tr('Inline code', 'Código en línea')),
    ('Ctrl $_shift X', tr('Strikethrough', 'Tachado')),
    ('```', tr('Code block', 'Bloque de código')),
  ], dests: {Dest.notes}),
  KeyGroup('focus', 'Focus', [
    (_space, tr('Start or pause', 'Empezar o pausar')),
    ('Esc', tr('Leave full screen', 'Salir de pantalla completa')),
  ], dests: {Dest.focus}),
  KeyGroup('board', tr('Canvas', 'Tablero'), [
    ('Ctrl A', tr('Select everything', 'Elegir todo')),
    ('Ctrl D', tr('Duplicate', 'Duplicar')),
    (_del, tr('Delete', 'Borrar')),
    ('Ctrl 0', tr('Fit to the window', 'Ajustar a la ventana')),
    ('Esc', tr('Clear the selection or go back', 'Quitar la selección o volver')),
  ], dests: {Dest.board}),
  KeyGroup('files', tr('Files', 'Archivos'), [
    ('Ctrl F', tr('Search the document', 'Buscar en el documento')),
    (_del, tr('Delete the selected ones', 'Borrar los elegidos')),
  ], dests: {Dest.files}),
  KeyGroup('general', 'General', [
    ('Ctrl K', tr('Search and commands', 'Buscar y comandos')),
    ('Ctrl Z', tr('Undo', 'Deshacer')),
    ('Ctrl Y', tr('Redo', 'Rehacer')),
    ('Ctrl S', tr('Save now', 'Guardar ya')),
    ('Ctrl ,', tr('Settings', 'Ajustes')),
    ('F1', tr('This list of shortcuts', 'Esta lista de atajos')),
    ('Ctrl L', tr('Lock (if there\'s a PIN)', 'Bloquear (si hay PIN)')),
  ]),
  KeyGroup('create', tr('Create', 'Crear'), [
    ('N', tr('New task', 'Nueva tarea')),
    ('Ctrl N', tr('New task from a field', 'Nueva tarea desde un campo')),
    ('Ctrl $_shift N', tr('New note', 'Nueva nota')),
  ]),
  KeyGroup('go', tr('Go to', 'Ir a'), [
    ('G', tr('Then a letter: any section', 'Y luego una letra: cualquier sección')),
    ('Ctrl 1', tr('Today', 'Hoy')),
    ('Ctrl 2', tr('Tomorrow', 'Mañana')),
    ('Ctrl 3', tr('Next 7 days', 'Próximos 7 días')),
    ('Ctrl 4', tr('Calendar', 'Calendario')),
    ('Ctrl 5', tr('Matrix', 'Matriz')),
    ('Ctrl 6', tr('Habits', 'Hábitos')),
    ('Ctrl 7', 'Focus'),
    ('Ctrl 8', tr('Vault', 'Bóveda')),
    ('Ctrl 9', tr('Studies', 'Estudios')),
    ('Alt ←', tr('Back', 'Atrás')),
    ('Alt →', tr('Forward', 'Adelante')),
  ]),
  KeyGroup('window', tr('Window and tabs', 'Ventana y pestañas'), [
    ('Ctrl T', tr('New tab', 'Nueva pestaña')),
    ('Ctrl W', tr('Close tab', 'Cerrar pestaña')),
    ('Ctrl $_shift T', tr('Reopen the closed tab', 'Reabrir la pestaña cerrada')),
    ('Ctrl Tab', tr('Next tab', 'Pestaña siguiente')),
    ('Ctrl $_shift Tab', tr('Previous tab', 'Pestaña anterior')),
    ('Ctrl \\', tr('Side panel', 'Panel lateral')),
    ('Ctrl .', tr('Right panel', 'Panel derecho')),
    ('Ctrl J', tr('Tiqo (AI)', 'Tiqo (IA)')),
    ('Ctrl +', tr('Bigger text', 'Texto más grande')),
    ('Ctrl −', tr('Smaller text', 'Texto más pequeño')),
    ('Ctrl 0', tr('Normal text', 'Texto normal')),
  ]),
  KeyGroup('split', tr('Split view', 'Vista dividida'), [
    ('Ctrl Alt D', tr('Open or close', 'Abrir o cerrar')),
    ('Ctrl Alt S', tr('Swap sides', 'Cambiar de lado')),
    ('Ctrl Alt 1-9', tr('Your saved layouts', 'Tus vistas guardadas')),
  ]),
  KeyGroup('island', tr('Desktop island', 'Isla de escritorio'), [
    (tr('Over', 'Encima'), tr('The island opens', 'Se abre la isla')),
    (tr('Click', 'Clic'), tr('Open it right away', 'Abrirla al momento')),
    (tr('Away', 'Fuera'), tr('It folds back', 'Se recoge sola')),
    (_enter, tr('Add task (Tasks tab)', 'Apuntar tarea (pestaña Tareas)')),
  ]),
];

/// Los de la pantalla donde estás van primero.
List<KeyGroup> keysFor(Dest d) => [
      for (final g in keyGroups) if (g.dests.contains(d)) g,
      for (final g in keyGroups) if (!g.dests.contains(d)) g,
    ];
