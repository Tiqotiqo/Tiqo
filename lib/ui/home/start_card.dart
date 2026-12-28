import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/study_now.dart';
import '../common.dart';
import '../focus/focus_view.dart';
import '../kit.dart';
import '../motion/motion.dart' show StrikeText;
import '../study/study_view.dart' show StudyCards, openStudy;
import '../tasks/task_detail.dart' show openTask;
import '../tasks/task_fx.dart';

const startMinutes = 5;

List<StartPick> startPicksNow() => startPicks(AppState.instance, destOn(Dest.study) ? Vault.instance.subjects.values : const [], destOn(Dest.study) ? StudyCards.today() : const [], DateTime.now());

abstract final class StartRun {
  static VoidCallback? _watch;

  static void go(StartPick p, {int minutes = startMinutes}) {
    haptic(true);
    final study = p.study;
    if (study != null) {
      if (study.kind == StudyKind.cards) return StudyCards.start(study.subject);
      return openStudy(study.subject!, topic: study.topic);
    }
    task(p.task!, minutes: minutes);
  }

  static void task(Task t, {int minutes = startMinutes}) {
    final f = FocusController.instance;
    if (!t.touched) AppState.instance.update(t, (x) => x.started = true, label: tr('In progress', 'En curso'));
    if (f.running || f.elapsed > 0) {
      f.setTask(t.id);
      if (!f.running) f.start();
    } else {
      final was = f.stopwatch;
      f.setMode(true);
      f.setTask(t.id);
      f.start();
      _follow(f, t.id, was, minutes);
    }
    Nav.instance.go(Dest.focus);
  }

  static void _follow(FocusController f, String id, bool was, int minutes) {
    if (_watch != null) f.removeListener(_watch!);
    var told = false;
    void look() {
      if (!f.running && f.elapsed == 0) {
        f.removeListener(look);
        _watch = null;
        if (!was && f.stopwatch) f.setMode(false);
        return;
      }
      if (told || f.taskId != id || f.elapsed < minutes * 60) return;
      told = true;
      haptic(true);
      final c = Nav.instance.navigatorKey.currentContext;
      if (c != null) toast(c, tr('$minutes minutes in. Stop here or keep going, both count.', 'Ya llevas $minutes minutos. Déjalo aquí o sigue: las dos valen.'));
    }

    _watch = look;
    f.addListener(look);
  }
}

class StartCard extends StatefulWidget {
  const StartCard({super.key, this.onHide, this.onPick, this.pad = Sp.xl});
  final VoidCallback? onHide;

  final ValueChanged<String?>? onPick;
  final double pad;

  @override
  State<StartCard> createState() => _StartCardState();
}

class _StartCardState extends State<StartCard> {
  final _seen = <String>{};
  final _step = TextEditingController();
  String? _key;

  bool _tiny = false, _writing = false;

  bool _had = false;

  @override
  void dispose() {
    _step.dispose();
    super.dispose();
  }

  void _less(List<StartPick> all, StartPick now) {
    haptic();
    _seen.add(now.key);
    final next = smallerPick(all, now, _seen);
    setState(() {
      _writing = false;
      next == null ? _tiny = true : _key = next.key;
    });
    widget.onPick?.call(_key);
  }

  void _reset() {
    setState(() {
      _seen.clear();
      _key = null;
      _tiny = false;
    });
    widget.onPick?.call(null);
  }

  Future<void> _done(Task t) async {
    haptic(true);
    await finishTask(context, t);
  }

