import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../data/vault.dart';
import '../../logic/epub.dart' show foldText;
import '../../logic/projects.dart';
import '../common.dart';
import '../kit.dart';
import '../notes/notes_view.dart' show NoteNav;
import 'chat_files.dart';

const _maxKnow = 3000000;

class KnowLoad extends ChangeNotifier {
  KnowLoad._();
  static final instance = KnowLoad._();
  final _left = <String, int>{};
  int left(String project) => _left[project] ?? 0;

  Future<List<String>> add(Project to, List<(String, Future<Uint8List?> Function())> list) async {
    final v = Vault.instance, bad = <String>[], id = to.id;
    var mine = list.length;
    void took(int n) {
      mine -= n;
      final now = left(id) - n;
      now > 0 ? _left[id] = now : _left.remove(id);
      notifyListeners();
    }

    _left[id] = left(id) + mine;
    notifyListeners();
    for (final (name, read) in list) {
      try {
        final b = await read();
        final (ok, err) = b == null ? (const <ChatFile>[], tr('I couldn\'t open "$name".', 'No he podido abrir «$name».')) : await readChatFile(name, b, max: _maxKnow);
        if (err != null) bad.add(err);
        final p = v.projects[id];
        if (p == null) break;
        for (final f in ok) {
          final data = f.isImage ? v.chatBlob(f.blob!) : f.text;
          if (data == null) continue;
          final k = KnowFile(id: v.putKnowledge(data), name: f.name, mime: f.mime, size: f.size, chars: f.isImage ? 0 : data.length, info: f.note);
          final i = p.files.indexWhere((x) => !x.isNote && x.name == f.name);
          if (i < 0) {
            p.files.add(k);
          } else {
            k.pinned = p.files[i].pinned;
            p.files[i] = k;
          }
        }
        if (ok.isNotEmpty) v.saveProject(p);
      } catch (_) {
        bad.add(tr('I couldn\'t open "$name".', 'No he podido abrir «$name».'));
      } finally {
        took(1);
      }
    }
    if (mine > 0) took(mine);
    return bad;
  }
}

Future<void> addKnowledge(BuildContext context, Project p, List<(String, Future<Uint8List?> Function())> list) async {
  if (list.isEmpty) return;
  final bad = await KnowLoad.instance.add(p, list);
  if (bad.isNotEmpty && context.mounted) toast(context, bad.length == 1 ? bad.first : tr('${bad.first} And ${bad.length - 1} more.', '${bad.first} Y ${bad.length - 1} más.'), bad: true);
}

Future<void> pickKnowledge(BuildContext context, Project p) async {
  final r = await FilePicker.platform.pickFiles(withData: true, allowMultiple: true, type: FileType.custom, allowedExtensions: chatExts);
  if (r == null || !context.mounted) return;
  await addKnowledge(context, p, [for (final f in r.files) (f.name, () async => f.bytes)]);
}

Future<void> addSubject(BuildContext context, Project p, Subject s) async {
  final v = Vault.instance;
  final had = {for (final f in p.files) if (f.isNote) f.noteId};
  final notes = [for (final n in subjectNotes(v, s)) if (!had.contains(n.id)) noteFile(v, n)];
  p.files.addAll(notes);
  if (p.subjectId.isEmpty) p.subjectId = s.id;
  if (p.category.isEmpty) p.category = s.name;
  v.saveProject(p);
  final files = [for (final i in subjectFiles(v, s)) if (!p.files.any((f) => f.name == i.title)) i];
  if (notes.isEmpty && files.isEmpty) return toast(context, tr('Linked. "${s.name}" has nothing new to add.', 'Enlazada. «${s.name}» no tiene nada nuevo que añadir.'));
  await addKnowledge(context, p, [for (final i in files) (i.title, () async => base64Decode(v.blob(i.ref)!))]);
}

