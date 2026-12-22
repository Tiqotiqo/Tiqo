import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../app/theme.dart' show priorityColor;
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../logic/tiqo_context.dart';
import '../../mobile/m_kit.dart' show destShort;
import '../common.dart';
import '../files/file_kind.dart';
import '../kit.dart';
import '../mascot.dart' show MascotCheer;
import '../notes/notes_view.dart' show NoteNav;
import '../tasks/task_detail.dart' show openTask;
import 'tiqo_mind.dart';
import 'tiqo_study.dart' show TiqoRich;
import 'tiqo_talk.dart';

class TiqoBubble extends StatelessWidget {
  const TiqoBubble(this.text, {super.key, this.faint = false});
  final String text;
  final bool faint;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(left: Sp.x3),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(color: faint ? C.s4 : C.s7, borderRadius: const BorderRadius.all(Radius.circular(R.lg)).copyWith(bottomRight: const Radius.circular(R.xs))),
          child: Text(text, maxLines: 8, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: faint ? C.muted : C.text, height: 1.4)),
        ),
      );
}

/// Algo que Tiqo tiene delante, con su cruz para que deje de mirarlo.
class TiqoChip extends StatelessWidget {
  const TiqoChip({super.key, required this.icon, required this.label, this.onRemove, this.color = C.muted, this.image, this.tip});
  factory TiqoChip.file(TiqoFile f, {VoidCallback? onRemove}) {
    final (icon, color) = fileKind(f.isImage && fileExt(f.name).isEmpty ? '${f.name}.png' : (fileExt(f.name).isEmpty ? '${f.name}.txt' : f.name));
    return TiqoChip(icon: icon, color: color, label: f.name, image: f.isImage ? f : null, onRemove: onRemove);
  }
  final IconData icon;
  final String label;
  final String? tip;
  final Color color;
  final TiqoFile? image;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final chip = Container(
      height: 32,
      constraints: const BoxConstraints(maxWidth: 260),
      padding: EdgeInsets.only(left: image == null ? 10 : 4, right: onRemove == null ? 10 : 0),
      decoration: BoxDecoration(color: C.picked, borderRadius: BorderRadius.circular(R.md)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (image?.bytes case final b?)
          ClipRRect(borderRadius: BorderRadius.circular(R.sm), child: Image.memory(b, width: 24, height: 24, fit: BoxFit.cover, cacheWidth: 72, errorBuilder: (_, _, _) => Icon(icon, size: 16, color: color)))
        else
          Icon(icon, size: 16, color: color),
        const SizedBox(width: Sp.sm),
        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.text))),
        if (onRemove != null)
          Semantics(
            button: true,
            label: tr('Remove $label', 'Quitar $label'),
            excludeSemantics: true,
            child: Hover(onTap: onRemove, r: R.md, builder: (h) => SizedBox(width: 30, height: 32, child: Icon(Ic.x, size: 14, color: h ? C.text : C.faint))),
          ),
      ]),
    );
    return tip == null ? chip : Tooltip(message: tip!, child: chip);
  }
}

class TiqoTurnView extends StatelessWidget {
  const TiqoTurnView({super.key, required this.turn, required this.last, required this.onGo});
  final TiqoTurn turn;
  final bool last;
  final ValueChanged<Dest> onGo;

