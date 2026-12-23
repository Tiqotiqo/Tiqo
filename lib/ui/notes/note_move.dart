import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../kit.dart';
import 'notes_view.dart' show NoteNav, newNoteFolder;

Note copyNote(Note n) {
  final v = Vault.instance;
  final base = n.title.trim().isEmpty ? tr('Untitled', 'Sin título') : n.title.trim();
  var title = tr('$base (copy)', '$base (copia)');
  for (var i = 2; v.byTitle(title) != null; i++) {
    title = tr('$base (copy $i)', '$base (copia $i)');
  }
  final c = v.newNote(title: title, body: n.body, folder: n.folder, silent: true);
  v.updateNote(c, (x) => x.cover = n.cover);
  return c;
}

void duplicateNote(BuildContext context, Note n) {
  flushSaves('n:${n.id}');
  final c = copyNote(n);
  toast(context, tr('Note duplicated', 'Nota duplicada'), onUndo: () {
    if (NoteNav.instance.open == c.id) NoteNav.instance.openNote(null);
    Vault.instance.deleteNote(c);
  });
}

void setNoteFolder(Note n, String folder) {
  final v = Vault.instance;
  n.folder = folder;
  v.restoreNote(n);
}

const _fresh = '\u0000new';

Future<void> moveNote(BuildContext context, Note n) async {
  flushSaves('n:${n.id}');
  final v = Vault.instance;
  final to = await pickOneSq<String>(context, tr('Move to', 'Mover a'), [
    PickOpt('', tr('No folder', 'Sin carpeta'), icon: Ic.file, selected: n.folder.isEmpty),
    for (final f in v.folders) PickOpt(f, f.split('/').join(' › '), icon: Ic.folder, selected: f == n.folder),
    PickOpt(_fresh, tr('New folder…', 'Nueva carpeta…'), icon: Ic.plus),
  ]);
  if (to == null || !context.mounted) return;
  final dest = to == _fresh ? await newNoteFolder(context, '') : to;
  if (dest == null || dest == n.folder || !context.mounted) return;
  final from = n.folder;
  setNoteFolder(n, dest);
  toast(
    context,
    dest.isEmpty ? tr('Out of its folder', 'Fuera de su carpeta') : tr('Moved to ${dest.split('/').last}', 'Movida a ${dest.split('/').last}'),
    onUndo: () => setNoteFolder(n, from),
  );
}
