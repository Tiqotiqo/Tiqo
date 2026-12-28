import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../data/vault.dart';
import '../ui/common.dart' show haptic, studyTime, toast;
import '../ui/dots.dart' show dotInk, pigment;
import '../ui/focus/focus_view.dart';
import '../ui/kit.dart';
import '../ui/motion/motion.dart' show springTo;
import '../ui/study/study_view.dart' show StudyNav, resumeStudy, subjectIcon;
import 'desk/host.dart' show DeskIslandHost;
import 'dock.dart' show dockHeight, dockMargin;
import 'float_room.dart';
import 'icons.dart';
import 'lang.dart';
import 'nav.dart';
import 'theme.dart';

void openLiveFocus({required bool study}) {
  final f = FocusController.instance;
  if ((study || !destOn(Dest.focus)) && f.subjectId != null && destOn(Dest.study) && (f.stopwatch || f.phase == FocusPhase.work)) return resumeStudy();
  Nav.instance.go(Dest.focus);
}

Future<void> finishLiveFocus(BuildContext context, {required bool study}) async {
  haptic(true);
  final f = FocusController.instance;
  if (!await mayFinish(context) || !context.mounted) return;
  final sub = f.subjectId == null ? null : Vault.instance.subjects[f.subjectId];
  final before = f.lastSession;
  f.stop();
  if (study) {
    f.setStudy(null);
    StudyNav.session.value = null;
  }
  final last = f.lastSession == before ? null : AppState.instance.sessions[f.lastSession];
  toast(
    context,
    last == null
        ? tr('Finished. Less than a minute isn\'t saved.', 'Terminado. Menos de un minuto no se guarda.')
        : tr('Saved: ${studyTime(last.minutes)}${sub == null ? '' : ' of ${sub.name}'}', 'Guardado: ${studyTime(last.minutes)}${sub == null ? '' : ' de ${sub.name}'}'),
  );
}

class FocusIsland extends StatefulWidget {
  const FocusIsland({super.key, required this.frame, required this.child, this.lift = 0, this.free = false});

  final bool free;

  final double lift;

  final Widget Function(double room, Widget child) frame;
  final Widget child;

  static Widget overDock(BuildContext context, Widget child) => Builder(
        builder: (context) => FocusIsland(
          lift: MediaQuery.viewInsetsOf(context).bottom > 0 ? MediaQuery.paddingOf(context).bottom : max(MediaQuery.paddingOf(context).bottom, dockHeight + dockMargin + 6),
          frame: (room, child) => MediaQuery(data: MediaQuery.of(context).copyWith(padding: MediaQuery.paddingOf(context) + EdgeInsets.only(bottom: room)), child: child),
          child: child,
        ),
      );

  static const height = 44.0;
  static const room = height + Sp.sm;

  static bool get live {
    final f = FocusController.instance;
    return f.running || f.elapsed > 0 || f.startedAt != null;
  }

  static bool get watching {
    final nav = Nav.instance;
    if (nav.dest == Dest.focus || (nav.split == Dest.focus && nav.wide)) return true;
    return nav.dest == Dest.study && StudyNav.session.value != null && StudyNav.round.value == null && StudyNav.mock.value == null;
  }

  @override
  State<FocusIsland> createState() => _FocusIslandState();
}

class _FocusIslandState extends State<FocusIsland> with SingleTickerProviderStateMixin {
  static _FocusIslandState? _now;
  late final _v = AnimationController.unbounded(vsync: this);
  final _pill = GlobalKey();
  late final Listenable _sources = Listenable.merge([_f, Nav.instance, StudyNav.session, StudyNav.round, StudyNav.mock, DeskIslandHost.view, DeskIslandHost.hidden]);
  FocusController get _f => FocusController.instance;

  bool _on = false;
  bool _over = false;
  bool _soon = false;
  late bool _watched = FocusIsland.watching;
  int _done = FocusController.instance.doneCount;

  bool? _left;
  bool get _study => _left ?? (_f.subjectId != null && _f.taskId == null);
  Rect? _from;

  @override
  void initState() {
    super.initState();
    _now = this;
    _v.addListener(_roomNow);
    _sources.addListener(_changed);
    _on = _want;
    _v.value = _on ? 1 : 0;
  }

