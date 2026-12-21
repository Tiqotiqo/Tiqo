import '../pickers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../data/vault.dart';
import '../../app/nav.dart';
import '../notes/notes_view.dart' show NoteNav, mdStyle;
import '../notes/md_blocks.dart';
import '../../app/native/win_native.dart' show openExternal;
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../logic/reminders.dart';
import '../kit.dart';
import '../common.dart';
import '../files/files_view.dart' show openBytes, fmtSize;
import '../../app/lang.dart';
import '../library/book_links.dart';
import '../library/library_view.dart' show bookName;

String taskLink(Task t) => 'tiqo://task/${t.id}';

Task? resolveTaskLink(String text) {
  final m = RegExp(r'tiqo://task/([0-9a-fA-F-]{8,})').firstMatch(text);
  final id = m?[1] ?? text.trim();
  return AppState.instance.tasks[id];
}

const reminderChoices = [0, 5, 10, 15, 30, 60, 120, 1440, 2880, 10080];

Future<int?> pickReminder(BuildContext context, {required bool allDay}) async {
  final custom = TextEditingController();
  final r = await showSqDialog<int>(
    context,
    width: 400,
    scroll: true,
    builder: (ctx) => SqAlert(
      title: tr('Add reminder', 'Añadir recordatorio'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final m in reminderChoices) Chip2(describeReminder(m, allDay: allDay), raised: true, onTap: () => Navigator.pop(ctx, m))],
          ),
          const SizedBox(height: Sp.md),
          Field(controller: custom, hint: tr('Other: minutes before', 'Otro: minutos antes'), icon: Ic.bell, onSubmit: (v) => Navigator.pop(ctx, int.tryParse(v.trim()))),
        ],
      ),
    ),
  );
  Future.delayed(Mo.slow + const Duration(milliseconds: 200), custom.dispose);
  return r;
}

