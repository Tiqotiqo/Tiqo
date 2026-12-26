import 'package:flutter/material.dart';

import '../dots.dart' show pigment;
import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../app/theme.dart' show priorityColor;
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../logic/tiqo_context.dart';
import '../../mobile/m_kit.dart' show destShort;
import '../ai/ai_parts.dart' show Bleed;
import '../ai/ai_view.dart' show AiView;
import '../ai/attach_menu.dart' show thingIcon;
import '../common.dart';
import '../files/file_kind.dart';
import '../kit.dart';
import '../mascot.dart' show MascotCheer;
import '../notes/notes_view.dart' show NoteNav;
import '../notes/ref_things.dart' show RefThing, refKindOf;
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

class TiqoChip extends StatelessWidget {
  TiqoChip({super.key, required this.icon, required this.label, this.onRemove, Color? color, this.image, this.tip}) : color = color ?? C.muted;
  factory TiqoChip.file(TiqoFile f, {VoidCallback? onRemove}) {
    if (thingIcon(f.mime) case final own?) return TiqoChip(icon: own, label: f.name, onRemove: onRemove);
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
        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.text))),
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

void connectAi(ValueChanged<Dest> go) {
  if (!destOn(Dest.ai)) setDestOn(Dest.ai, true);
  AiView.setup.value = true;
  go(Dest.ai);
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
      if (t.busy && t.reply.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Align(alignment: Alignment.centerLeft, child: _Thinking())),
      if (t.reply.isNotEmpty)
        Entrance(
          offset: 6,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (t.failed) Padding(padding: EdgeInsets.only(right: Sp.sm, top: 2), child: Icon(Ic.triangleAlert, size: 16, color: C.late)),
            Expanded(child: TiqoRich(t.reply, selectable: !t.busy, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w500, color: C.text, height: 1.45))),
          ]),
        ),
      if (t.done.isNotEmpty) _Done(t.done),
      if (a != null && a.tasks.isNotEmpty) _Tasks(a.tasks),
      if (a != null && a.things.isNotEmpty) _Things(a.things),
      if (a != null && a.picks.isNotEmpty && !a.start && !(a.picks.length == 1 && t.noteId == null)) _Piles(a.picks),
      if (t.drafts.isNotEmpty) _Drafts(t),
      for (final n in t.notes) Text(n, style: TextStyle(fontSize: Fs.sm, height: 1.4, color: C.dim)),
    ];
    final acts = _acts(context, talk);
    if (acts.isNotEmpty) parts.add(Transform.translate(offset: Offset((acts.first as Btn).ghost ? -Sp.sm - 2 : 0, 0), child: Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: acts)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, w) in parts.indexed) ...[if (i > 0) const SizedBox(height: Sp.sm + 2), w],
    ]);
  }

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
      if (a != null && a.connect && last && !talk.ai) Btn(tr('Connect an AI', 'Conectar una IA'), dense: true, icon: Ic.chatAi, onTap: () => connectAi(onGo)),
      if (a != null && last) for (final q in a.tries) Btn(q, dense: true, fill: C.picked, onTap: () => talk.send(q)),
      if (a != null && a.addInstead && last) Btn(tr('Add it as a task', 'Apuntarlo como tarea'), dense: true, ghost: true, icon: Ic.plus, onTap: () => talk.addAsTask(t)),
      if (talk.canUndo(t) && (t.done.isNotEmpty || t.undoOwn != null)) Btn(tr('Undo', 'Deshacer'), dense: true, ghost: true, icon: Ic.rotateCcw, onTap: () => talk.undo(t)),
    ];
  }
}

class _Done extends StatelessWidget {
  const _Done(this.done);
  final List<String> done;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, d) in done.indexed)
            Entrance(
              delay: Duration(milliseconds: 60 * i),
              offset: 4,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(height: 20, child: Icon(d.startsWith('✗ ') ? Ic.x : Ic.check, size: 16, color: d.startsWith('✗ ') ? C.late : C.green)),
                  const SizedBox(width: Sp.sm + 2),
                  Expanded(child: Text(d.startsWith('✗ ') ? d.substring(2) : d, style: TextStyle(fontSize: Fs.md, color: C.text, height: 20 / Fs.md, fontWeight: FontWeight.w500))),
                ]),
              ),
            ),
        ]);
}