  @override
  Widget build(BuildContext context) {
    final t = turn, a = t.said, talk = TiqoTalk.instance;
    final parts = <Widget>[
      if (t.asked.isNotEmpty) TiqoBubble(t.asked),
      if (t.busy && t.reply.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: TiqoDots()),
      if (t.reply.isNotEmpty)
        Entrance(
          offset: 6,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (t.failed) const Padding(padding: EdgeInsets.only(right: Sp.sm, top: 2), child: Icon(Ic.triangleAlert, size: 16, color: C.late)),
            Expanded(child: TiqoRich(t.reply, selectable: !t.busy, style: const TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w500, color: C.text, height: 1.45))),
          ]),
        ),
      if (t.done.isNotEmpty) _Done(t.done),
      if (a != null && a.tasks.isNotEmpty) _Tasks(a.tasks),
      if (a != null && a.picks.isNotEmpty && !a.start && !(a.picks.length == 1 && t.noteId == null)) _Piles(a.picks),
      if (t.drafts.isNotEmpty) _Drafts(t),
      for (final n in t.notes) Text(n, style: const TextStyle(fontSize: Fs.sm, height: 1.4, color: C.dim)),
    ];
    final acts = _acts(context, talk);
    if (acts.isNotEmpty) parts.add(Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: acts));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, w) in parts.indexed) ...[if (i > 0) const SizedBox(height: Sp.sm + 2), w],
    ]);
  }

  /// Lo que se puede hacer con esta respuesta. El primero es el que casi siempre quieres.
  List<Widget> _acts(BuildContext context, TiqoTalk talk) {
    final t = turn, a = t.said;
    if (t.busy) return const [];
    return [
      if (t.askDictation) ...[
        Btn(tr('Use the dictation', 'Usar el dictado'), dense: true, onTap: () => talk.dictation(t, true)),
        Btn(tr('Just record', 'Solo grabar'), dense: true, ghost: true, onTap: () => talk.dictation(t, false)),
      ],
      if (t.needsStt) ...[
        if (destOn(Dest.ai)) Btn(tr('Choose a transcriber', 'Elegir transcripción'), dense: true, onTap: () => onGo(Dest.ai)),
        Btn(tr('Record a voice note', 'Grabar una nota de voz'), dense: true, ghost: true, icon: Ic.notebook, onTap: talk.listen),
      ],
      if (a != null && a.picks.length == 1 && !a.start && last && t.noteId == null)
        Btn(tr('Review ${a.picks.first.cards.length}', 'Repasar ${a.picks.first.cards.length}'), dense: true, icon: Ic.cards, onTap: () => talk.study(a.picks.first)),
      if (a != null && a.focus && last) Btn(tr('25 min of focus', '25 min de foco'), dense: true, icon: Ic.target, onTap: () {
        talk.focusOn(a.picks.firstOrNull?.subject);
        onGo(Dest.focus);
      }),
      if (t.noteId case final id?) Btn(tr('Open the note', 'Abrir la nota'), dense: true, icon: Ic.notebook, onTap: () {
        NoteNav.instance.openNote(id);
        onGo(Dest.notes);
      }),
      if (a?.go case final d?) Btn(tr('Open ${destShort(d)}', 'Abrir ${destShort(d)}'), dense: true, onTap: () => onGo(d)),
      if (a != null && a.connect && last && destOn(Dest.ai)) Btn(tr('Connect an AI', 'Conectar una IA'), dense: true, icon: Ic.sparkle, onTap: () => onGo(Dest.ai)),
      if (a != null && a.addInstead && last) Btn(tr('Add it as a task', 'Apuntarlo como tarea'), dense: true, ghost: true, icon: Ic.plus, onTap: () => talk.addAsTask(t)),
      if (talk.canUndo(t) && (t.done.isNotEmpty || t.undoOwn != null)) Btn(tr('Undo', 'Deshacer'), dense: true, ghost: true, icon: Ic.rotateCcw, onTap: () => talk.undo(t)),
    ];
  }
}

/// Lo que ha hecho, una línea por cosa.
class _Done extends StatelessWidget {
  const _Done(this.done);
  final List<String> done;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: Sp.md + 2, vertical: Sp.sm),
        decoration: BoxDecoration(color: _boxColor(context), borderRadius: BorderRadius.circular(R.lg)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, d) in done.indexed)
            Entrance(
              delay: Duration(milliseconds: 60 * i),
              offset: 4,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(height: 20, child: Icon(d.startsWith('✗ ') ? Ic.x : Ic.check, size: 16, color: d.startsWith('✗ ') ? C.late : C.green)),
                  const SizedBox(width: Sp.sm + 2),
                  Expanded(child: Text(d.startsWith('✗ ') ? d.substring(2) : d, style: const TextStyle(fontSize: Fs.md, color: C.text, height: 20 / Fs.md, fontWeight: FontWeight.w500))),
                ]),
              ),
            ),
        ]),
      );
}

Color _boxColor(BuildContext context) => MediaQuery.sizeOf(context).width < 600 ? C.s6 : C.s3;

/// Las tareas de una respuesta, para tacharlas o abrirlas sin salir de aquí.
class _Tasks extends StatefulWidget {
  const _Tasks(this.tasks);
  final List<Task> tasks;

  @override
  State<_Tasks> createState() => _TasksState();
}

class _TasksState extends State<_Tasks> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now(), tasks = widget.tasks;
    final show = _all ? tasks : tasks.take(6).toList();
    return Container(
      padding: const EdgeInsets.symmetric(vertical: Sp.xs),
      decoration: BoxDecoration(color: _boxColor(context), borderRadius: BorderRadius.circular(R.lg)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, t) in show.indexed)
          Entrance(
            delay: Duration(milliseconds: 30 * i),
            offset: 6,
            child: Row(children: [
              const SizedBox(width: Sp.xs),
              CheckBurst(
                checked: !t.isOpen,
                color: t.priority == Priority.none ? C.faint : priorityColor(t.priority, C.faint),
                size: 18,
                onTap: () {
                  final was = t.isOpen;
                  AppState.instance.toggle(t);
                  if (was) MascotCheer.fire();
                },
              ),
              Expanded(
                child: Hover(
                  onTap: () {
                    final root = Nav.instance.navigatorKey.currentContext;
                    Navigator.pop(context);
                    if (root != null) openTask(root, t);
                  },
                  padding: const EdgeInsets.fromLTRB(Sp.xs, 9, Sp.md, 9),
                  builder: (h) => Row(children: [
                    Expanded(
                      child: Text(t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: t.isOpen ? C.text : C.faint, decoration: t.isOpen ? null : TextDecoration.lineThrough)),
                    ),
                    if (t.due != null) Padding(padding: const EdgeInsets.only(left: Sp.sm), child: Text(fmtDue(t, now), style: const TextStyle(fontSize: Fs.xs, color: C.faint))),
                  ]),
                ),
              ),
            ]),
          ),
        if (!_all && tasks.length > 6)
          Hover(
            onTap: () => setState(() => _all = true),
            padding: const EdgeInsets.symmetric(horizontal: Sp.md + 2, vertical: 9),
            builder: (h) => Text(tr('${tasks.length - 6} more', '${tasks.length - 6} más'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: h ? C.text : C.muted)),
          ),
      ]),
    );
  }
}

