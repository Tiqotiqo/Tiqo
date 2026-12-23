import 'package:flutter/material.dart';

import '../../app/nav.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../glyph.dart';
import '../kit.dart';
import '../../app/icons.dart';
import '../../app/lang.dart';

const listGlyphs = ['dot', 'house', 'briefcase', 'book', 'student', 'code', 'cart', 'barbell', 'target', 'plane', 'heart', 'leaf', 'music', 'camera', 'money', 'game', 'rocket', 'paw'];

Future<void> newListDialog(BuildContext context) => _listDialog(context, null);

Future<void> editListDialog(BuildContext context, TaskList l) => _listDialog(context, l);

Future<void> _listDialog(BuildContext context, TaskList? l) async {
  final s = AppState.instance;
  final name = TextEditingController(text: l?.name ?? '');
  final folder = TextEditingController(text: l?.folder ?? '');
  var color = l?.color ?? listColors.first;
  var emoji = l?.emoji ?? '';
  final ok = await showSqDialog<String>(
    context,
    width: 480,
    scroll: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        return SqAlert(
          title: l == null ? tr('New list', 'Nueva lista') : tr('Edit list', 'Editar lista'),
          extra: [
            if (l != null) ...[
              Btn(tr('Delete', 'Borrar'), icon: Ic.trash2, ghost: true, dense: true, danger: true, onTap: () => Navigator.pop(ctx, 'delete')),
              Btn(l.archived ? tr('Unarchive', 'Desarchivar') : tr('Archive', 'Archivar'), icon: Ic.archive, ghost: true, dense: true, onTap: () => Navigator.pop(ctx, 'archive')),
            ],
          ],
          actions: dialogActions(ctx, ok: l == null ? tr('Create', 'Crear') : tr('Save', 'Guardar'), onOk: () => Navigator.pop(ctx, 'ok')),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Field(controller: name, autofocus: true, hint: tr('Name', 'Nombre'), onSubmit: (_) => Navigator.pop(ctx, 'ok')),
            const SizedBox(height: Sp.sm + 2),
            Field(controller: folder, hint: tr('Folder (optional, use / to nest)', 'Carpeta (opcional, usa / para anidar)'), icon: Ic.folder),
            if (s.listFolders.isNotEmpty) ...[
              const SizedBox(height: Sp.sm),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final f in s.listFolders) Chip2(f, on: folder.text == f, raised: true, onTap: () => set(() => folder.text = f)),
              ]),
            ],
            if (l == null && s.listTemplates.isNotEmpty) ...[
              dialogLabel(tr('From a template', 'Desde una plantilla')),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final t in s.listTemplates) Chip2(t.name, icon: Ic.copy, raised: true, onTap: () => Navigator.pop(ctx, 'tpl:${t.id}')),
              ]),
            ],
            dialogLabel('Color'),
            ColorDots(value: color, size: 24, onChanged: (c) => set(() => color = c)),
            dialogLabel(tr('Icon', 'Icono')),
            GlyphPicker(value: emoji, color: Color(color), onChanged: (k) => set(() => emoji = k), keys: listGlyphs),
          ]),
        );
      },
    ),
  );
  Future.delayed(Mo.slow + const Duration(milliseconds: 200), () {
    name.dispose();
    folder.dispose();
  });
  if (!context.mounted) return;
  if (ok == 'ok' && name.text.trim().isNotEmpty) {
    final f = folder.text.trim().isEmpty ? null : folder.text.trim();
    if (l == null) {
      final created = s.addList(name.text.trim(), color: color, emoji: emoji, folder: f);
      Nav.instance.select(Sel.list(created.id));
    } else {
      s.updateList(l, (x) {
        x.name = name.text.trim();
        x.color = color;
        x.emoji = emoji;
        x.folder = f;
      });
    }
  } else if (ok != null && ok.startsWith('tpl:')) {
    final tpl = s.lists[ok.substring(4)];
    if (tpl != null) {
      final created = s.listFromTemplate(tpl, name.text.trim().isEmpty ? tpl.name : name.text.trim());
      Nav.instance.select(Sel.list(created.id));
    }
  } else if (ok == 'archive' && l != null) {
    s.updateList(l, (x) => x.archived = !x.archived);
    Nav.instance.select(const Sel.smart(SmartList.today));
  } else if (ok == 'delete' && l != null) {
    s.deleteList(l);
    Nav.instance.select(const Sel.smart(SmartList.today));
    toast(context, tr('List deleted, its tasks are in the trash', 'Lista borrada, sus tareas están en la papelera'), undo: true);
  }
}

Future<void> addSectionDialog(BuildContext context, TaskList l) async {
  final r = await askText(context, tr('New section', 'Nueva sección'), hint: tr('Name', 'Nombre'), ok: tr('Add', 'Añadir'));
  if (r != null) AppState.instance.updateList(l, (x) => x.sections.add(Section(id: newId(), name: r)));
}

Future<void> renameSectionDialog(BuildContext context, TaskList l, Section sec) async {
  final r = await askText(context, tr('Rename section', 'Renombrar sección'), initial: sec.name);
  if (r == null) return;
  AppState.instance.updateList(l, (x) {
    for (final y in x.sections) {
      if (y.id == sec.id) y.name = r;
    }
  });
}