List<Widget> taskExtraPills(BuildContext context, Task task) {
  final s = AppState.instance;
  final tq = Tq.of(context);
  final habit = task.habitId == null ? null : s.habits[task.habitId];
  final book = task.bookId == null ? null : Vault.instance.books[task.bookId];
  return [
    Pill(
      icon: Ic.calendarPlus,
      label: task.start == null ? tr('Start', 'Inicio') : '${tr('From', 'Desde')} ${DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(task.start!)}',
      selected: task.start != null,
      color: tq.accent,
      onTap: () async {
        if (task.start != null) {
          final box = context.findRenderObject() as RenderBox?;
          final at = box == null ? const Offset(200, 260) : box.localToGlobal(Offset(box.size.width / 2, box.size.height / 2));
          final clear = await menuAt<String>(context, at, [MenuOpt('edit', tr('Change start', 'Cambiar inicio'), icon: Ic.calendar), MenuOpt('clear', tr('Remove start', 'Quitar inicio'), icon: Ic.x, danger: true)]);
          if (clear == 'clear') {
            s.update(task, (t) => t.start = null);
            return;
          }
          if (clear != 'edit') return;
        }
        if (!context.mounted) return;
        final d = await pickDateSq(context: context, firstDate: DateTime(2000), lastDate: DateTime(2100), initialDate: task.start ?? task.due ?? DateTime.now());
        if (d == null) return;
        s.update(task, (t) {
          t.start = d;
          if (t.due != null && t.due!.isBefore(d)) t.due = d;
          t.due ??= d;
        }, label: tr('Start date', 'Fecha de inicio'));
      },
    ),
    if (task.due != null)
      for (final m in task.reminders)
        Pill(
          icon: Ic.bell,
          label: describeReminder(m, allDay: !task.hasTime),
          selected: true,
          color: tq.accent,
          onTap: () => s.update(task, (t) => t.reminders = [...t.reminders]..remove(m), label: tr('Remove reminder', 'Quitar recordatorio')),
        ),
    if (task.due != null)
      Pill(
        icon: Ic.bell,
        label: task.reminders.isEmpty ? tr('Reminder', 'Recordatorio') : '+',
        onTap: () async {
          final m = await pickReminder(context, allDay: !task.hasTime);
          if (m != null && m >= 0 && !task.reminders.contains(m)) {
            s.update(task, (t) => t.reminders = [...t.reminders, m]..sort(), label: tr('Reminder', 'Recordatorio'));
          }
        },
      ),
    Pill(
      icon: Ic.flame,
      glyph: habit != null && habit.emoji.isNotEmpty ? habit.emoji : null,
      label: habit?.name ?? tr('Habit', 'Hábito'),
      selected: habit != null,
      color: habit?.colorValue,
      onTap: () async {
        final hs = s.activeHabits;
        final r = await pickOneSq<String>(context, tr('Counts toward a habit when completed', 'Suma a un hábito al completarla'), [
          PickOpt('', tr('None', 'Ninguno'), icon: Ic.x, selected: habit == null),
          for (final h in hs) PickOpt(h.id, h.name, glyph: h.emoji.isNotEmpty ? h.emoji : null, icon: h.emoji.isEmpty ? Ic.flame : null, color: h.colorValue, selected: h.id == task.habitId),
        ]);
        if (r != null) s.update(task, (t) => t.habitId = r.isEmpty ? null : r, label: tr('Link habit', 'Enlazar hábito'));
      },
    ),
    if (book != null || (destOn(Dest.library) && Vault.instance.books.isNotEmpty))
      Pill(
        icon: Ic.book2,
        label: book == null ? tr('Book', 'Libro') : bookName(book),
        selected: book != null,
        color: tq.accent,
        onTap: () async {
          if (book != null) {
            final r = await pickOneSq<String>(context, bookName(book), [
              PickOpt('open', tr('Open it', 'Abrirlo'), icon: Ic.book2),
              PickOpt('other', tr('Choose another', 'Elegir otro'), icon: Ic.search),
              PickOpt('', tr('Unlink', 'Desenlazar'), icon: Ic.x),
            ]);
            if (!context.mounted || r == null) return;
            if (r == 'open') return openBook(book.id);
            if (r.isEmpty) return s.update(task, (t) => t.bookId = null, label: tr('Link book', 'Enlazar libro'));
          }
          final b = await pickBook(context);
          if (b != null) s.update(task, (t) => t.bookId = b.id, label: tr('Link book', 'Enlazar libro'));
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          icon: Ic.alignLeft,
          title: tr('Notes', 'Notas'),
          trailing: Btn(_preview ? tr('Edit', 'Editar') : tr('View', 'Ver'), icon: _preview ? Ic.pencilLine : Ic.eye, ghost: true, dense: true, onTap: () => setState(() => _preview = !_preview)),
        ),
        if (_preview && widget.controller.text.trim().isNotEmpty)
          Padding(
            padding: EdgeInsets.only(left: touchUI(context) ? 28 : 0),
            child: GestureDetector(
              onDoubleTap: () => setState(() => _preview = false),
              child: Builder(
                builder: (context) {
                  var box = 0;
                  return MarkdownBody(
                    data: prepRich(widget.controller.text.replaceAllMapped(RegExp(r'\[\[([^\]\n]+)\]\]'), (m) => '[${m[1]}](tiqo-nota:${Uri.encodeComponent(m[1]!)})')),
                    selectable: true,
                    builders: {'pre': RichBlockBuilder(styleSheet: mdStyle(context)), 'math': InlineMathBuilder()},
                    inlineSyntaxes: [InlineMathSyntax()],
                    onTapLink: (_, href, _) {
                      if (href == null) return;
                      if (href.startsWith('tiqo-nota:')) {
                        final title = Uri.decodeComponent(href.substring(10));
                        final n = Vault.instance.notes.values.where((x) => x.title.toLowerCase() == title.toLowerCase()).firstOrNull;
                        if (n == null) {
                          toast(context, tr('The note "$title" doesn\'t exist', 'No existe la nota «$title»'));
                          return;
                        }
                        NoteNav.instance.openNote(n.id);
                        Nav.instance.go(Dest.notes);
                        return;
                      }
                      openExternal(href);
                    },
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
                },
              ),
            ),
          )
        else
          TextField(
            controller: widget.controller,
            maxLines: null,
            minLines: 1,
            scrollPadding: const EdgeInsets.only(bottom: 160),
            decoration: InputDecoration(
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              isDense: true,
              contentPadding: touchUI(context) ? const EdgeInsets.fromLTRB(28, 4, 0, 4) : const EdgeInsets.symmetric(vertical: 4),
              hintText: touchUI(context) ? tr('Write a note…', 'Escribe una nota…') : tr('Write a note… (Markdown: **bold**, - [ ] checkbox, # heading)', 'Escribe una nota… (Markdown: **negrita**, - [ ] casilla, # título)'),
            ),
            onChanged: (v) => saveSoon('t:${widget.task.id}:notes', () => s.update(widget.task, (t) => t.notes = v)),
          ),
      ],
    );
  }
}

class AttachmentsSection extends StatelessWidget {
  const AttachmentsSection({super.key, required this.task});
  final Task task;

