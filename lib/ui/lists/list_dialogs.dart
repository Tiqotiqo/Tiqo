import 'package:flutter/material.dart';

import '../../app/nav.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../glyph.dart';

const listGlyphs = ['dot', 'house', 'briefcase', 'book', 'student', 'code', 'cart', 'barbell', 'target', 'plane', 'heart', 'leaf', 'music', 'camera', 'money', 'game'];

Future<void> newListDialog(BuildContext context) => _listDialog(context, null);

Future<void> editListDialog(BuildContext context, TaskList l) => _listDialog(context, l);

Future<void> _listDialog(BuildContext context, TaskList? l) async {
  final s = AppState.instance;
  final name = TextEditingController(text: l?.name ?? '');
  final folder = TextEditingController(text: l?.folder ?? '');
  var color = l?.color ?? listColors.first;
  var emoji = l?.emoji ?? '';
  final ok = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        return AlertDialog(
          title: Text(l == null ? 'Nueva lista' : 'Editar lista'),
          content: SizedBox(
            width: 360,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(controller: name, autofocus: true, decoration: const InputDecoration(hintText: 'Nombre'), onSubmitted: (_) => Navigator.pop(ctx, 'ok')),
              const SizedBox(height: 10),
              TextField(controller: folder, decoration: const InputDecoration(hintText: 'Carpeta (opcional, usa / para anidar)')),
              if (s.listFolders.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final f in s.listFolders) ActionChip(label: Text(f), onPressed: () => set(() => folder.text = f)),
                ]),
              ],
              if (l == null && s.listTemplates.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final t in s.listTemplates)
                    ActionChip(
                      avatar: const Icon(Icons.copy_all_outlined, size: 14),
                      label: Text('Desde «${t.name}»'),
                      onPressed: () => Navigator.pop(ctx, 'tpl:${t.id}'),
                    ),
                ]),
              ],
              const SizedBox(height: 16),
              ColorDots(value: color, onChanged: (c) => set(() => color = c)),
              const SizedBox(height: 16),
              GlyphPicker(value: emoji, color: Color(color), onChanged: (k) => set(() => emoji = k), keys: listGlyphs),
            ]),
          ),
          actions: [
            if (l != null) ...[
              TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: const Text('Borrar', style: TextStyle(color: C.red))),
              TextButton(onPressed: () => Navigator.pop(ctx, 'archive'), child: Text(l.archived ? 'Desarchivar' : 'Archivar')),
            ],
            FilledButton(onPressed: () => Navigator.pop(ctx, 'ok'), child: const Text('Guardar')),
          ],
        );
      },
    ),
  );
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
    toast(context, 'Lista borrada, sus tareas están en la papelera', undo: true);
  }
}

Future<void> addSectionDialog(BuildContext context, TaskList l) async {
  final c = TextEditingController();
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Nueva sección'),
      content: TextField(controller: c, autofocus: true, onSubmitted: (v) => Navigator.pop(ctx, v)),
      actions: [FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Añadir'))],
    ),
  );
  if (r != null && r.trim().isNotEmpty) {
    AppState.instance.updateList(l, (x) => x.sections.add(Section(id: newId(), name: r.trim())));
  }
}

Future<void> renameSectionDialog(BuildContext context, TaskList l, Section sec) async {
  final c = TextEditingController(text: sec.name);
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Renombrar sección'),
      content: TextField(controller: c, autofocus: true, onSubmitted: (v) => Navigator.pop(ctx, v)),
      actions: [FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Guardar'))],
    ),
  );
  if (r != null && r.trim().isNotEmpty) {
    AppState.instance.updateList(l, (x) => x.sections.firstWhere((y) => y.id == sec.id).name = r.trim());
  }
}
