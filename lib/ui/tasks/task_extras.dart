import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../logic/reminders.dart';
import '../common.dart';
import '../kit.dart' show Btn;
import '../files/files_view.dart' show openBytes, fmtSize;

String taskLink(Task t) => 'tiqo://task/${t.id}';

Task? resolveTaskLink(String text) {
  final m = RegExp(r'tiqo://task/([0-9a-fA-F-]{8,})').firstMatch(text);
  final id = m?[1] ?? text.trim();
  return AppState.instance.tasks[id];
}

const reminderChoices = [0, 5, 10, 15, 30, 60, 120, 1440, 2880, 10080];

Future<int?> pickReminder(BuildContext context, {required bool allDay}) async {
  final custom = TextEditingController();
  return showDialog<int>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('Añadir recordatorio'),
      children: [
        for (final m in reminderChoices) SimpleDialogOption(onPressed: () => Navigator.pop(ctx, m), child: Text(describeReminder(m, allDay: allDay))),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
          child: TextField(
            controller: custom,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(hintText: 'Otro: minutos antes', isDense: true),
            onSubmitted: (v) => Navigator.pop(ctx, int.tryParse(v.trim())),
          ),
        ),
      ],
    ),
  );
}

List<Widget> taskExtraPills(BuildContext context, Task task) {
  final s = AppState.instance;
  final tq = Tq.of(context);
  final habit = task.habitId == null ? null : s.habits[task.habitId];
  return [
    Pill(
      icon: Ic.calendarPlus,
      label: task.start == null ? 'Inicio' : 'Desde ${DateFormat('d MMM', 'es').format(task.start!)}',
      selected: task.start != null,
      color: tq.accent,
      onTap: () async {
        if (task.start != null) {
          final clear = await showMenu<String>(
            context: context,
            position: const RelativeRect.fromLTRB(200, 260, 200, 0),
            items: const [PopupMenuItem(value: 'edit', child: Text('Cambiar inicio')), PopupMenuItem(value: 'clear', child: Text('Quitar inicio'))],
          );
          if (clear == 'clear') {
            s.update(task, (t) => t.start = null);
            return;
          }
          if (clear != 'edit') return;
        }
        if (!context.mounted) return;
        final d = await showDatePicker(
          context: context,
          firstDate: DateTime(2000),
          lastDate: DateTime(2100),
          initialDate: task.start ?? task.due ?? DateTime.now(),
        );
        if (d == null) return;
        s.update(task, (t) {
          t.start = d;
          if (t.due != null && t.due!.isBefore(d)) t.due = d;
          t.due ??= d;
        }, label: 'Fecha de inicio');
      },
    ),
    if (task.due != null)
      for (final m in task.reminders)
        Pill(
          icon: Ic.bell,
          label: describeReminder(m, allDay: !task.hasTime),
          selected: true,
          color: tq.accent,
          onTap: () => s.update(task, (t) => t.reminders = [...t.reminders]..remove(m), label: 'Quitar recordatorio'),
        ),
    if (task.due != null)
      Pill(
        icon: Ic.bell,
        label: task.reminders.isEmpty ? 'Recordatorio' : '+',
        onTap: () async {
          final m = await pickReminder(context, allDay: !task.hasTime);
          if (m != null && m >= 0 && !task.reminders.contains(m)) {
            s.update(task, (t) => t.reminders = [...t.reminders, m]..sort(), label: 'Recordatorio');
          }
        },
      ),
    Pill(
      icon: Ic.flame,
      label: habit?.name ?? 'Hábito',
      selected: habit != null,
      color: habit?.colorValue,
      onTap: () async {
        final hs = s.activeHabits;
        final r = await showDialog<String>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: const Text('Suma a un hábito al completarla'),
            children: [
              SimpleDialogOption(onPressed: () => Navigator.pop(ctx, ''), child: const Text('Ninguno')),
              for (final h in hs) SimpleDialogOption(onPressed: () => Navigator.pop(ctx, h.id), child: Text(h.name)),
            ],
          ),
        );
        if (r != null) s.update(task, (t) => t.habitId = r.isEmpty ? null : r, label: 'Enlazar hábito');
      },
    ),
  ];
}

class NotesEditor extends StatefulWidget {
  const NotesEditor({super.key, required this.task, required this.controller});
  final Task task;
  final TextEditingController controller;

  @override
  State<NotesEditor> createState() => _NotesEditorState();
}

class _NotesEditorState extends State<NotesEditor> {
  late bool _preview = widget.task.notes.trim().isNotEmpty;

  void _toggleBox(int index) {
    var i = -1;
    final lines = widget.controller.text.split('\n');
    for (var k = 0; k < lines.length; k++) {
      final m = RegExp(r'^(\s*[-*] )\[( |x|X)\]').firstMatch(lines[k]);
      if (m == null) continue;
      i++;
      if (i == index) {
        final on = m[2] != ' ';
        lines[k] = lines[k].replaceFirst(RegExp(r'\[( |x|X)\]'), on ? '[ ]' : '[x]');
        break;
      }
    }
    widget.controller.text = lines.join('\n');
    AppState.instance.update(widget.task, (t) => t.notes = widget.controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final tq = Tq.of(context);
    final s = AppState.instance;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeader(
        title: 'Notas',
        trailing: Btn(_preview ? 'Editar' : 'Ver', icon: _preview ? Ic.pencilLine : Ic.eye, ghost: true, dense: true, onTap: () => setState(() => _preview = !_preview)),
      ),
      if (_preview && widget.controller.text.trim().isNotEmpty)
        GestureDetector(
          onDoubleTap: () => setState(() => _preview = false),
          child: Builder(builder: (context) {
            var box = 0;
            return MarkdownBody(
              data: widget.controller.text,
              selectable: true,
              checkboxBuilder: (checked) {
                final i = box++;
                return GestureDetector(
                  onTap: () => _toggleBox(i),
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(checked ? Ic.squareCheck : Ic.square, size: 16, color: checked ? tq.accent : tq.muted),
                  ),
                );
              },
            );
          }),
        )
      else
        TextField(
          controller: widget.controller,
          maxLines: null,
          minLines: 3,
          decoration: const InputDecoration(filled: false, border: InputBorder.none, hintText: 'Escribe una nota… (Markdown: **negrita**, - [ ] casilla, # título)'),
          onChanged: (v) => s.update(widget.task, (t) => t.notes = v),
        ),
    ]);
  }
}