  Future<void> _add(BuildContext context) async {
    final r = await FilePicker.platform.pickFiles(withData: true, allowMultiple: true);
    if (r == null) return;
    for (final f in r.files) {
      final b = f.bytes;
      if (b == null) continue;
      if (b.length > 25 * 1024 * 1024) {
        if (context.mounted) toast(context, tr('${f.name} is larger than 25 MB', '${f.name} pesa más de 25 MB'));
        continue;
      }
      AppState.instance.attach(task, f.name, b);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final tq = Tq.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          icon: Ic.paperclip,
          title: tr('Attachments', 'Adjuntos'),
          count: task.attachments.isEmpty ? null : task.attachments.length,
          trailing: Btn(tr('Add', 'Añadir'), icon: Ic.plus, ghost: true, dense: true, onTap: () => _add(context)),
        ),
        if (task.attachments.any((a) => a.isImage))
          SizedBox(
            height: 96,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final a in task.attachments.where((a) => a.isImage))
                  if (s.fileBytes(a.id) != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => openBytes(context, a.name, s.fileBytes(a.id)!),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(R.md),
                          child: Image.memory(s.fileBytes(a.id)!, height: 96, fit: BoxFit.cover),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        for (final a in task.attachments)
          Hover(
            r: R.sm,
            padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 6),
            onTap: () {
              final b = s.fileBytes(a.id);
              if (b == null) {
                toast(context, tr('The file is no longer available', 'El archivo ya no está disponible'));
              } else {
                openBytes(context, a.name, b);
              }
            },
            builder: (h) => Row(
              children: [
                Icon(a.isImage ? Ic.imagePlus : (a.ext == 'pdf' ? Ic.pdf : Ic.file), size: 18, color: h ? C.text2 : tq.muted),
                const SizedBox(width: Sp.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        a.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text2),
                      ),
                      Text(
                        '${fmtSize(a.size)} · ${DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(a.added)}',
                        style: const TextStyle(color: C.faint, fontSize: Fs.xs),
                      ),
                    ],
                  ),
                ),
                KMenu<String>(
                  tip: tr('Options', 'Opciones'),
                  onSelected: (v) async {
                    if (v == 'save') {
                      final b = s.fileBytes(a.id);
                      if (b != null) await FilePicker.platform.saveFile(fileName: a.name, bytes: b);
                    }
                    if (v == 'remove') s.detach(task, a);
                  },
                  items: () => [MenuOpt('save', tr('Save as…', 'Guardar como…'), icon: Ic.download), MenuOpt('remove', tr('Remove', 'Quitar'), icon: Ic.x, danger: true)],
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(Ic.ellipsis, size: 16, color: C.faint),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class CommentsSection extends StatefulWidget {
  const CommentsSection({super.key, required this.task});
  final Task task;

  @override
  State<CommentsSection> createState() => _CommentsSectionState();
}

class _CommentsSectionState extends State<CommentsSection> {
  final _c = TextEditingController();
  bool _history = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _send() {
    AppState.instance.addComment(widget.task, _c.text);
    _c.clear();
  }

  @override
  Widget build(BuildContext context) {
    final tq = Tq.of(context);
    final t = widget.task;
    final fmt = DateFormat(Lang.es ? 'd MMM, $hourFmt' : 'MMM d, $hourFmt', Lang.code);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          icon: _history ? Ic.clockCheck : Ic.chatText,
          title: _history ? tr('History', 'Historial') : tr('Comments', 'Comentarios'),
          count: _history ? (t.history.isEmpty ? null : t.history.length) : (t.comments.isEmpty ? null : t.comments.length),
          trailing: Btn(_history ? tr('Comments', 'Comentarios') : tr('History', 'Historial'), ghost: true, dense: true, onTap: () => setState(() => _history = !_history)),
        ),
        if (_history)
          for (final e in t.history.reversed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Icon(Ic.dot, size: 14, color: tq.muted),
                  const SizedBox(width: 6),
                  Expanded(child: Text(e.text, style: const TextStyle(fontSize: Fs.sm))),
                  Text(fmt.format(e.at), style: TextStyle(color: tq.muted, fontSize: Fs.xs)),
                ],
              ),
            )
        else ...[
          for (final c in t.comments)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fmt.format(c.at),
                          style: TextStyle(color: tq.muted, fontSize: Fs.xs),
                        ),
                        const SizedBox(height: 2),
                        SelectableText(c.text),
                      ],
                    ),
                  ),
                  IconBtn(Ic.mClose, size: 28, iconSize: 14, tip: tr('Delete', 'Borrar'), onTap: () => AppState.instance.deleteComment(t, c.id)),
                ],
              ),
            ),
          const SizedBox(height: Sp.xs),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: touchUI(context)
                    ? TextField(
                        controller: _c,
                        style: const TextStyle(fontSize: Fs.md, color: C.text),
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          filled: false,
                          hintText: tr('Write a comment', 'Escribe un comentario'),
                          hintStyle: TextStyle(color: C.faint, fontSize: Fs.md),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: Sp.sm + 2),
                          prefixIcon: Padding(
                            padding: EdgeInsets.only(left: 4),
                            child: Icon(Ic.pencilLine, size: 16, color: C.faint),
                          ),
                          prefixIconConstraints: BoxConstraints(minWidth: 24, maxWidth: 24, minHeight: 20),
                        ),
                      )
                    : Field(controller: _c, hint: tr('Write a comment', 'Escribe un comentario'), onSubmit: (_) => _send()),
              ),
              const SizedBox(width: Sp.sm),
              IconBtn(Ic.send, tip: tr('Send', 'Enviar'), onTap: _send),
            ],
          ),
        ],
      ],
    );
  }
}

void copyTaskLink(BuildContext context, Task t) {
  Clipboard.setData(ClipboardData(text: '[${t.title}](${taskLink(t)})'));
  toast(context, tr('Link copied', 'Enlace copiado'));
}