Future<void> knowMenu(BuildContext context, Project p) async {
  final v = Vault.instance, r = rectOf(context);
  final subjects = v.subjects.values.toList();
  final got = await menuAt<String>(context, r?.bottomLeft ?? Offset.zero, [
    MenuOpt('files', tr('Upload files', 'Subir archivos'), icon: Ic.paperclip),
    if (v.notes.isNotEmpty) MenuOpt('notes', tr('Pick notes', 'Elegir notas'), icon: Ic.notebook),
    MenuOpt('text', tr('Write or paste text', 'Escribir o pegar texto'), icon: Ic.pencil),
    if (subjects.isNotEmpty) MenuOpt('', tr('From a subject', 'De una asignatura'), icon: Ic.student, divider: true, children: [for (final s in subjects) MenuOpt('s:${s.id}', s.name, icon: Ic.student, color: C.ink(Color(s.color)))]),
  ], title: tr('Add to ${p.name}', 'Añadir a ${p.name}'), anchor: r);
  if (got == null || got.isEmpty || !context.mounted) return;
  switch (got) {
    case 'files':
      await pickKnowledge(context, p);
    case 'notes':
      final had = {for (final f in p.files) if (f.isNote) f.noteId};
      final ids = await pickNotes(context, had);
      if (ids == null) return;
      p.files.removeWhere((f) => f.isNote && !ids.contains(f.noteId) && v.notes.containsKey(f.noteId));
      p.files.addAll([for (final id in ids) if (!had.contains(id)) if (v.notes[id] case final Note n) noteFile(v, n)]);
      v.saveProject(p);
    case 'text':
      final t = await longText(context, tr('Text for the project', 'Texto para el proyecto'), hint: tr('Paste notes, a syllabus, a rubric…', 'Pega apuntes, el temario, una rúbrica…'), ok: tr('Add', 'Añadir'));
      if (t == null || t.trim().isEmpty) return;
      final head = chatTitle(t);
      p.files.add(KnowFile(id: v.putKnowledge(t.trim()), name: head, mime: 'text/plain', size: utf8.encode(t).length, chars: t.trim().length));
      v.saveProject(p);
    default:
      if (v.subjects[got.substring(2)] case final Subject s) await addSubject(context, p, s);
  }
}

enum KnowSort { added, name, size }

List<KnowFile> sortKnowledge(Vault v, List<KnowFile> files, KnowSort by) {
  int len(KnowFile f) => f.isNote ? knowText(v, f).length : f.chars;
  final list = switch (by) {
    KnowSort.added => files.reversed.toList(),
    KnowSort.name => [...files]..sort((a, b) => foldText(knowName(v, a)).compareTo(foldText(knowName(v, b)))),
    KnowSort.size => [...files]..sort((a, b) => len(b).compareTo(len(a))),
  };
  return [...list.where((f) => f.pinned), ...list.where((f) => !f.pinned)];
}

void pinKnowledge(Project p, KnowFile f) {
  f.pinned = !f.pinned;
  Vault.instance.saveProject(p);
}

Future<void> knowFileMenu(BuildContext context, Project p, KnowFile f, Offset at) async {
  final r = await menuAt<String>(context, at, [
    MenuOpt('open', tr('Open', 'Abrir'), icon: Ic.fileText),
    MenuOpt('pin', f.pinned ? tr('Unpin', 'Dejar de fijar') : tr('Pin', 'Fijar'), icon: Ic.pin),
    MenuOpt('drop', tr('Remove from the project', 'Quitar del proyecto'), icon: Ic.trash2, danger: true, divider: true),
  ], title: knowName(Vault.instance, f));
  if (r == null || !context.mounted) return;
  switch (r) {
    case 'open':
      await openKnowledge(context, f);
    case 'pin':
      pinKnowledge(p, f);
    case 'drop':
      dropKnowledge(context, p, f);
  }
}

void dropKnowledge(BuildContext context, Project p, KnowFile f) {
  final v = Vault.instance, i = p.files.indexOf(f);
  if (i < 0) return;
  p.files.removeAt(i);
  v.saveProject(p);
  toast(context, tr('Removed "${knowName(v, f)}"', 'Quitado «${knowName(v, f)}»'), onUndo: () {
    p.files.insert(i.clamp(0, p.files.length), f);
    v.saveProject(p);
  });
}

Future<void> openKnowledge(BuildContext context, KnowFile f) async {
  final v = Vault.instance;
  if (knowLost(v, f)) return toast(context, f.isNote ? tr('That note no longer exists', 'Esa nota ya no existe') : tr('The file is no longer saved', 'El archivo ya no está guardado'), bad: true);
  if (f.isNote) {
    Nav.instance.go(Dest.notes);
    NoteNav.instance.openNote(f.noteId);
    return;
  }
  final tall = (MediaQuery.sizeOf(context).height * .62).clamp(240.0, 640.0);
  await showSqDialog<void>(
    context,
    width: 640,
    builder: (ctx) => SqAlert(
      title: f.name,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(f.isImage ? tr('This is what Tiqo sees', 'Esto es lo que ve Tiqo') : tr('This is the text Tiqo reads', 'Este es el texto que lee Tiqo'), style: TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500)),
        if (f.info.isNotEmpty) Text(f.info, style: TextStyle(fontSize: Fs.sm, color: C.faint, height: 1.4)),
        const SizedBox(height: Sp.md),
        SizedBox(
          height: tall,
          child: f.isImage
              ? SqClip(r: R.md, child: Image.memory(b64Bytes(v.knowledge(f.id)!), fit: BoxFit.contain))
              : _Lines(v.knowledge(f.id)!),
        ),
      ]),
    ),
  );
}