class _Rows extends StatelessWidget {
  const _Rows(this.rows, {this.start = 0});
  final List<Widget> rows;
  final double start;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, r) in rows.indexed) ...[if (i > 0) Container(height: 1, margin: EdgeInsets.only(left: start), color: C.lineSoft), r],
      ]);
}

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
    return Transform.translate(
      offset: const Offset(-6, 0),
      child: _Rows(start: 38, [
        for (final (i, t) in show.indexed)
          Entrance(
            delay: Duration(milliseconds: 30 * i),
            offset: 6,
            child: Row(children: [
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
                    if (t.due != null) Padding(padding: const EdgeInsets.only(left: Sp.sm), child: Text(fmtDue(t, now), style: TextStyle(fontSize: Fs.xs, color: C.faint))),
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

class _Things extends StatelessWidget {
  const _Things(this.things);
  final List<RefThing> things;

  @override
  Widget build(BuildContext context) => Bleed(
        child: _Rows(start: 38, [
          for (final x in things)
            Hover(
              onTap: () {
                final root = Nav.instance.navigatorKey.currentContext;
                Navigator.pop(context);
                if (root != null) x.open(root);
              },
              r: R.md,
              padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: Sp.sm + 2),
              builder: (h) => Row(children: [
                Icon(refKindOf(x.kind)?.icon ?? Ic.file, size: 17, color: h ? C.text : C.muted),
                const SizedBox(width: Sp.md),
                Expanded(child: Text(x.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text))),
                if ((x.fact.isEmpty ? x.folder : x.fact) case final f when f.isNotEmpty) Padding(padding: const EdgeInsets.only(left: Sp.sm), child: Text(f, style: TextStyle(fontSize: Fs.xs, color: C.faint))),
              ]),
            ),
        ]),
      );
}

class _Piles extends StatelessWidget {
  const _Piles(this.piles);
  final List<TiqoPile> piles;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Bleed(
      child: _Rows(start: Sp.x3, [
        for (final p in piles)
          Hover(
            onTap: () => TiqoTalk.instance.study(p),
            r: R.md,
            padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: Sp.md),
            builder: (h) {
              final exam = p.cards.map((c) => c.examDay(now)).nonNulls.fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
              return Row(children: [
                Container(width: 12, height: 12, decoration: BoxDecoration(color: p.subject == null ? C.violet : pigment(Color(p.subject!.color)), borderRadius: BorderRadius.circular(4))),
                const SizedBox(width: Sp.md),
                Expanded(child: Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text))),
                const SizedBox(width: Sp.sm),
                Text([
                  p.cards.length == 1 ? tr('1 card', '1 tarjeta') : tr('${p.cards.length} cards', '${p.cards.length} tarjetas'),
                  if (exam != null) tr('exam ${inDays(calDays(now, exam))}', 'examen ${inDays(calDays(now, exam))}'),
                ].join(' · '), style: TextStyle(fontSize: Fs.xs, color: C.faint)),
                const SizedBox(width: Sp.sm),
                Icon(Ic.chevronRight, size: 16, color: h ? C.text : C.dim),
              ]);
            },
          ),
      ]),
    );
  }
}

class _Drafts extends StatelessWidget {
  const _Drafts(this.t);
  final TiqoTurn t;

  @override
  Widget build(BuildContext context) {
    final talk = TiqoTalk.instance;
    final n = t.drafts.length - t.skip.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Bleed(
        child: _Rows(start: Sp.sm, [
          for (final (i, d) in t.drafts.indexed)
            Semantics(
              checked: !t.skip.contains(i),
              child: Hover(
                onTap: () => talk.toggleDraft(t, i),
                r: R.md,
                padding: const EdgeInsets.fromLTRB(Sp.sm, Sp.sm + 2, Sp.sm + 2, Sp.sm + 2),
                builder: (h) => AnimatedOpacity(
                  duration: Mo.fast,
                  opacity: t.skip.contains(i) ? .4 : 1,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(d.front, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text, height: 1.35, decoration: t.skip.contains(i) ? TextDecoration.lineThrough : null)),
                        Text(d.back, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: C.muted, height: 1.4)),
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

class _Thinking extends StatelessWidget {
  const _Thinking();

  @override
  Widget build(BuildContext context) => BlockLoader(color: C.text2, label: tr('Thinking', 'Pensando'));
}
