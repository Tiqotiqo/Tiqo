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
import '../../logic/note_gaps.dart';
import '../../logic/reminders.dart';
import '../kit.dart';
import '../common.dart';
import '../files/files_view.dart' show openBytes, fmtSize;
import '../../app/lang.dart';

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

class NotesEditor extends StatefulWidget {
  const NotesEditor({super.key, required this.task, required this.controller});
  final Task task;
  final TextEditingController controller;

  @override
  State<NotesEditor> createState() => _NotesEditorState();
}

class _NotesEditorState extends State<NotesEditor> {
  late bool _preview = widget.task.notes.trim().isNotEmpty;
  bool _h = false;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && mounted && !_preview && widget.controller.text.trim().isNotEmpty) setState(() => _preview = true);
    });
  }

  void _write() {
    setState(() => _preview = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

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
        if (_preview && widget.controller.text.trim().isNotEmpty)
          MouseRegion(
            onEnter: (_) => setState(() => _h = true),
            onExit: (_) => setState(() => _h = false),
            child: Stack(children: [SizedBox(width: double.infinity, child: GestureDetector(
              onDoubleTap: _write,
              child: Builder(
                builder: (context) {
                  var box = 0;
                  return MarkdownBody(
                    data: prepRich(widget.controller.text.replaceAllMapped(RegExp(r'\[\[([^\]\n]+)\]\]'), (m) => '[${m[1]}](tiqo-nota:${Uri.encodeComponent(m[1]!)})')),
                    selectable: true,
                    builders: {'pre': RichBlockBuilder(styleSheet: mdStyle(context)), 'math': InlineMathBuilder(), ...InkBuilder.both()},
                    inlineSyntaxes: [InlineMathSyntax(), GapSyntax(), MarkSyntax()],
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
            )),
            Positioned(top: -4, right: -6, child: AnimatedOpacity(duration: Mo.fast, opacity: _h || touchUI(context) ? 1 : 0, child: IconBtn(Ic.pencilLine, size: 30, iconSize: 15, fill: touchUI(context) ? null : C.s6, tip: tr('Edit note', 'Editar nota'), onTap: _write))),
          ]),
          )
        else
          TextField(
            controller: widget.controller,
            focusNode: _focus,
            style: TextStyle(fontSize: Fs.md, height: 1.5, color: C.text2),
            maxLines: null,
            minLines: 1,
            scrollPadding: const EdgeInsets.only(bottom: 160),
            decoration: InputDecoration(
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 4),
              hintText: tr('Write a note…', 'Escribe una nota…'),
            ),
            onChanged: (v) => saveSoon('t:${widget.task.id}:notes', () => s.update(widget.task, (t) => t.notes = v)),
          ),
      ],
    );
  }
}

Future<void> attachFiles(BuildContext context, Task task) async {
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

class AttachmentsSection extends StatelessWidget {
  const AttachmentsSection({super.key, required this.task});
  final Task task;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final tq = Tq.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Quiet(tr('Files', 'Archivos'), action: tr('Add', 'Añadir'), onAction: () => attachFiles(context, task)),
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
                        style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text2),
                      ),
                      Text(
                        '${fmtSize(a.size)} · ${DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(a.added)}',
                        style: TextStyle(color: C.faint, fontSize: Fs.xs),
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
                  child: Padding(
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
        if (t.comments.isNotEmpty || t.history.isNotEmpty)
          _Quiet(
            _history ? tr('History', 'Historial') : tr('Comments', 'Comentarios'),
            action: _history ? tr('Comments', 'Comentarios') : tr('History', 'Historial'),
            onAction: () => setState(() => _history = !_history),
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
                child: Field(controller: _c, hint: tr('Write a comment', 'Escribe un comentario'), onSubmit: (_) => _send(), onChanged: (_) => setState(() {})),
              ),
              if (_c.text.trim().isNotEmpty) ...[const SizedBox(width: Sp.sm), IconBtn(Ic.send, tip: tr('Send', 'Enviar'), onTap: _send)],
            ],
          ),
        ],
      ],
    );
  }
}

class _Quiet extends StatelessWidget {
  const _Quiet(this.text, {required this.action, required this.onAction});
  final String text;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: MediaQuery.sizeOf(context).width < 600 ? Sp.x3 : 34,
        child: Row(children: [
          Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted))),
          Hover(
            onTap: onAction,
            r: R.sm,
            padding: EdgeInsets.symmetric(horizontal: Sp.sm, vertical: MediaQuery.sizeOf(context).width < 600 ? 15 : 5),
            builder: (h) => Text(action, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: h ? C.text2 : C.dim)),
          ),
        ]),
      );
}

void copyTaskLink(BuildContext context, Task t) {
  Clipboard.setData(ClipboardData(text: '[${t.title}](${taskLink(t)})'));
  toast(context, tr('Link copied', 'Enlace copiado'));
}