/// Montones entre los que elegir qué repasar.
class _Piles extends StatelessWidget {
  const _Piles(this.piles);
  final List<TiqoPile> piles;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: _boxColor(context), borderRadius: BorderRadius.circular(R.lg)),
      child: Column(children: [
        for (final p in piles)
          Hover(
            onTap: () => TiqoTalk.instance.study(p),
            r: 0,
            padding: const EdgeInsets.symmetric(horizontal: Sp.md + 2, vertical: Sp.md),
            builder: (h) {
              final exam = p.cards.map((c) => c.examDay(now)).nonNulls.fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
              return Row(children: [
                Container(width: 12, height: 12, decoration: BoxDecoration(color: p.subject == null ? C.violet : Color(p.subject!.color), borderRadius: BorderRadius.circular(4))),
                const SizedBox(width: Sp.md),
                Expanded(child: Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text))),
                const SizedBox(width: Sp.sm),
                Text([
                  p.cards.length == 1 ? tr('1 card', '1 tarjeta') : tr('${p.cards.length} cards', '${p.cards.length} tarjetas'),
                  if (exam != null) tr('exam ${inDays(calDays(now, exam))}', 'examen ${inDays(calDays(now, exam))}'),
                ].join(' · '), style: const TextStyle(fontSize: Fs.xs, color: C.faint)),
                const SizedBox(width: Sp.sm),
                Icon(Ic.chevronRight, size: 16, color: h ? C.text : C.dim),
              ]);
            },
          ),
      ]),
    );
  }
}

/// Tarjetas propuestas: se quitan las que sobran y se guardan de una vez.
class _Drafts extends StatelessWidget {
  const _Drafts(this.t);
  final TiqoTurn t;

  @override
  Widget build(BuildContext context) {
    final talk = TiqoTalk.instance;
    final n = t.drafts.length - t.skip.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: _boxColor(context), borderRadius: BorderRadius.circular(R.lg)),
        child: Column(children: [
          for (final (i, d) in t.drafts.indexed)
            Semantics(
              checked: !t.skip.contains(i),
              child: Hover(
                onTap: () => talk.toggleDraft(t, i),
                r: 0,
                padding: const EdgeInsets.fromLTRB(Sp.md + 2, Sp.sm + 2, Sp.sm + 2, Sp.sm + 2),
                builder: (h) => AnimatedOpacity(
                  duration: Mo.fast,
                  opacity: t.skip.contains(i) ? .4 : 1,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(d.front, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text, height: 1.35, decoration: t.skip.contains(i) ? TextDecoration.lineThrough : null)),
                        Text(d.back, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.muted, height: 1.4)),
                      ]),
                    ),
                    const SizedBox(width: Sp.sm),
                    SizedBox(width: 24, height: 20, child: Icon(t.skip.contains(i) ? Ic.plus : Ic.x, size: 15, color: h ? C.text : C.dim)),
                  ]),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: Sp.sm + 2),
      Btn(n == 1 ? tr('Save 1 card', 'Guardar 1 tarjeta') : tr('Save $n cards', 'Guardar $n tarjetas'), primary: true, icon: Ic.cards, onTap: n == 0 ? null : () => talk.saveDrafts(t)),
    ]);
  }
}

/// Tres puntos que respiran mientras piensa.
class TiqoDots extends StatefulWidget {
  const TiqoDots({super.key});
  @override
  State<TiqoDots> createState() => _TiqoDotsState();
}

class _TiqoDotsState extends State<TiqoDots> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    if (!reduceMotion) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: tr('Thinking', 'Pensando'),
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) => Row(children: [
            for (var i = 0; i < 3; i++)
              Container(
                margin: const EdgeInsets.only(right: 5),
                width: 7,
                height: 7,
                decoration: BoxDecoration(shape: BoxShape.circle, color: C.violet.withValues(alpha: .25 + .75 * (1 - ((_c.value * 3 - i) % 3).clamp(0.0, 1.0)))),
              ),
          ]),
        ),
      );
}