class _Lines extends StatelessWidget {
  const _Lines(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n');
    return EdgeFade(
      top: 16,
      bottom: 32,
      child: SelectionArea(
        child: ListView.builder(
          padding: const EdgeInsets.only(bottom: Sp.xl),
          itemCount: lines.length,
          itemBuilder: (_, i) => lines[i].trim().isEmpty ? const SizedBox(height: Sp.sm) : Text(lines[i], style: TextStyle(fontSize: Fs.md, height: 1.5, color: C.text2, fontWeight: FontWeight.w500)),
        ),
      ),
    );
  }
}

Future<String?> longText(BuildContext context, String title, {String initial = '', String hint = '', String? sub, required String ok, Widget Function(StateSetter)? extra}) {
  final c = TextEditingController(text: initial);
  return showSqDialog<String>(
    context,
    width: 560,
    scroll: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => SqAlert(
        title: title,
        actions: dialogActions(ctx, ok: ok, onOk: () => Navigator.pop(ctx, c.text)),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (sub != null) ...[Text(sub, style: TextStyle(fontSize: Fs.sm, height: 1.45, color: C.muted, fontWeight: FontWeight.w500)), const SizedBox(height: Sp.md)],
          ConstrainedBox(constraints: const BoxConstraints(maxHeight: 280), child: Field(controller: c, hint: hint, autofocus: true, maxLines: 10)),
          if (extra != null) extra(set),
        ]),
      ),
    ),
  ).whenComplete(() => Future<void>.delayed(const Duration(milliseconds: 600), c.dispose));
}

Future<Set<String>?> pickNotes(BuildContext context, Set<String> on) => showSqDialog<Set<String>>(context, width: 480, builder: (_) => _PickNotes(on));

class _PickNotes extends StatefulWidget {
  const _PickNotes(this.on);
  final Set<String> on;

  @override
  State<_PickNotes> createState() => _PickNotesState();
}

class _PickNotesState extends State<_PickNotes> {
  late final _on = {...widget.on};
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final all = Vault.instance.notes.values.where((n) => n.body.trim().isNotEmpty).toList()..sort((a, b) => b.updated.compareTo(a.updated));
    final q = foldText(_q.trim());
    final list = [for (final n in all) if (q.isEmpty || foldText('${n.title} ${n.folder}').contains(q)) n];
    final touch = touchUI(context);
    return SqAlert(
      title: tr('Notes for the project', 'Notas para el proyecto'),
      actions: dialogActions(context, ok: _on.isEmpty ? tr('Done', 'Listo') : tr('Use ${_on.length}', 'Usar ${_on.length}'), onOk: () => Navigator.pop(context, _on)),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Field(dense: true, icon: Ic.search, hint: tr('Search notes', 'Buscar notas'), onChanged: (t) => setState(() => _q = t)),
        const SizedBox(height: Sp.sm),
        SizedBox(
          height: (MediaQuery.sizeOf(context).height * .42).clamp(180.0, 380.0),
          child: list.isEmpty
              ? Center(child: Text(tr('No notes with that name', 'Ninguna nota con ese nombre'), style: TextStyle(fontSize: Fs.sm, color: C.faint)))
              : EdgeFade(
                  top: 12,
                  bottom: 24,
                  child: ListView.builder(
                    padding: const EdgeInsets.only(bottom: Sp.md),
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final n = list[i], on = _on.contains(n.id);
                      return Hover(
                        onTap: () => setState(() => on ? _on.remove(n.id) : _on.add(n.id)),
                        r: R.sm,
                        padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
                        builder: (h) => SizedBox(
                          height: touch ? 48 : 36,
                          child: Row(children: [
                            Icon(on ? Ic.circleCheck : Ic.circleDashed, size: 17, color: on ? C.text : C.dim),
                            const SizedBox(width: Sp.md),
                            Expanded(child: Text(n.title.trim().isEmpty ? tr('Untitled', 'Sin título') : n.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: on || h ? C.text : C.text2))),
                            if (n.folder.isNotEmpty) ConstrainedBox(constraints: const BoxConstraints(maxWidth: 130), child: Text(n.folder.split('/').last, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500))),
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