  void _saveStep(Task t) {
    final text = _step.text.trim();
    setState(() => _writing = false);
    if (text.isEmpty) return;
    final s = AppState.instance, now = DateTime.now(), subs = s.subtasksOf(t.id);
    s.addTask(Task(id: newId(), title: text, parentId: t.id, listId: t.listId, order: subs.isEmpty ? 0 : subs.first.order - 1, createdAt: now, updatedAt: now));
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AppState>();
    context.watch<Vault>();
    final f = context.watch<FocusController>();
    final all = startPicksNow();
    final p = all.where((x) => x.key == _key).firstOrNull ?? all.firstOrNull;
    if (p == null && !_had) return const SizedBox.shrink();
    _had = true;
    final phone = MediaQuery.sizeOf(context).width < 600;
    final live = p?.task != null && f.taskId == p!.task!.id && (f.running || f.elapsed > 0);
    return Panel(
      key: const ValueKey('start-card'),
      r: R.xl,
      color: C.s2,
      padding: EdgeInsets.all(widget.pad),
      child: HoldHeight(child: ListenableBuilder(
        listenable: TaskFx.instance,
        builder: (context, _) => AnimatedSize(
          duration: reduceMotion ? Duration.zero : Mo.panel,
          curve: Mo.move,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: reduceMotion ? Duration.zero : Mo.panel,
            switchInCurve: const Interval(.4, 1, curve: Mo.enter),
            switchOutCurve: const Interval(.5, 1, curve: Mo.exit),
            layoutBuilder: (cur, prev) => Stack(alignment: Alignment.topLeft, children: [...prev, ?cur]),
            child: KeyedSubtree(key: ValueKey('${p?.key}$_tiny'), child: p == null ? _rest(phone) : _face(p, all, phone, live, f)),
          ),
        ),
      )),
    );
  }

  Widget _rest(bool phone) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('Nothing left for today', 'No queda nada para hoy'), style: TextStyle(fontSize: phone ? Fs.xl : Fs.x2, fontWeight: FontWeight.w700, letterSpacing: -.6, height: 1.2, color: C.text)),
        const SizedBox(height: Sp.xs),
        Text(tr('Close it and go live a little. Tomorrow is another day.', 'Ciérralo y vive un poco. Mañana será otro día.'), style: TextStyle(fontSize: Fs.sm, height: 1.4, fontWeight: FontWeight.w500, color: C.muted)),
      ]);

  Widget _face(StartPick p, List<StartPick> all, bool phone, bool live, FocusController f) {
    final air = _writing ? 0.0 : (phone ? 10.0 : 4.0);
    final t = p.task, done = t != null && TaskFx.instance.closing(t.id);
    final small = TextStyle(fontSize: Fs.sm, height: 1.4, fontWeight: FontWeight.w500, color: C.muted);
    final step = _tiny ? tr('Just open it and look at it for two minutes. Then you decide.', 'Solo ábrelo y míralo dos minutos. Luego decides.') : p.step;
    final buttons = Wrap(spacing: Sp.sm, runSpacing: Sp.sm, crossAxisAlignment: WrapCrossAlignment.center, children: [
      Btn(
        live ? tr('Back to it', 'Volver a ella') : (t == null ? tr('Start', 'Empezar') : tr('Start, ${_tiny ? 2 : startMinutes} min', 'Empezar, ${_tiny ? 2 : startMinutes} min')),
        icon: IcF.play,
        primary: true,
        pill: true,
        onTap: () => live ? Nav.instance.go(Dest.focus) : StartRun.go(p, minutes: _tiny ? 2 : startMinutes),
      ),
      if (t != null) Btn(done ? tr('Done!', '¡Hecha!') : tr('Done', 'Hecha'), icon: Ic.check, pill: true, onTap: () => _done(t)),
      if (!live)
        _tiny || _seen.isNotEmpty && smallerPick(all, p, _seen) == null
            ? Btn(tr('Back to the first one', 'Volver a la primera'), ghost: true, pill: true, onTap: _reset)
            : Btn(tr('Something smaller', 'Algo más pequeño'), ghost: true, pill: true, onTap: () => _less(all, p)),
    ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(live ? tr('You are on it', 'Estás con esto') : tr('Start here', 'Empieza por aquí'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint))),
        if (widget.onHide != null) Transform.translate(offset: const Offset(Sp.sm, 0), child: IconBtn(Ic.x, size: phone ? 40 : 28, iconSize: 14, color: C.faint, tip: tr('Hide this suggestion', 'Ocultar esta propuesta'), onTap: widget.onHide)),
      ]),
      const SizedBox(height: Sp.xs),
      MouseRegion(
        cursor: t == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: t == null ? null : () => openTask(context, t),
          child: DefaultTextStyle.merge(
            style: TextStyle(fontSize: phone ? Fs.xl : Fs.x2, fontWeight: FontWeight.w700, letterSpacing: -.6, height: 1.2, color: done ? C.faint : C.text),
            child: StrikeText(p.title, struck: done, color: C.muted, thickness: 2.4),
          ),
        ),
      ),
      const SizedBox(height: Sp.xs),
      Text(p.why, style: small),
      SizedBox(height: Sp.lg - air),
      if (_writing && t != null)
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Field(controller: _step, autofocus: true, dense: true, icon: Ic.pencil, hint: tr('A step so small you can\'t say no', 'Un paso tan pequeño que no puedas decir que no'), onSubmit: (_) => _saveStep(t)),
        )
      else
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (p.sub != null && !_tiny)
            Padding(padding: EdgeInsets.only(top: air), child: Semantics(
              button: true,
              label: tr('Complete the step', 'Completar el paso'),
              child: Hover(
                onTap: () {
                  haptic(true);
                  AppState.instance.complete(p.sub!);
                },
                r: R.pill,
                builder: (h) => SizedBox.square(dimension: 20, child: h ? Icon(Ic.circleCheck, size: 18, color: C.text) : Center(child: Container(width: 15, height: 15, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.muted, width: 1.5))))),
              ),
            ))
          else
            Padding(padding: EdgeInsets.only(top: air), child: SizedBox.square(dimension: 20, child: Icon(Ic.chevronRight, size: 16, color: C.faint))),
          const SizedBox(width: Sp.sm),
          Flexible(child: Padding(padding: EdgeInsets.symmetric(vertical: air), child: Text(step, style: TextStyle(fontSize: Fs.md, height: 20 / Fs.md, fontWeight: FontWeight.w500, color: C.text)))),
          if (t != null && !_tiny && !live) ...[
            const SizedBox(width: Sp.xs),
            IconBtn(Ic.pencil, size: phone ? 40 : 28, iconSize: 14, color: C.faint, tip: tr('Write another first step', 'Escribir otro primer paso'), onTap: () {
                _step.clear();
                setState(() => _writing = true);
              }),
          ],
        ]),
      SizedBox(height: Sp.lg - air),
      buttons,
    ]);
  }
}

