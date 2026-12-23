import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/lang.dart';
import '../../app/theme.dart' show priorityColor;
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../logic/nlp.dart';
import '../../logic/paste_lines.dart';
import '../common.dart';
import '../kit.dart';

ParsedTask _parse(String s) => parseQuick(s, DateTime.now(), listNames: [for (final l in AppState.instance.activeLists) l.name]);

List<Task> addPasted(List<PastedTask> lines, {Sel? sel, String? sectionId, DateTime? day}) {
  final s = AppState.instance;
  final out = <Task>[];
  s.group(tr('Paste ${lines.length} tasks', 'Pegar ${lines.length} tareas'), () {
    Task? top;
    for (final l in lines) {
      final p = _parse(l.text);
      if (l.depth == 0 || top == null) {
        out.add(top = s.addParsed(p, context: sel, sectionId: sectionId, day: day));
      } else {
        out.add(s.addParsed(p, parentId: top.id));
      }
    }
  });
  return out;
}

class PasteTasksAction extends Action<PasteTextIntent> {
  PasteTasksAction(this.onLines);
  final void Function(List<PastedTask> lines) onLines;

  @override
  Object? invoke(PasteTextIntent intent) {
    final plain = callingAction;
    pasteOr(onLines, () => plain?.invoke(intent));
    return null;
  }
}

Future<void> pasteOr(void Function(List<PastedTask> lines) onLines, VoidCallback plain) async {
  final d = await Clipboard.getData(Clipboard.kTextPlain);
  final lines = pastedTasks(d?.text ?? '');
  lines.length > 1 ? onLines(lines) : plain();
}

class PastePreview extends StatelessWidget {
  const PastePreview({super.key, required this.lines, required this.onAdd, required this.onJoin, required this.onCancel});
  final List<PastedTask> lines;
  final VoidCallback onAdd;
  final VoidCallback onJoin;
  final VoidCallback onCancel;

  static const _most = 8;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    Widget row(PastedTask l) {
      final p = _parse(l.text);
      final due = p.due == null ? null : fmtDue(Task(id: '', title: '', due: p.due, hasTime: p.hasTime, createdAt: now, updatedAt: now), now);
      return SizedBox(
        height: 28,
        child: Row(children: [
          SizedBox(width: l.depth * 22.0),
          SizedBox.square(
            dimension: 14,
            child: Center(
              child: SizedBox.square(
                dimension: l.depth == 0 ? 13 : 9,
                child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.priority == null ? C.dim : priorityColor(p.priority!, C.dim), width: 1.5))),
              ),
            ),
          ),
          const SizedBox(width: Sp.sm + 2),
          Expanded(child: Text(p.title.isEmpty ? l.text : p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: l.depth == 0 ? C.text : C.muted))),
          if (due != null) Padding(padding: const EdgeInsets.only(left: Sp.sm), child: Text(due, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))),
        ]),
      );
    }

    final more = lines.length - _most;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, Sp.sm, Sp.sm),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        for (final l in lines.take(more == 1 ? _most + 1 : _most)) Padding(padding: const EdgeInsets.only(right: Sp.xs + 2), child: row(l)),
        if (more > 1) Padding(padding: const EdgeInsets.only(left: 14 + Sp.sm + 2, top: Sp.xs, bottom: Sp.xs), child: Text(tr('and $more more', 'y $more más'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))),
        const SizedBox(height: Sp.sm),
        Wrap(alignment: WrapAlignment.end, spacing: Sp.xs, runSpacing: Sp.xs, children: [
          Btn(tr('Cancel', 'Cancelar'), dense: true, ghost: true, onTap: onCancel),
          Btn(tr('Just one', 'Solo una'), dense: true, ghost: true, onTap: onJoin),
          Btn(tr('Add ${lines.length} tasks', 'Añadir ${lines.length} tareas'), dense: true, primary: true, onTap: onAdd),
        ]),
      ]),
    );
  }
}