  @override
  void dispose() {
    _sources.removeListener(_changed);
    _v.dispose();
    if (_now == this) {
      _now = null;
      floatRoom.value = 0;
    }
    super.dispose();
  }

  bool get _want => !FocusIsland.watching && !DeskIslandHost.showing && (FocusIsland.live || _over);

  void _roomNow() => floatRoom.value = (FocusIsland.room + widget.lift) * _v.value.clamp(0.0, 1.0);

  void _changed() {
    if (!mounted) return;
    final watching = FocusIsland.watching;
    if (watching) {
      _left = Nav.instance.dest == Dest.study;
      _over = false;
    } else {
      if (_watched) _from = ClockSpot.rect ?? _from;
      if (_f.doneCount > _done && !_f.running) _over = true;
      if (_f.running) _over = false;
    }
    _watched = watching;
    _done = _f.doneCount;
    if (_want == _on || _soon) return;
    _soon = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _soon = false;
        if (!mounted || _want == _on) return;
        setState(() => _on = !_on);
        springTo(_v, _on ? 1 : 0, Spr.morph);
      })
      ..ensureVisualUpdate();
  }

  void _open() {
    haptic();
    openLiveFocus(study: _study);
  }

  Future<void> _finish() => finishLiveFocus(context, study: _study);

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final page = box.biggest;
        return AnimatedBuilder(
          animation: _v,
          child: widget.child,
          builder: (context, child) {
            final v = _v.value;
            return Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [
              widget.frame(FocusIsland.room * v.clamp(0.0, 1.0), child!),
              if (_on || v > .01) _flight(v.clamp(0.0, 1.1), page),
            ]);
          },
        );
      });

  Widget _flight(double v, Size page) {
    final w = min(page.width - Sp.lg, 460.0);
    final to = Rect.fromLTWH((page.width - w) / 2, page.height - widget.lift - FocusIsland.height - Sp.sm, w, FocusIsland.height);
    final me = context.findRenderObject();
    final g = _from;
    final from = g == null || me is! RenderBox || !me.hasSize ? null : me.globalToLocal(g.topLeft) & g.size;
    final k = v.clamp(0.0, 1.0);
    final inside = Mo.enter.transform(((k - .55) / .45).clamp(0.0, 1.0));
    final big = from == null ? 0.0 : (1 - k / .7).clamp(0.0, 1.0);
    final row = SizedBox(key: _pill, width: w, height: FocusIsland.height, child: Center(child: _Pill(over: _over && !FocusIsland.live, onOpen: _open, onFinish: _finish, onLater: () => setState(() {
      _over = false;
      _changed();
    }))));
    if (v == 1 || from == null) {
      return Positioned.fromRect(rect: to.translate(0, (1 - v) * FocusIsland.room), child: Opacity(opacity: k, child: IgnorePointer(ignoring: !_on, child: row)));
    }
    final rect = Rect.lerp(from.inflate(Sp.xl), Rect.fromCenter(center: to.center, width: min(w, 320), height: to.height), v)!;
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: k < .9 || !_on,
        child: Stack(clipBehavior: Clip.none, children: [
          if (inside < 1)
            Positioned.fromRect(
              rect: rect,
              child: Opacity(
                opacity: (_on ? min(1.0, k * 3) : k) * (1 - inside),
                child: DecoratedBox(
                  decoration: _Pill.shell(min(rect.height / 2, FocusIsland.height / 2)),
                  child: Opacity(
                    opacity: big,
                    child: Padding(
                      padding: EdgeInsets.all(min(Sp.lg, rect.height * .15)),
                      child: FittedBox(child: Text(clockText(_f), textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 96, height: 1, fontWeight: FontWeight.w700, letterSpacing: -3, color: C.text, fontFeatures: const [FontFeature.tabularFigures()]))),
                    ),
                  ),
                ),
              ),
            ),
          Positioned.fromRect(rect: Rect.fromCenter(center: rect.center, width: w, height: to.height), child: Opacity(opacity: inside * (_on ? 1 : k), child: row)),
        ]),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.over, required this.onOpen, required this.onFinish, required this.onLater});

  final bool over;
  final VoidCallback onOpen, onFinish, onLater;

  static BoxDecoration shell(double r) => BoxDecoration(color: C.light ? C.s4 : C.s5, borderRadius: BorderRadius.circular(r), border: Border.all(color: C.line), boxShadow: Sh.float);

  @override
  Widget build(BuildContext context) {
    final f = context.watch<FocusController>();
    final s = context.watch<AppState>();
    final sub = f.subjectId == null ? null : context.watch<Vault>().subjects[f.subjectId];
    final work = f.stopwatch || f.phase == FocusPhase.work;
    final topic = sub?.topics.where((t) => t.id == f.topicId).firstOrNull;
    final title = over
        ? (work ? tr('Break\'s over', 'Se acabó el descanso') : tr('Session complete', 'Sesión terminada'))
        : !work
            ? phaseLabel(f)
            : topic?.name ?? sub?.name ?? s.tasks[f.taskId]?.title ?? (f.running ? tr('Focusing', 'Concentración') : tr('Paused', 'En pausa'));
    final tone = work && sub != null ? pigment(Color(sub.color)) : phaseColor(f, Tq.of(context));
    final locked = f.running && f.strict && work && !f.stopwatch;
    final icon = over ? Ic.check : (work ? (sub != null ? subjectIcon(sub) : (f.taskId != null ? Ic.target : Ic.timer)) : Ic.coffee);
    return LayoutBuilder(builder: (context, box) {
      final roomy = box.maxWidth >= 380;
      return Material(
        type: MaterialType.transparency,
        child: Container(
          key: const ValueKey('focus-island'),
          height: FocusIsland.height,
          decoration: shell(FocusIsland.height / 2),
          padding: const EdgeInsets.all(Sp.xs + 1),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
              child: Tooltip(
                message: over ? '' : tr('Back to the session', 'Volver a la sesión'),
                waitDuration: const Duration(milliseconds: 500),
                child: Hover(
                  onTap: onOpen,
                  r: R.pill,
                  padding: const EdgeInsets.symmetric(horizontal: Sp.md),
                  builder: (_) => SizedBox(
                    height: 32,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(icon, size: 16, color: C.ink(tone)),
                      const SizedBox(width: Sp.sm),
                      Flexible(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 190), child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, height: 1.25, fontWeight: FontWeight.w600, color: C.text)))),
                      if (!over) ...[
                        if (roomy && !f.stopwatch) ...[const SizedBox(width: Sp.md), CustomPaint(size: const Size(68, 6), painter: _Beads(f.progress, dotInk(tone), C.ghost))],
                        const SizedBox(width: Sp.md),
                        Text(clockText(f), key: const ValueKey('focus-island-time'), style: TextStyle(fontSize: Fs.md, height: 1.25, fontWeight: FontWeight.w700, color: f.running ? C.text : C.muted, fontFeatures: const [FontFeature.tabularFigures()])),
                      ],
                    ]),
                  ),
                ),
              ),
            ),
            const SizedBox(width: Sp.xs),
            if (over) ...[
              Btn(work ? tr('Another one', 'Otra más') : tr('Take a break', 'Descansar'), dense: true, pill: true, onTap: f.start),
              IconBtn(Ic.x, tip: tr('Not now', 'Ahora no'), onTap: onLater),
            ] else ...[
              if (!locked) IconBtn(f.running ? IcF.pause : IcF.play, iconSize: 16, tip: f.running ? tr('Pause', 'Pausar') : tr('Resume', 'Seguir'), color: C.text, onTap: () {
                haptic();
                f.running ? f.pause() : f.start();
              }),
              Btn(tr('Finish', 'Terminar'), dense: true, pill: true, onTap: onFinish),
            ],
          ]),
        ),
      );
    });
  }
}

class _Beads extends CustomPainter {
  _Beads(this.v, this.on, this.off);
  final double v;
  final Color on, off;

  @override
  void paint(Canvas canvas, Size size) {
    const n = 10;
    final step = (size.width - 5) / (n - 1);
    for (var i = 0; i < n; i++) {
      final k = (v * n - i).clamp(0.0, 1.0);
      canvas.drawCircle(Offset(2.5 + i * step, size.height / 2), 2 + .5 * k, Paint()..color = Color.lerp(off, on, k)!);
    }
  }

  @override
  bool shouldRepaint(_Beads o) => (o.v * 200).round() != (v * 200).round() || o.on != on || o.off != off;
}