class HoldHeight extends StatelessWidget {
  const HoldHeight({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSize(
        duration: reduceMotion ? Duration.zero : Mo.panel,
        curve: Mo.move,
        alignment: Alignment.topLeft,
        child: _Hold(child: child),
      );
}

class _Hold extends SingleChildRenderObjectWidget {
  const _Hold({required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHold();
}

class _RenderHold extends RenderProxyBox {
  static const _wait = Duration(seconds: 4);
  double _tall = 0, _wide = -1;
  Timer? _timer;

  void _let() {
    _timer = null;
    _tall = 0;
    if (attached) markNeedsLayout();
  }

  @override
  void performLayout() {
    child!.layout(constraints.copyWith(minHeight: 0), parentUsesSize: true);
    final h = child!.size.height;
    if (constraints.maxWidth != _wide) _tall = 0;
    _wide = constraints.maxWidth;
    if (h < _tall) {
      _timer?.cancel();
      _timer = Timer(_wait, _let);
    } else {
      _timer?.cancel();
      _timer = null;
      _tall = h;
    }
    size = constraints.constrain(Size(child!.size.width, _tall));
  }

  @override
  void detach() {
    _timer?.cancel();
    _timer = null;
    super.detach();
  }
}

void replanLate(BuildContext context, List<Task> late, {bool? spread}) {
  final left = late.where((t) => t.isOpen).toList();
  if (left.isNotEmpty) toast(context, replan(left, spread: spread), undo: true);
}

String replan(List<Task> late, {bool? spread}) {
  final s = AppState.instance, now = DateTime.now(), today = dateOnly(now), n = late.length;
  if (!(spread ?? n > 3)) {
    s.batch(tr('Move to today', 'Pasar a hoy'), late, (t) => moveKeepingTime(t, today, now));
    return n == 1 ? tr('Moved to today', 'Pasada a hoy') : tr('$n moved to today', '$n pasadas a hoy');
  }
  final plan = spreadPlan(s, late, now);
  s.batch(tr('Spread out', 'Repartir'), late, (t) => moveKeepingTime(t, plan[t]!, now));
  final here = plan.values.where((d) => d == today).length;
  return here == 0 ? tr('Spread over the next few days', 'Repartidas en los próximos días') : tr('$here for today, the rest spread over the week', '$here para hoy y el resto, por la semana');
}
