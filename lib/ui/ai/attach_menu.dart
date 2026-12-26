import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/study_modes.dart';
import '../../logic/tiqo_context.dart';
import '../common.dart';
import '../kit.dart';
import '../library/library_view.dart' show bookName, bookStatusLabel;
import '../notes/ref_things.dart';
import 'tiqo_views.dart';

enum AttachKind { file, photo, view, note, task, subject, book }

const thingMime = 'tiqo/';

RefKind? thingKind(String mime) => !mime.startsWith(thingMime) ? null : refKindOf(mime.substring(thingMime.length));
IconData? thingIcon(String mime) => thingKind(mime)?.icon;

class AttachButton extends StatelessWidget {
  const AttachButton({super.key, required this.onFiles, required this.onThing, this.onPhotos, this.view, this.onView, this.size = 32, this.iconSize = 18});
  final VoidCallback onFiles;
  final ValueChanged<List<(String, Uint8List)>>? onPhotos;
  final ValueChanged<TiqoFile> onThing;

  final TiqoView? view;
  final VoidCallback? onView;
  final double size, iconSize;

  Future<void> _open(BuildContext context) async {
    haptic();
    final v = Vault.instance, at = rectOf(context) ?? Rect.zero;
    bool has(String kind) => refChoices(kind).isNotEmpty;
    final front = view;
    final k = await menuAt<AttachKind>(context, at.topLeft, [
      if (front != null && onView != null) MenuOpt(AttachKind.view, front.title.isEmpty ? tr('What I\'m looking at', 'Lo que estoy viendo') : tr('What I\'m looking at: ${front.title}', 'Lo que estoy viendo: ${front.title}'), icon: Ic.eye),
      MenuOpt(AttachKind.file, tr('File', 'Archivo'), icon: Ic.paperclip, divider: front != null && onView != null),
      if (onPhotos != null) MenuOpt(AttachKind.photo, tr('Photo', 'Foto'), icon: Ic.gallery),
      if (destOn(Dest.notes) && has('note')) MenuOpt(AttachKind.note, tr('Note', 'Nota'), icon: Ic.notebook, divider: true),
      if (has('task')) MenuOpt(AttachKind.task, tr('Task', 'Tarea'), icon: Ic.circleCheck),
      if (destOn(Dest.study) && v.subjects.isNotEmpty) MenuOpt(AttachKind.subject, tr('Subject', 'Asignatura'), icon: Ic.student),
      if (destOn(Dest.library) && v.books.isNotEmpty) MenuOpt(AttachKind.book, tr('Book', 'Libro'), icon: Ic.book2),
    ], title: tr('Give Tiqo', 'Darle a Tiqo'), anchor: at);
    if (k == null || !context.mounted) return;
    switch (k) {
      case AttachKind.view:
        onView!();
      case AttachKind.file:
        onFiles();
      case AttachKind.photo:
        final r = await FilePicker.platform.pickFiles(withData: true, allowMultiple: true, type: FileType.image);
        final got = [for (final f in r?.files ?? const <PlatformFile>[]) if (f.bytes != null) (f.name, f.bytes!)];
        if (got.isNotEmpty) onPhotos!(got);
      default:
        final t = await pickThing(context, k.name);
        final f = t == null ? null : thingFile(t);
        if (f != null) onThing(f);
    }
  }

  @override
  Widget build(BuildContext context) => Builder(
        builder: (bc) => IconBtn(Ic.plus, size: size, iconSize: iconSize, color: C.muted, tip: tr('Give Tiqo something', 'Darle algo a Tiqo'), onTap: () => _open(bc)),
      );
}

TiqoFile? thingFile(RefThing t) {
  final text = switch (t.value) {
    final Note n => noteView(n).text,
    final Task x => taskView(x).text,
    final Subject s => StudyAim.subject(s).view.text,
    final Book b => _bookText(b),
    _ => null,
  };
  return text == null ? null : TiqoFile(name: t.name, mime: '$thingMime${t.kind}', text: text.trim().isEmpty ? t.name : text);
}

String _bookText(Book b) => [
      bookName(b),
      if (b.author.isNotEmpty) b.author,
      bookStatusLabel(b.status),
      if (b.pages > 0) tr('Page ${b.page} of ${b.pages}', 'Página ${b.page} de ${b.pages}'),
      if (b.notes.trim().isNotEmpty) b.notes.trim(),
      if (Vault.instance.notes[b.noteId]?.body case final n? when n.trim().isNotEmpty) n,
      for (final m in b.marks.take(80))
        if ('${m['text'] ?? ''}'.trim() case final x when x.isNotEmpty) '> $x',
    ].join('\n');

Future<RefThing?> pickThing(BuildContext context, String kind) => showSqDialog<RefThing>(context, width: 440, builder: (_) => _Things(kind));

class _Things extends StatefulWidget {
  const _Things(this.kind);
  final String kind;

  @override
  State<_Things> createState() => _ThingsState();
}

class _ThingsState extends State<_Things> {
  late final _all = refChoices(widget.kind);
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase(), icon = refKindOf(widget.kind)?.icon ?? Ic.file;
    final list = q.isEmpty ? _all : [for (final t in _all) if ('${t.name} ${t.folder}'.toLowerCase().contains(q)) t];
    final title = switch (widget.kind) {
      'note' => tr('Which note?', '¿Qué nota?'),
      'task' => tr('Which task?', '¿Qué tarea?'),
      'subject' => tr('Which subject?', '¿Qué asignatura?'),
      _ => tr('Which book?', '¿Qué libro?'),
    };
    return Padding(
      padding: const EdgeInsets.all(Sp.lg),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700, color: C.text)),
        if (_all.length > 7) ...[
          const SizedBox(height: Sp.md),
          Field(
            hint: tr('Search', 'Buscar'),
            icon: Ic.search,
            dense: true,
            autofocus: !touchUI(context),
            onChanged: (t) => setState(() => _q = t),
            onSubmit: (_) => list.isEmpty ? null : Navigator.pop(context, list.first),
          ),
        ],
        const SizedBox(height: Sp.sm),
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: list.isEmpty
                ? Padding(padding: const EdgeInsets.symmetric(vertical: Sp.lg), child: Text(tr('Nothing with that name.', 'No hay nada con ese nombre.'), style: TextStyle(fontSize: Fs.md, color: C.faint)))
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final t = list[i];
                      return Hover(
                        onTap: () => Navigator.pop(context, t),
                        r: R.md,
                        padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
                        builder: (h) => SizedBox(
                          height: touchUI(context) ? 48 : 38,
                          child: Row(children: [
                            Icon(icon, size: 17, color: widget.kind == 'subject' ? t.color : (h ? C.text : C.muted)),
                            const SizedBox(width: Sp.md),
                            Expanded(child: Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text))),
                            if ((t.fact.isEmpty ? t.folder : t.fact) case final x when x.isNotEmpty) ...[
                              const SizedBox(width: Sp.md),
                              Flexible(child: Text(x, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: C.faint))),
                            ],
                          ]),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ]),
    );
  }
}

